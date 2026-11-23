import 'package:flutter_test/flutter_test.dart';
import 'package:swaiva_app/core/ai/local_llm_service.dart';
import 'package:swaiva_app/core/database/app_database.dart';
import 'package:swaiva_app/core/database/models/document_entry.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('LocalLlmService & SQLite FTS5 Tests', () {
    test('checkAvailability returns a valid BuiltInAiAvailability status', () async {
      final service = LocalLlmService();
      final status = await service.checkAvailability();
      expect(status, isNotNull);
    });

    test('deterministic streaming fallback yields structured educational text', () async {
      final service = LocalLlmService();
      final stream = service.streamEducationalExplanation(
        userQuery: 'What is my fasting blood sugar?',
        verifiedFacts: ['Fasting Blood Glucose was 95 mg/dL on 2026-11-20 (Dr. Lal PathLabs)'],
        calculatedTrend: 'GLUCOSE_FASTING: +5.0 mg/dL (5.5%) change',
        dictionaryDescription: 'Fasting Blood Glucose: Measures blood sugar after an overnight fast.',
      );

      final chunks = await stream.toList();
      final combined = chunks.join();

      expect(combined.contains('Fasting Blood Glucose'), isTrue);
      expect(combined.contains('95 mg/dL'), isTrue);
      expect(combined.contains('GLUCOSE_FASTING'), isTrue);
    });

    test('SQLite FTS5 virtual table indexes OCR text and returns search matches', () {
      final db = AppDatabase.openInMemory();

      // FTS rows must belong to a document of the profile (invariant 5).
      for (final id in ['doc-fts-1', 'doc-fts-2']) {
        db.insertDocument(
          DocumentEntry(
            id: id,
            title: id,
            docType: DocType.labReport,
            encryptedFilePath: 'vault/$id.enc',
            mimeType: 'application/pdf',
            importedAt: 1770000000000,
            processingStatus: ProcessingStatus.verified,
          ),
          profileId: 1,
        );
      }

      db.insertOcrFts(
        docId: 'doc-fts-1',
        pageNum: 1,
        rawText: 'Dr. Lal PathLabs Total Cholesterol 195 mg/dL Triglycerides 150 mg/dL',
        profileId: 1,
      );

      db.insertOcrFts(
        docId: 'doc-fts-2',
        pageNum: 1,
        rawText: 'Apollo Diagnostics Glycated Hemoglobin HbA1c 6.8 %',
        profileId: 1,
      );

      // Search for 'Cholesterol'
      final cholResults = db.searchOcrFts('Cholesterol', profileId: 1);
      expect(cholResults.length, 1);
      expect(cholResults.first['doc_id'], 'doc-fts-1');
      expect((cholResults.first['raw_text'] as String).contains('195 mg/dL'), isTrue);

      // Search for 'HbA1c'
      final hba1cResults = db.searchOcrFts('HbA1c', profileId: 1);
      expect(hba1cResults.length, 1);
      expect(hba1cResults.first['doc_id'], 'doc-fts-2');

      // Delete document cascades to FTS5
      db.deleteDocument('doc-fts-1', profileId: 1);
      final afterDelete = db.searchOcrFts('Cholesterol', profileId: 1);
      expect(afterDelete, isEmpty);

      db.dispose();
    });
  });
}
