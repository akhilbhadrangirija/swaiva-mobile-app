import 'dart:async';
import 'dart:convert';

import 'package:firebase_ai/firebase_ai.dart';
import 'package:flutter/foundation.dart';

import '../../features/consent/data/consent_repository.dart';
import '../ai/grounding/fact_prompt_builder.dart';
import '../database/app_database.dart';
import '../database/models/consent_record.dart';
import '../firebase/firebase_bootstrap.dart';
import '../security/pii_scrubber.dart';
import 'cloud_config.dart';
import 'payload_guard.dart';

/// Why a cloud call did not happen. No data left the phone.
enum CloudBlockReason {
  notConfigured,
  cloudDisabled,
  consentNotAnswered,
  consentOff,
}

class CloudCallBlocked implements Exception {
  final CloudBlockReason reason;
  final ConsentPurpose purpose;
  CloudCallBlocked(this.reason, this.purpose);
  @override
  String toString() => 'CloudCallBlocked(${reason.name}, ${purpose.value})';
}

/// The network call itself. Implemented by [FirebaseGeminiClient]; faked in
/// tests.
abstract class GeminiClient {
  String get provider;
  Future<String> generate({
    required String model,
    required String prompt,
    Map<String, Object?>? jsonSchema,
  });

  /// Plain-text reply as pieces in order (no JSON schema).
  Stream<String> generateStream({required String model, required String prompt});
}

/// Gemini through Firebase AI Logic (API key stays server-side; App Check
/// attached by the SDK).
class FirebaseGeminiClient implements GeminiClient {
  @override
  String get provider => 'google';

  @override
  Future<String> generate({
    required String model,
    required String prompt,
    Map<String, Object?>? jsonSchema,
  }) async {
    final gm = FirebaseAI.googleAI().generativeModel(
      model: model,
      generationConfig: GenerationConfig(
        temperature: 0.2,
        maxOutputTokens: 1024,
        responseMimeType: jsonSchema == null ? null : 'application/json',
        responseJsonSchema: jsonSchema,
      ),
    );
    final res = await gm.generateContent([Content.text(prompt)]);
    return res.text ?? '';
  }

  @override
  Stream<String> generateStream({
    required String model,
    required String prompt,
  }) {
    final gm = FirebaseAI.googleAI().generativeModel(
      model: model,
      generationConfig: GenerationConfig(temperature: 0.2, maxOutputTokens: 1024),
    );
    return gm
        .generateContentStream([Content.text(prompt)])
        .map((r) => r.text ?? '')
        .where((t) => t.isNotEmpty);
  }
}

/// The ONLY path to Gemini (architecture test enforces that no other file
/// imports `firebase_ai`). Every call, in this order:
///   1. consent check for (profile, purpose) + cloud availability
///   2. payload built from facts / scrubbed text only
///   3. payload guard: no names, phones, IDs, emails, absolute dates
///   4. wait for earlier calls, then re-check consent (a switch turned off
///      while this call was queued stops it)
///   5. the network call
///   6. a `send_log` row (no payload text)
class CloudGateway {
  final AppDatabase db;
  final ConsentRepository consents;
  final FirebaseBootstrapResult availability;
  final CloudConfigSource config;
  final GeminiClient client;
  final DateTime Function() _now;

  Future<void> _tail = Future<void>.value();

  CloudGateway({
    required this.db,
    required this.consents,
    required this.availability,
    required this.config,
    GeminiClient? client,
    DateTime Function()? now,
  }) : client = client ?? FirebaseGeminiClient(),
       _now = now ?? DateTime.now;

  /// Fails fast (no queueing) when a call for [purpose] could not happen.
  void checkAllowed(int profileId, ConsentPurpose purpose) {
    if (!availability.isReady) {
      throw CloudCallBlocked(CloudBlockReason.notConfigured, purpose);
    }
    if (!config.current.cloudEnabled) {
      throw CloudCallBlocked(CloudBlockReason.cloudDisabled, purpose);
    }
    if (!consents.hasDecided(profileId, purpose)) {
      throw CloudCallBlocked(CloudBlockReason.consentNotAnswered, purpose);
    }
    if (!consents.isGranted(profileId, purpose)) {
      throw CloudCallBlocked(CloudBlockReason.consentOff, purpose);
    }
  }

  /// Answer or doctor questions from facts (purposes `explain`,
  /// `visit_brief`).
  Future<String> write(WriterRequest request) async {
    checkAllowed(request.profileId, request.purpose); // 1
    final names = _knownNames();
    return _send(
      profileId: request.profileId,
      purpose: request.purpose,
      payload: _writerPayload(request, names), // 2
      factCount: request.facts.length,
      knownNames: names,
    );
  }

