import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swaiva_app/core/ai/writer/writer_providers.dart';
import 'package:swaiva_app/core/database/app_database.dart';
import 'package:swaiva_app/core/database/models/consent_record.dart';
import 'package:swaiva_app/core/database/models/document_entry.dart';
import 'package:swaiva_app/core/database/models/observation_entry.dart';
import 'package:swaiva_app/core/firebase/firebase_bootstrap.dart';
import 'package:swaiva_app/core/firebase/firebase_providers.dart';
import 'package:swaiva_app/core/normalizer/biomarker_dictionary.dart';
import 'package:swaiva_app/features/consent/data/consent_repository.dart';
import 'package:swaiva_app/features/extraction/data/ocr_reader.dart';
import 'package:swaiva_app/features/extraction/domain/draft_result.dart';
import 'package:swaiva_app/features/extraction/presentation/report_read_flow.dart';
import 'package:swaiva_app/features/vault/presentation/vault_providers.dart';
import 'package:swaiva_app/shared/widgets/sw_components.dart';

import '../helpers/cloud_fakes.dart';
import '../helpers/shell_harness.dart';

class _FakeOcr implements OcrReader {
  final List<DraftResult> localRows;
  _FakeOcr({this.localRows = const []});

  @override
  Future<OcrText> read({required List<int> bytes, required String mimeType}) async =>
      OcrText(
        'Fictional Diagnostics\nPatient Name: Ravi Kumar\n'
        'Collected 20/08/2026\nFasting Glucose 110 mg/dL 70-100',
        detectedReportDate: DateTime(2026, 8, 20).millisecondsSinceEpoch,
        localRows: localRows,
      );
}

BiomarkerDictionary _shippedDictionary() => BiomarkerDictionary.fromJsonString(
      File('assets/data/biomarker_dictionary.json').readAsStringSync(),
    );

