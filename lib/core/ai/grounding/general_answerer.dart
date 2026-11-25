import 'package:flutter/foundation.dart';

import '../../cloud/cloud_gateway.dart';
import '../../database/models/consent_record.dart';
import '../ai_engine_types.dart';
import '../writer/writer_selector.dart';
import 'fact_prompt_builder.dart';
import 'grounded_answerer.dart';
import 'sentence_splitter.dart';

/// Answers general health questions that matched none of the person's
/// records (D-031). This is the only path besides [GroundedAnswerer] that
/// shows writer text, and it has its own checks:
///
/// - nothing from the records is sent: the writer gets the de-identified
///   question only (the gateway's payload guard still runs);
/// - the answer is labelled [label] and may contain general numbers
///   (typical ranges), which are not checked against facts;
/// - each sentence must not cite fact ids, tell the person to change a
///   medicine, diagnose them, or claim to know their results; otherwise the
///   writer is stopped and the fixed fallback text is shown.
class GeneralAnswerer {
  static const label = 'General information, not from your reports.';

  final WriterSelector selector;
  GeneralAnswerer(this.selector);

  static final List<RegExp> _refused = [
    RegExp(r'\[\s*f\d+'), // fact ids: there are no facts
    RegExp(
      r'\b(?:you should|you must|you need to)\s+(?:take|stop|start|increase|'
      r'decrease|double|reduce|change)\b',
      caseSensitive: false,
    ),
    RegExp(r'\b(?:stop|start) taking\b', caseSensitive: false),
    RegExp(
      r'\btake \d+(?:\.\d+)?\s*(?:mg|mcg|g|ml|units?|tablets?|capsules?)\b',
      caseSensitive: false,
    ),
    RegExp(
      r'\byou (?:have|likely have|probably have|are diagnosed with|'
      r'are suffering from)\s+(?:pre)?(?:diabetes|hypertension|cancer|'
      r'an(?:a)?emia|thyroid|kidney|liver|heart|[a-z]+ disease)',
      caseSensitive: false,
    ),
    RegExp(
      r'\byour (?:latest |last |recent |current )?(?:results?|values?|'
      r'readings?|reports?|levels?)\s+(?:is|was|are|were|shows?|showed|'
      r'looks?|seems?)\b',
      caseSensitive: false,
    ),
  ];

  /// True when [sentence] may be shown.
  static bool passes(String sentence) =>
      !_refused.any((r) => r.hasMatch(sentence));

  /// Shown when no general answer could be written or one failed a check.
  /// [preface] (e.g. "No results for X") is code-written and always shown.
  Stream<GroundedAnswerUpdate> answerStream({
    required int profileId,
    required String question,
    required String fallback,
    String? preface,
  }) async* {
    final head = preface == null ? '' : '$preface\n\n';
    final shown = StringBuffer();
    var pending = '';
    AiInferenceEngine? engine;
    var failed = false;

    String text() => '$head**$label**\n\n${shown.toString().trim()}';
    GroundedAnswerUpdate fallbackUpdate([Object? error]) {
      if (kDebugMode) {
        // Debug builds only: why, never the question or the reply.
        debugPrint(
          '[GeneralAnswerer] fallback'
          '${error == null ? '' : ' (${error.runtimeType}: $error)'}',
        );
      }
      return GroundedAnswerUpdate(
        text: '$head$fallback${_hint(error)}',
        engine: AiInferenceEngine.deterministicEngine,
        cited: const [],
        isDone: true,
        usedTemplate: true,
        error: error,
      );
    }

    bool accept(String sentence) {
      final body = sentence.trim();
      if (body.isEmpty) return true;
      if (!passes(body)) return false;
      shown.write('$body${SentenceSplitter.separatorOf(sentence)}');
      return true;
    }

    try {
      await for (final delta in selector.writeStream(
        WriterRequest(
          purpose: ConsentPurpose.explain,
          profileId: profileId,
          task: WriterTask.general,
          question: question,
          facts: const [],
        ),
      )) {
        engine = delta.writer.engine;
        final before = shown.length;
        final (sentences, rest) = SentenceSplitter.take(pending + delta.text);
        pending = rest;
        for (final s in sentences) {
          if (!accept(s)) {
            failed = true;
            break;
          }
        }
        if (failed) break; // stops the writer
        if (shown.length != before) {
          yield GroundedAnswerUpdate(
            text: text(),
            engine: engine,
            cited: const [],
            isDone: false,
          );
        }
      }
    } catch (e) {
      yield fallbackUpdate(e);
      return;
    }
    if (!failed) failed = !accept(pending);
    if (failed || engine == null || shown.toString().trim().isEmpty) {
      yield fallbackUpdate();
      return;
    }
    yield GroundedAnswerUpdate(
      text: text(),
      engine: engine,
      cited: const [],
      isDone: true,
    );
  }

  /// When Gemini was needed but not allowed, say how to allow it.
  static String _hint(Object? error) {
    if (error is CloudCallBlocked &&
        (error.reason == CloudBlockReason.consentNotAnswered ||
            error.reason == CloudBlockReason.consentOff)) {
      return '\n\nTo get general answers from Google AI, turn on "Explain '
          'results with Google AI" in Privacy Center.';
    }
    return '';
  }
}
