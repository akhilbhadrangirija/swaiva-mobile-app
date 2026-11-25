import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swaiva_app/core/ai/writer/writer_providers.dart';
import 'package:swaiva_app/core/database/app_database.dart';
import 'package:swaiva_app/core/database/models/consent_record.dart';
import 'package:swaiva_app/core/database/models/document_entry.dart';
import 'package:swaiva_app/core/firebase/firebase_bootstrap.dart';
import 'package:swaiva_app/core/firebase/firebase_providers.dart';
import 'package:swaiva_app/core/normalizer/biomarker_dictionary.dart';
import 'package:swaiva_app/features/consent/data/consent_repository.dart';
import 'package:swaiva_app/features/extraction/data/ocr_reader.dart';
import 'package:swaiva_app/features/extraction/presentation/report_read_flow.dart';
import 'package:swaiva_app/features/vault/presentation/vault_providers.dart';
import 'package:swaiva_app/shared/widgets/sw_components.dart';

import '../helpers/cloud_fakes.dart';

class _FakeOcr implements OcrReader {
  @override
  Future<OcrText> read({required List<int> bytes, required String mimeType}) async =>
      OcrText(
        'Fictional Diagnostics\nPatient Name: Ravi Kumar\n'
        'Collected 20/08/2026\nFasting Glucose 110 mg/dL 70-100',
        detectedReportDate: DateTime(2026, 8, 20).millisecondsSinceEpoch,
      );
}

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

  Widget app({bool flagship = false, bool cloudReady = true}) {
    final consents = ConsentRepository(db);
    return ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(db),
        cloudAvailabilityProvider.overrideWithValue(cloudReady
            ? const FirebaseBootstrapResult(CloudAvailability.ready)
            : FirebaseBootstrapResult.notConfigured),
        isFlagshipProvider.overrideWith((ref) async => flagship),
        ocrReaderFactoryProvider.overrideWithValue((_) => _FakeOcr()),
        biomarkerDictionaryProvider
            .overrideWith((ref) async => BiomarkerDictionary(const [])),
        cloudGatewayProvider
            .overrideWithValue(makeGateway(db, consents, gemini)),
      ],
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
    expect(find.textContaining('Suggested by Google AI'), findsOneWidget);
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

    expect(find.textContaining('off for this profile'), findsOneWidget);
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

  testWidgets('cancelling the review saves nothing', (tester) async {
    await tester.pumpWidget(app(cloudReady: false));
    await tester.tap(find.text('import'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Nothing leaves this phone'), findsOneWidget);
    await tester.tap(find.descendant(
        of: find.byKey(const ValueKey('draft-cancel')),
        matching: find.byTooltip('Close')));
    await tester.pumpAndSettle();
    expect(results, [0]);
    expect(db.getObservationsForDocument('d1', profileId: 1), isEmpty);
  });
}