void main() {
  late AppDatabase db;
  late FakeGeminiClient gemini;
  late List<int?> results;

  setUp(() {
    db = AppDatabase.openInMemory();
    db.insertDocument(
      DocumentEntry(
        id: 'd1',
        title: 'Sugar panel photo',
        docType: DocType.labReport,
        encryptedFilePath: 'vault/d1.enc',
        mimeType: 'image/jpeg',
        importedAt: DateTime(2026, 11, 23).millisecondsSinceEpoch,
        processingStatus: ProcessingStatus.queued,
      ),
      profileId: 1,
    );
    gemini = FakeGeminiClient(
      reply: (_) => '{"results":[{"test_name":"Fasting Glucose","value":"110",'
          '"unit":"mg/dL","reference_range":"70-100"},'
          '{"test_name":"Made up","value":"999"}]}',
    );
    results = [];
  });
  tearDown(() => db.dispose());

  List<Override> overrides({
    bool flagship = false,
    bool cloudReady = true,
    BiomarkerDictionary? dictionary,
    OcrReader? ocr,
  }) {
    final consents = ConsentRepository(db);
    return [
      databaseProvider.overrideWithValue(db),
      cloudAvailabilityProvider.overrideWithValue(cloudReady
          ? const FirebaseBootstrapResult(CloudAvailability.ready)
          : FirebaseBootstrapResult.notConfigured),
      isFlagshipProvider.overrideWith((ref) async => flagship),
      ocrReaderFactoryProvider.overrideWithValue((_) => ocr ?? _FakeOcr()),
      biomarkerDictionaryProvider.overrideWith(
          (ref) async => dictionary ?? BiomarkerDictionary(const [])),
      cloudGatewayProvider
          .overrideWithValue(makeGateway(db, consents, gemini)),
    ];
  }

  Widget app({
    bool flagship = false,
    bool cloudReady = true,
    BiomarkerDictionary? dictionary,
    OcrReader? ocr,
  }) {
    return ProviderScope(
      overrides: overrides(
        flagship: flagship,
        cloudReady: cloudReady,
        dictionary: dictionary,
        ocr: ocr,
      ),
      child: MaterialApp(
        home: Consumer(
          builder: (context, ref, _) => Scaffold(
            body: ElevatedButton(
              onPressed: () async => results.add(
                await ReportReadFlow.runIfNotFlagship(
                  context,
                  ref,
                  doc: db.getDocumentById('d1', profileId: 1)!,
                  bytes: const [1, 2, 3],
                  profileId: 1,
                ),
              ),
              child: const Text('import'),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('flagship returns null: caller keeps on-device extraction',
      (tester) async {
    await tester.pumpWidget(app(flagship: true));
    await tester.tap(find.text('import'));
    await tester.pumpAndSettle();
    expect(results, [null]);
    expect(gemini.prompts, isEmpty);
  });

  testWidgets(
      'everyday + read_report on: Gemini rows reviewed, then saved',
      (tester) async {
    db.insertConsent(
        profileId: 1,
        purpose: ConsentPurpose.readReport,
        granted: true,
        noticeVersion: 'v1');
    await tester.pumpWidget(app());
    await tester.tap(find.text('import'));
    await tester.pumpAndSettle();

    // Review screen before anything is saved.
    expect(find.text('Check results'), findsOneWidget);
    expect(find.text('Google AI · names removed'), findsOneWidget);
    await _openInfo(tester);
    expect(find.textContaining('Suggested by Google AI'), findsOneWidget);
    expect(find.textContaining('names, ID numbers and dates were removed'),
        findsOneWidget);
    await _closeInfo(tester);
    expect(find.widgetWithText(TextFormField, '110'), findsOneWidget);
    expect(find.widgetWithText(TextFormField, '999'), findsNothing,
        reason: 'invented value dropped');
    expect(db.getObservationsForDocument('d1', profileId: 1), isEmpty);

    // What was sent: scrubbed, no name, no date.
    final sent = gemini.prompts.single;
    expect(sent, isNot(contains('Ravi')));
    expect(sent, isNot(contains('20/08/2026')));
    expect(db.getSendLog(profileId: 1).single.purpose,
        ConsentPurpose.readReport);

    await tester.tap(find.byKey(const ValueKey('draft-save')));
    await tester.pumpAndSettle();
    expect(results, [1]);
    final obs = db.getObservationsForDocument('d1', profileId: 1).single;
    expect(obs.valueText, '110');
    expect(DateTime.fromMillisecondsSinceEpoch(obs.observedAt),
        DateTime(2026, 8, 20), reason: 'date detected on the phone');
  });

  testWidgets('everyday + read_report off: manual entry, nothing sent',
      (tester) async {
    db.insertConsent(
        profileId: 1,
        purpose: ConsentPurpose.readReport,
        granted: false,
        noticeVersion: 'v1');
    await tester.pumpWidget(app());
    await tester.tap(find.text('import'));
    await tester.pumpAndSettle();

    expect(find.text('Nothing sent'), findsOneWidget);
    await _openInfo(tester);
    expect(find.textContaining('off for this profile'), findsOneWidget);
    await _closeInfo(tester);
    expect(gemini.prompts, isEmpty);
    expect(db.getSendLog(profileId: 1), isEmpty);

    // Save is disabled until a row is complete.
    final save = tester.widget<SwButton>(
        find.byKey(const ValueKey('draft-save')));
    expect(save.onPressed, isNull);

    await tester.enterText(find.byKey(const ValueKey('draft-test-0')), 'TSH');
    await tester.enterText(find.byKey(const ValueKey('draft-value-0')), '3.1');
    await tester.enterText(
        find.byKey(const ValueKey('draft-range-0')), '0.4-4.0');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('draft-save')));
    await tester.pumpAndSettle();

    expect(results, [1]);
    expect(db.getObservationsForDocument('d1', profileId: 1).single.rawTestName,
        'TSH');
  });

  testWidgets('first import shows the read_report notice', (tester) async {
    await tester.pumpWidget(app());
    await tester.tap(find.text('import'));
    await tester.pumpAndSettle();
    expect(find.text('Read a report with Google AI'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('consent-decline')));
    await tester.tap(find.byKey(const ValueKey('consent-decline')));
    await tester.pumpAndSettle();
    expect(find.text('Check results'), findsOneWidget);
    expect(gemini.prompts, isEmpty);
  });

  testWidgets(
      'started from a tab: Check results covers the shell nav, Save is '
      'tappable', (tester) async {
    db.insertConsent(
        profileId: 1,
        purpose: ConsentPurpose.readReport,
        granted: false,
        noticeVersion: 'v1');
    await tester.pumpWidget(shellHarness(
      overrides: overrides(dictionary: _shippedDictionary()),
      tab: (context) => Consumer(
        builder: (context, ref, _) => Center(
          child: ElevatedButton(
            onPressed: () async => results.add(
              await ReportReadFlow.runIfNotFlagship(
                context,
                ref,
                doc: db.getDocumentById('d1', profileId: 1)!,
                bytes: const [1, 2, 3],
                profileId: 1,
              ),
            ),
            child: const Text('import'),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('shell-nav')), findsOneWidget);
    await tester.tap(find.text('import'));
    await tester.pumpAndSettle();

    expect(find.text('Check results'), findsOneWidget);
    final save = find.byKey(const ValueKey('draft-save'));
    expect(isHittable(tester, save), isTrue,
        reason: 'the floating nav and add button must not cover Save');
    expect(find.byKey(const Key('shell-nav')).hitTestable(), findsNothing,
        reason: 'the review screen covers the nav');
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(results, [1]);
  });

  testWidgets('cancelling the review saves nothing', (tester) async {
    await tester.pumpWidget(app(cloudReady: false));
    await tester.tap(find.text('import'));
    await tester.pumpAndSettle();
    await _openInfo(tester);
    expect(find.textContaining('Nothing leaves this phone'), findsOneWidget);
    await _closeInfo(tester);
    await tester.tap(find.descendant(
        of: find.byKey(const ValueKey('draft-cancel')),
        matching: find.byTooltip('Close')));
    await tester.pumpAndSettle();
    expect(results, [0]);
    expect(db.getObservationsForDocument('d1', profileId: 1), isEmpty);
  });

  group('rows read on this phone (issue 001)', () {
    void consent(bool granted) => db.insertConsent(
        profileId: 1,
        purpose: ConsentPurpose.readReport,
        granted: granted,
        noticeVersion: 'v1');

    testWidgets('read_report off: rows are pre-filled, nothing is sent',
        (tester) async {
      consent(false);
      await tester.pumpWidget(app(dictionary: _shippedDictionary()));
      await tester.tap(find.text('import'));
      await tester.pumpAndSettle();

      expect(find.text('Read on this phone'), findsOneWidget);
      await _openInfo(tester);
      expect(find.textContaining('read on this phone'), findsOneWidget);
      expect(find.textContaining('nothing was sent'), findsOneWidget);
      await _closeInfo(tester);
      expect(find.widgetWithText(TextFormField, '110'), findsOneWidget);
      expect(find.widgetWithText(TextFormField, '70-100'), findsOneWidget);
      expect(gemini.prompts, isEmpty);
      expect(db.getSendLog(profileId: 1), isEmpty);
      expect(db.getObservationsForDocument('d1', profileId: 1), isEmpty,
          reason: 'nothing saved before Save');

      await tester.tap(find.byKey(const ValueKey('draft-save')));
      await tester.pumpAndSettle();
      expect(results, [1]);
      final obs = db.getObservationsForDocument('d1', profileId: 1).single;
      expect(obs.canonicalCode, 'GLU_FASTING');
      expect(obs.valueText, '110');
      expect(obs.unit, 'mg/dL');
      expect(obs.abnormalFlag, AbnormalFlag.high);
      expect(obs.isUserVerified, isTrue);
    });

    testWidgets('cloud not configured: rows are pre-filled on the phone',
        (tester) async {
      await tester.pumpWidget(
          app(cloudReady: false, dictionary: _shippedDictionary()));
      await tester.tap(find.text('import'));
      await tester.pumpAndSettle();
      await _openInfo(tester);
    expect(find.textContaining('Nothing leaves this phone'), findsOneWidget);
    await _closeInfo(tester);
      expect(find.widgetWithText(TextFormField, '110'), findsOneWidget);
      expect(gemini.prompts, isEmpty);
    });

    testWidgets('Gemini fails: rows read on this phone are shown instead',
        (tester) async {
      consent(true);
      gemini.error = Exception('network down');
      await tester.pumpWidget(app(dictionary: _shippedDictionary()));
      await tester.tap(find.text('import'));
      await tester.pumpAndSettle();
      expect(find.text('AI unavailable'), findsOneWidget);
      await _openInfo(tester);
      expect(find.textContaining('could not be read with AI'), findsOneWidget);
      expect(find.textContaining('read on this phone'), findsOneWidget);
      await _closeInfo(tester);
      expect(find.widgetWithText(TextFormField, '110'), findsOneWidget);
    });

    testWidgets('Gemini finds nothing: rows read on this phone are shown',
        (tester) async {
      consent(true);
      gemini.reply = (_) => '{"results":[]}';
      await tester.pumpWidget(app(dictionary: _shippedDictionary()));
      await tester.tap(find.text('import'));
      await tester.pumpAndSettle();
      expect(find.text('Google AI · none found'), findsOneWidget);
      await _openInfo(tester);
      expect(find.textContaining('found no results'), findsOneWidget);
      await _closeInfo(tester);
      expect(find.widgetWithText(TextFormField, '110'), findsOneWidget);
    });

    testWidgets('Gemini rows win over rows read on this phone',
        (tester) async {
      consent(true);
      await tester.pumpWidget(app(
        dictionary: _shippedDictionary(),
        ocr: _FakeOcr(localRows: [
          DraftResult(
              testName: 'TSH', valueText: '3.1', source: DraftSource.onDevice),
        ]),
      ));
      await tester.tap(find.text('import'));
      await tester.pumpAndSettle();
      expect(find.text('Google AI · names removed'), findsOneWidget);
      expect(find.widgetWithText(TextFormField, '110'), findsOneWidget);
      expect(find.widgetWithText(TextFormField, '3.1'), findsNothing);
    });

    testWidgets('layout rows from OCR are used before the text fallback',
        (tester) async {
      consent(false);
      await tester.pumpWidget(app(
        dictionary: _shippedDictionary(),
        ocr: _FakeOcr(localRows: [
          DraftResult(
              testName: 'TSH', valueText: '3.1', source: DraftSource.onDevice),
        ]),
      ));
      await tester.tap(find.text('import'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(TextFormField, '3.1'), findsOneWidget);
      expect(find.widgetWithText(TextFormField, '110'), findsNothing);
    });
  });
}

Future<void> _openInfo(WidgetTester tester) async {
  await tester.tap(find.byTooltip('More info'));
  await tester.pumpAndSettle();
}

Future<void> _closeInfo(WidgetTester tester) async {
  await tester.tap(find.text('Got it'));
  await tester.pumpAndSettle();
}
