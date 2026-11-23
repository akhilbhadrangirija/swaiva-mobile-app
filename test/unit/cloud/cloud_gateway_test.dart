import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:swaiva_app/core/ai/grounding/fact.dart';
import 'package:swaiva_app/core/ai/grounding/fact_prompt_builder.dart';
import 'package:swaiva_app/core/cloud/cloud_config.dart';
import 'package:swaiva_app/core/cloud/cloud_gateway.dart';
import 'package:swaiva_app/core/cloud/payload_guard.dart';
import 'package:swaiva_app/core/database/app_database.dart';
import 'package:swaiva_app/core/database/models/consent_record.dart';
import 'package:swaiva_app/core/firebase/firebase_bootstrap.dart';
import 'package:swaiva_app/features/consent/data/consent_repository.dart';

import '../../helpers/cloud_fakes.dart';

void main() {
  late AppDatabase db;
  late ConsentRepository consents;
  late FakeGeminiClient client;

  WriterRequest req({
    int profileId = 1,
    ConsentPurpose purpose = ConsentPurpose.explain,
    String question = 'Has my fasting glucose changed?',
  }) => WriterRequest(
    purpose: purpose,
    profileId: profileId,
    task: WriterTask.answer,
    question: question,
    facts: glucoseFacts(),
  );

  setUp(() {
    db = AppDatabase.openInMemory();
    db.renameProfile(1, 'Alex');
    db.insertParentProfile('Kamala');
    consents = ConsentRepository(db);
    client = FakeGeminiClient();
  });
  tearDown(() => db.dispose());

  group('consent gating (invariants 2, 3)', () {
    test('no consent answered -> blocked, nothing sent, nothing logged',
        () async {
      final g = makeGateway(db, consents, client);
      await expectLater(
        g.write(req()),
        throwsA(isA<CloudCallBlocked>().having(
            (e) => e.reason, 'reason', CloudBlockReason.consentNotAnswered)),
      );
      expect(client.prompts, isEmpty);
      expect(db.getSendLog(profileId: 1), isEmpty);
    });

    test('consent off -> blocked', () async {
      consents.grant(1, ConsentPurpose.explain, agreedBySubject: true);
      consents.revoke(1, ConsentPurpose.explain);
      final g = makeGateway(db, consents, client);
      await expectLater(
        g.write(req()),
        throwsA(isA<CloudCallBlocked>()
            .having((e) => e.reason, 'reason', CloudBlockReason.consentOff)),
      );
      expect(client.prompts, isEmpty);
    });

    test('consent is per purpose', () async {
      consents.grant(1, ConsentPurpose.readReport, agreedBySubject: true);
      final g = makeGateway(db, consents, client);
      await expectLater(g.write(req()), throwsA(isA<CloudCallBlocked>()));
      expect(client.prompts, isEmpty);
    });

    test("the user's consent never covers the parent's profile", () async {
      consents.grant(1, ConsentPurpose.explain, agreedBySubject: true);
      final g = makeGateway(db, consents, client);
      await expectLater(
          g.write(req(profileId: 2)), throwsA(isA<CloudCallBlocked>()));
      expect(client.prompts, isEmpty);
    });

    test('parent consent needs the parent\'s own agreement', () {
      expect(
        () => consents.grant(2, ConsentPurpose.explain, agreedBySubject: false),
        throwsA(isA<ParentAgreementRequired>()),
      );
      expect(consents.isGranted(2, ConsentPurpose.explain), isFalse);
      consents.grant(2, ConsentPurpose.explain, agreedBySubject: true);
      expect(consents.isGranted(2, ConsentPurpose.explain), isTrue);
    });

    test('turning a switch off drops a call that is already queued',
        () async {
      consents.grant(1, ConsentPurpose.explain, agreedBySubject: true);
      final g = makeGateway(db, consents, client);
      client.gate = Completer<void>();

      final first = g.write(req());
      await Future<void>.delayed(Duration.zero);
      final second = g.write(req(question: 'What was my last glucose?'));
      await Future<void>.delayed(Duration.zero);

      consents.revoke(1, ConsentPurpose.explain);
      client.gate!.complete();

      await first; // was already in flight
      await expectLater(second, throwsA(isA<CloudCallBlocked>()));
      expect(client.prompts, hasLength(1), reason: 'queued call never sent');
      expect(db.getSendLog(profileId: 1), hasLength(1));
    });
  });

  group('availability', () {
    setUp(() => consents.grant(1, ConsentPurpose.explain, agreedBySubject: true));

    test('Firebase not configured -> blocked', () async {
      final g = makeGateway(db, consents, client,
          availability: FirebaseBootstrapResult.notConfigured);
      await expectLater(
        g.write(req()),
        throwsA(isA<CloudCallBlocked>().having(
            (e) => e.reason, 'reason', CloudBlockReason.notConfigured)),
      );
    });

    test('Remote Config kill switch -> blocked', () async {
      final g = makeGateway(db, consents, client,
          config: const CloudConfig(cloudEnabled: false));
      await expectLater(
        g.write(req()),
        throwsA(isA<CloudCallBlocked>().having(
            (e) => e.reason, 'reason', CloudBlockReason.cloudDisabled)),
      );
      expect(client.prompts, isEmpty);
    });
  });

  group('payload (invariant 1) and send log (invariant 4)', () {
    setUp(() {
      consents.grant(1, ConsentPurpose.explain, agreedBySubject: true);
      consents.grant(2, ConsentPurpose.explain, agreedBySubject: true);
    });

    test('payload holds only purpose, question and fact lines', () async {
      final g = makeGateway(db, consents, client);
      await g.write(req());
      final sent = client.prompts.single;
      expect(sent, contains('Purpose: explain'));
      expect(sent, contains('[f1] Fasting glucose: 110 mg/dL (printed range 70-100), 3 months ago'));
      // Local-only provenance never leaves.
      expect(sent, isNot(contains('Fictional Diagnostics')));
      expect(sent, isNot(contains('b1c2d3e4')));
      expect(sent, isNot(contains('2026')));
      expect(sent, isNot(contains('Alex')));
      expect(sent, isNot(contains('Kamala')));
      expect(client.models.single, 'gemini-2.5-flash');
    });

    test('question identifiers are removed before sending', () async {
      final g = makeGateway(db, consents, client);
      await g.write(req(
        profileId: 2,
        question: "Is Kamala's sugar from 12/08/2026 OK? Call 9876543210",
      ));
      final sent = client.prompts.single;
      expect(sent, isNot(contains('Kamala')));
      expect(sent, isNot(contains('9876543210')));
      expect(sent, isNot(contains('12/08/2026')));
    });

    test('a payload failing the guard is never sent and never logged',
        () async {
      final g = makeGateway(db, consents, client);
      final bad = WriterRequest(
        purpose: ConsentPurpose.explain,
        profileId: 1,
        task: WriterTask.answer,
        question: 'q',
        facts: [
          glucoseFacts().first,
          Fact(
            id: 'f2',
            testName: 'Glucose (ref by Dr Rao)', // a name in OCR'd test name
            valueText: '104',
            unit: 'mg/dL',
            observedAt: DateTime(2026, 5, 1),
            reportId: 'r',
            reportTitle: 't',
          ),
        ],
      );
      await expectLater(g.write(bad), throwsA(isA<PayloadRejected>()));
      expect(client.prompts, isEmpty);
      expect(db.getSendLog(profileId: 1), isEmpty);
    });

    test('each call writes one send_log row with counts only', () async {
      final g = makeGateway(db, consents, client,
          config: CloudConfig.fromRaw(geminiModel: 'gemini-2.5-flash-lite'));
      await g.write(req());
      final log = db.getSendLog(profileId: 1).single;
      expect(log.purpose, ConsentPurpose.explain);
      expect(log.provider, 'google');
      expect(log.model, 'gemini-2.5-flash-lite');
      expect(log.factCount, 2);
      expect(log.charsSent, client.prompts.single.length);
      expect(db.getSendLog(profileId: 2), isEmpty);
    });

    test('a call that fails after sending is still logged', () async {
      client.error = Exception('network');
      final g = makeGateway(db, consents, client);
      await expectLater(g.write(req()), throwsException);
      expect(db.getSendLog(profileId: 1), hasLength(1));
    });

    test('extraction sends scrubbed, date-free text with a JSON schema',
        () async {
      consents.grant(1, ConsentPurpose.readReport, agreedBySubject: true);
      client.reply = (_) => '{"results": []}';
      final g = makeGateway(db, consents, client);
      final out = await g.extractReport(
        profileId: 1,
        scrubbedText: 'Collected 12/08/2026\nFasting Glucose 110 mg/dL 70-100',
        jsonSchema: const {'type': 'object'},
      );
      expect(out, {'results': <dynamic>[]});
      final sent = client.prompts.single;
      expect(sent, isNot(contains('12/08/2026')));
      expect(sent, contains('Fasting Glucose 110 mg/dL 70-100'));
      expect(client.schemas.single, isNotNull);
      expect(db.getSendLog(profileId: 1).single.purpose,
          ConsentPurpose.readReport);
    });
  });

  group('architecture (invariants 7, single gateway)', () {
    test('payload logging in the gateway is inside kDebugMode', () {
      final src = File('lib/core/cloud/cloud_gateway.dart').readAsStringSync();
      final logIdx = src.indexOf("debugPrint('[CloudGateway]");
      expect(logIdx, greaterThan(0));
      final guard = src.lastIndexOf('if (kDebugMode)', logIdx);
      expect(guard, greaterThan(0));
      expect(logIdx - guard, lessThan(400),
          reason: 'payload debugPrint must sit inside the kDebugMode block');
      expect(RegExp(r'\bprint\(').hasMatch(src), isFalse);
    });

    test('no other file logs payload text', () {
      final offenders = Directory('lib')
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'))
          .where((f) => !f.path.endsWith('cloud_gateway.dart'))
          .where((f) => RegExp(r'debugPrint\([^)]*payload', caseSensitive: false)
              .hasMatch(f.readAsStringSync()))
          .map((f) => f.path)
          .toList();
      expect(offenders, isEmpty);
    });
  });
}
