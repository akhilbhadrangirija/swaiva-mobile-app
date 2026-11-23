import 'package:flutter_test/flutter_test.dart';
import 'package:swaiva_app/core/database/app_database.dart';
import 'package:swaiva_app/core/database/models/document_entry.dart';
import 'package:swaiva_app/core/database/models/observation_entry.dart';
import 'package:swaiva_app/core/normalizer/biomarker_dictionary.dart';
import 'package:swaiva_app/features/extraction/domain/cloud_extractor.dart';
import 'package:swaiva_app/features/extraction/domain/draft_result.dart';
import 'package:swaiva_app/features/extraction/domain/draft_saver.dart';
import 'package:swaiva_app/features/extraction/domain/extraction_router.dart';

DocumentEntry _doc(String id) => DocumentEntry(
  id: id,
  title: 'Fictional sugar panel',
  docType: DocType.labReport,
  encryptedFilePath: 'vault/$id.enc',
  mimeType: 'image/jpeg',
  importedAt: DateTime(2026, 11, 23).millisecondsSinceEpoch,
  processingStatus: ProcessingStatus.needsReview,
);

void main() {
  const source = '''
Fictional Diagnostics
Patient Name: [NAME_REDACTED]
Fasting Glucose 110 mg/dL 70-100
HbA1c 6.8 % 4.0-5.6
''';

  group('CloudExtractor.parse', () {
    test('keeps rows whose value is printed in the text', () {
      final rows = CloudExtractor.parse({
        'results': [
          {
            'test_name': 'Fasting Glucose',
            'value': '110',
            'unit': 'mg/dL',
            'reference_range': '70-100',
          },
          {'test_name': 'HbA1c', 'value': '6.8', 'unit': '%'},
        ],
      }, sourceText: source);
      expect(rows.map((r) => r.valueText), ['110', '6.8']);
      expect(rows.first.source, DraftSource.cloud);
      expect(rows.first.refText, '70-100');
    });

    test('drops values the model invented', () {
      final rows = CloudExtractor.parse({
        'results': [
          {'test_name': 'Fasting Glucose', 'value': '120'},
          {'test_name': 'Fasting Glucose', 'value': '11'}, // part of 110
          {'test_name': 'HbA1c', 'value': '6.'},
          {'test_name': '', 'value': '110'},
        ],
      }, sourceText: source);
      expect(rows, isEmpty);
    });

    test('tolerates malformed replies', () {
      expect(CloudExtractor.parse({'results': 'nope'}, sourceText: source),
          isEmpty);
      expect(CloudExtractor.parse({}, sourceText: source), isEmpty);
      expect(
          CloudExtractor.parse({
            'results': [42, null]
          }, sourceText: source),
          isEmpty);
    });

    test('schema requires test_name and value', () {
      final items = ((kExtractionSchema['properties'] as Map)['results']
          as Map)['items'] as Map;
      expect(items['required'], ['test_name', 'value']);
    });
  });

  group('DraftResult.parseRange', () {
    test('printed range forms', () {
      expect(DraftResult.parseRange('70-100'), (70.0, 100.0));
      expect(DraftResult.parseRange('70 – 100 mg/dL'), (70.0, 100.0));
      expect(DraftResult.parseRange('4.0 to 5.6'), (4.0, 5.6));
      expect(DraftResult.parseRange('< 200'), (null, 200.0));
      expect(DraftResult.parseRange('> 40'), (40.0, null));
      expect(DraftResult.parseRange('Negative'), (null, null));
      expect(DraftResult.parseRange(''), (null, null));
    });
  });

  group('ExtractionRouter (D-020)', () {
    test('flagship keeps on-device extraction', () {
      expect(
        ExtractionRouter.choose(
            isFlagship: true, readReportGranted: true, cloudReady: true),
        ExtractionPath.onDevice,
      );
    });
    test('everyday + read_report on + cloud ready -> cloud', () {
      expect(
        ExtractionRouter.choose(
            isFlagship: false, readReportGranted: true, cloudReady: true),
        ExtractionPath.cloud,
      );
    });
    test('everyday + consent off or cloud not ready -> manual', () {
      expect(
        ExtractionRouter.choose(
            isFlagship: false, readReportGranted: false, cloudReady: true),
        ExtractionPath.manual,
      );
      expect(
        ExtractionRouter.choose(
            isFlagship: false, readReportGranted: true, cloudReady: false),
        ExtractionPath.manual,
      );
    });
  });

  group('DraftSaver', () {
    late AppDatabase db;
    setUp(() {
      db = AppDatabase.openInMemory();
      db.insertParentProfile('Kamala');
      db.insertDocument(_doc('p-doc'), profileId: 2);
    });
    tearDown(() => db.dispose());

    test('saves complete rows with Dart-computed flags, verified', () {
      final date = DateTime(2026, 8, 20).millisecondsSinceEpoch;
      final n = DraftSaver(db: db, dictionary: BiomarkerDictionary(const []))
          .save(
        profileId: 2,
        docId: 'p-doc',
        observedAt: date,
        ocrText: 'Fasting Glucose 110 mg/dL. Call 9876543210',
        drafts: [
          DraftResult(
              testName: 'Fasting Glucose',
              valueText: '110',
              unit: 'mg/dL',
              refText: '70-100'),
          DraftResult(testName: 'HbA1c', valueText: '5.2', refText: '4.0-5.6'),
          DraftResult(testName: 'Vitamin D', valueText: '18', refText: '> 30'),
          DraftResult(testName: 'Urine sugar', valueText: 'Nil'),
          DraftResult(testName: '', valueText: '1'), // incomplete: skipped
        ],
      );
      expect(n, 4);
      final obs = db.getObservationsForDocument('p-doc', profileId: 2);
      final byName = {for (final o in obs) o.rawTestName: o};
      expect(byName['Fasting Glucose']!.abnormalFlag, AbnormalFlag.high);
      expect(byName['HbA1c']!.abnormalFlag, AbnormalFlag.normal);
      expect(byName['Vitamin D']!.abnormalFlag, AbnormalFlag.low);
      expect(byName['Urine sugar']!.abnormalFlag, AbnormalFlag.unknown);
      expect(obs.every((o) => o.isUserVerified && o.observedAt == date), isTrue);
      expect(db.getObservationsForDocument('p-doc', profileId: 1), isEmpty);

      final doc = db.getDocumentById('p-doc', profileId: 2)!;
      expect(doc.processingStatus, ProcessingStatus.verified);
      expect(doc.reportDate, date);

      final fts = db.searchOcrFts('Glucose', profileId: 2).single;
      expect(fts['raw_text'], isNot(contains('9876543210')),
          reason: 'indexed text is scrubbed');
    });

    test("refuses to save into a document of another profile", () {
      expect(
        () => DraftSaver(db: db, dictionary: BiomarkerDictionary(const []))
            .save(
          profileId: 1,
          docId: 'p-doc',
          observedAt: 0,
          drafts: [DraftResult(testName: 'X', valueText: '1')],
        ),
        throwsArgumentError,
      );
    });
  });
}
