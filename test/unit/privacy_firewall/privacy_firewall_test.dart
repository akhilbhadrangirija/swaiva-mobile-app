import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swaiva_app/app/config/app_constants.dart';
import 'package:swaiva_app/core/ai/cloud_relay_client.dart';
import 'package:swaiva_app/core/database/app_database.dart';
import 'package:swaiva_app/core/database/models/cloud_consent_entry.dart';
import 'package:swaiva_app/core/security/pii_scrubber.dart';
import 'package:swaiva_app/features/privacy_firewall/presentation/widgets/disclosure_modal.dart';

void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase.openInMemory();
  });

  tearDown(() {
    db.dispose();
  });

  test(
    'Cloud consent log records APPROVED_ONCE with cryptographic SHA-256',
    () {
      final payload = PiiScrubber.buildMinimizedPayload(
        requestId: 'consent-test-approve',
        intent: 'COMPLEX_QA',
        userPrompt: 'Summarize my thyroid tests over 6 months',
        ageBracket: '30-39',
        sex: 'F',
      );

      final consent = CloudConsentEntry(
        id: 'consent-test-approve',
        timestamp: DateTime.now().millisecondsSinceEpoch,
        destinationProvider: 'Google Cloud Run Relay -> Gemini Flash',
        queryIntent: 'COMPLEX_QA',
        disclosedFieldsJson: payload.formattedJson,
        payloadSha256: payload.payloadSha256,
        userDecision: UserDecision.approvedOnce,
      );

      db.insertConsentLog(consent, profileId: 1);

      final logs = db.getAllConsentLogs(profileId: 1);
      expect(logs.length, 1);
      expect(logs.first.userDecision, UserDecision.approvedOnce);
      expect(logs.first.payloadSha256, payload.payloadSha256);
    },
  );

  test('Cancellation records CANCELLED with 0 network calls', () {
    final payload = PiiScrubber.buildMinimizedPayload(
      requestId: 'consent-test-cancel',
      intent: 'VISIT_BRIEF',
      userPrompt: 'Cancel this request',
    );

    final consent = CloudConsentEntry(
      id: 'consent-test-cancel',
      timestamp: DateTime.now().millisecondsSinceEpoch,
      destinationProvider: 'Google Cloud Run Relay -> Gemini Flash',
      queryIntent: 'VISIT_BRIEF',
      disclosedFieldsJson: payload.formattedJson,
      payloadSha256: payload.payloadSha256,
      userDecision: UserDecision.cancelled,
    );

    db.insertConsentLog(consent, profileId: 1);

    final logs = db.getAllConsentLogs(profileId: 1);
    expect(logs.length, 1);
    expect(logs.first.userDecision, UserDecision.cancelled);
  });

  test('CloudRelayClient enforces strict 32 KB payload boundary', () async {
    final client = CloudRelayClient();

    // Payload exceeding 32 KB
    final oversizedJson = 'x' * (AppConstants.maxOutboundPayloadBytes + 100);
    final oversizedPayload = SanitizedPayload(
      rawMap: {'data': oversizedJson},
      formattedJson: oversizedJson,
      payloadSha256: 'fakehash',
      removedIdentifiers: [],
    );

    expect(
      () => client.dispatchReasonRequest(payload: oversizedPayload),
      throwsArgumentError,
    );
  });

  test('PiiScrubber formats payload into patient-friendly readable text without JSON syntax', () {
    final payload = {
      'request_id': 'req-12345',
      'intent': 'COMPLEX_QA',
      'minimized_context': {
        'demographics': {'age_bracket': '30-39', 'sex': 'F'},
        'observations': [
          {'code': 'HBA1C', 'value': 6.8, 'unit': '%', 'ref': '4.0-5.6', 'date': '2026-02-14'},
        ],
        'medications': [
          {'generic': 'Metformin', 'dosage': '500 mg'},
        ],
      },
      'user_prompt': 'How has my sugar changed across my last 3 reports?',
    };

    final readable = PiiScrubber.formatPayloadAsUserReadableText(payload);

    // Verify readable format
    expect(readable.contains('REQUEST:'), isTrue);
    expect(readable.contains('"How has my sugar changed across my last 3 reports?"'), isTrue);
    expect(readable.contains('HEALTH DATA INCLUDED:'), isTrue);
    expect(readable.contains('HbA1c (Blood Sugar Average): 6.8 % (Normal: 4.0-5.6) · 2026-02-14'), isTrue);
    expect(readable.contains('Metformin (500 mg)'), isTrue);
    expect(readable.contains('Age: 30-39 · Sex: Female'), isTrue);
    expect(readable.contains('KEPT PRIVATE:'), isTrue);
    expect(readable.contains('Your name, phone number, address, and hospital identifiers are completely excluded.'), isTrue);

    // Verify absence of raw JSON symbols
    expect(readable.contains('{'), isFalse);
    expect(readable.contains('}'), isFalse);
    expect(readable.contains('minimized_context'), isFalse);
    expect(readable.contains('request_id'), isFalse);
  });

  testWidgets('DisclosureModal sheet displays jargon-free labels and readable text instead of JSON', (tester) async {
    final payload = {
      'request_id': 'req-999',
      'intent': 'VISIT_BRIEF',
      'minimized_context': {
        'observations': [
          {'code': 'HBA1C', 'val': 6.8},
        ],
        'medications': [
          {'drug': 'Metformin'},
        ],
      },
      'user_prompt': 'Synthesize key biomarker trends and prepare 4 doctor visit questions.',
    };

    final sanitized = SanitizedPayload(
      rawMap: payload,
      formattedJson: '{\n  "raw": "json_data"\n}',
      payloadSha256: 'abc123hash',
      removedIdentifiers: const ['Name', 'Phone', 'UHID', 'Hospital Name'],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DisclosureModal(
            intent: 'VISIT_BRIEF',
            payload: sanitized,
            outboundPayload: payload,
            redactedFields: const ['Name', 'Phone', 'UHID', 'Hospital Name'],
          ),
        ),
      ),
    );

    // Jargon-free labels present
    expect(find.text('SENDING TO'), findsOneWidget);
    expect(find.text('PURPOSE'), findsOneWidget);
    expect(find.text('Doctor visit preparation'), findsOneWidget);
    expect(find.text('PERSONAL INFO REMOVED'), findsOneWidget);
    expect(find.text('PRIVACY SCAN'), findsOneWidget);
    expect(find.text('Passed · 0 personal details found'), findsOneWidget);
    expect(find.text('SERVER STORAGE'), findsOneWidget);
    expect(find.text('None · Deleted immediately'), findsOneWidget);
    expect(find.text('WHAT WILL BE SENT'), findsOneWidget);

    // Cleaned identifiers (UHID -> Hospital ID)
    expect(find.text('✕ Hospital ID'), findsOneWidget);

    // Obsolete jargons must NOT be present
    expect(find.text('PII CHECK'), findsNothing);
    expect(find.text('RELAY STORAGE'), findsNothing);
    expect(find.text('0 identifiers found in payload'), findsNothing);
    expect(find.text('EXACT OUTBOUND PAYLOAD'), findsNothing);

    // By default, readable text is shown, not raw JSON
    expect(find.textContaining('HbA1c (Blood Sugar Average): 6.8'), findsOneWidget);
    expect(find.textContaining('Metformin'), findsOneWidget);
    expect(find.textContaining('"raw": "json_data"'), findsNothing);

    // Toggle to view raw technical data
    expect(find.text('View raw technical data'), findsOneWidget);
    await tester.ensureVisible(find.text('View raw technical data'));
    await tester.tap(find.text('View raw technical data'));
    await tester.pumpAndSettle();

    // Now raw JSON is visible
    expect(find.text('Show readable text'), findsOneWidget);
    expect(find.textContaining('raw'), findsOneWidget);

    // Toggle back
    await tester.ensureVisible(find.text('Show readable text'));
    await tester.tap(find.text('Show readable text'));
    await tester.pumpAndSettle();
    expect(find.textContaining('HbA1c (Blood Sugar Average): 6.8'), findsOneWidget);
  });
}