  /// [write] with the reply as pieces while Gemini writes it. Same steps
  /// and order; the send_log row is written when the stream ends (or
  /// fails, or is cancelled). Turning the consent off mid-reply ends it.
  Stream<String> writeStream(WriterRequest request) async* {
    checkAllowed(request.profileId, request.purpose); // 1
    final names = _knownNames();
    final payload = _writerPayload(request, names); // 2
    PayloadGuard.verify(payload, knownNames: names); // 3

    final previous = _tail; // 4
    final done = Completer<void>();
    _tail = done.future;
    try {
      await previous;
      checkAllowed(request.profileId, request.purpose);
      final model = config.current.geminiModel;
      _debugPayload(request.purpose, model, payload);
      try {
        await for (final piece in client.generateStream(
          model: model,
          prompt: payload,
        )) {
          // 5
          checkAllowed(request.profileId, request.purpose);
          yield piece;
        }
      } finally {
        _log(request.profileId, request.purpose, model,
            request.facts.length, payload.length); // 6
      }
    } finally {
      done.complete();
    }
  }

  String _writerPayload(WriterRequest request, List<String> names) =>
      FactPromptBuilder.build(
        WriterRequest(
          purpose: request.purpose,
          profileId: request.profileId,
          task: request.task,
          question: QuestionDeidentifier.deidentify(
            request.question,
            knownNames: names,
          ),
          facts: request.facts,
        ),
        now: _now(),
      );

  static const String _extractionInstructions =
      'Extract lab test results from this de-identified lab report text.\n'
      'Return JSON only, matching the schema. One item per test. Copy values,\n'
      'units and reference ranges exactly as printed. Skip anything that is\n'
      'not a test result. Do not guess missing values.\n\nReport text:\n';

  /// Structures scrubbed OCR text into result rows (purpose `read_report`).
  Future<Map<String, dynamic>> extractReport({
    required int profileId,
    required String scrubbedText,
    required Map<String, Object?> jsonSchema,
  }) async {
    checkAllowed(profileId, ConsentPurpose.readReport); // 1
    // 2: scrub again defensively and remove absolute dates; the report date
    // is detected on the phone instead.
    final text = PayloadGuard.redactDates(PiiScrubber.scrubRawText(scrubbedText));
    final payload = '$_extractionInstructions$text';
    final raw = await _send(
      profileId: profileId,
      purpose: ConsentPurpose.readReport,
      payload: payload,
      factCount: 0,
      knownNames: _knownNames(),
      jsonSchema: jsonSchema,
    );
    final decoded = jsonDecode(raw);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Extraction reply is not a JSON object');
    }
    return decoded;
  }

  List<String> _knownNames() =>
      db.getProfiles().map((p) => p.displayName).toList();

  Future<String> _send({
    required int profileId,
    required ConsentPurpose purpose,
    required String payload,
    required int factCount,
    required List<String> knownNames,
    Map<String, Object?>? jsonSchema,
  }) async {
    PayloadGuard.verify(payload, knownNames: knownNames); // 3

    // 4: one call at a time; re-check consent after waiting.
    final previous = _tail;
    final done = Completer<void>();
    _tail = done.future;
    try {
      await previous;
      checkAllowed(profileId, purpose);

      final model = config.current.geminiModel;
      _debugPayload(purpose, model, payload);

      try {
        return await client.generate(
          model: model,
          prompt: payload,
          jsonSchema: jsonSchema,
        ); // 5
      } finally {
        _log(profileId, purpose, model, factCount, payload.length); // 6
      }
    } finally {
      done.complete();
    }
  }

  void _debugPayload(ConsentPurpose purpose, String model, String payload) {
    if (kDebugMode) {
      // Invariant 7: payload logging for verification exists only in
      // debug builds (kDebugMode is a compile-time constant).
      debugPrint('[CloudGateway] ${purpose.value} -> $model\n$payload');
    }
  }

  /// 6: the request left the phone, so it is logged even if the reply
  /// failed. Counts only, never text.
  void _log(
    int profileId,
    ConsentPurpose purpose,
    String model,
    int factCount,
    int charsSent,
  ) => db.insertSendLog(
    profileId: profileId,
    purpose: purpose,
    provider: client.provider,
    model: model,
    factCount: factCount,
    charsSent: charsSent,
    sentAt: _now(),
  );
}
