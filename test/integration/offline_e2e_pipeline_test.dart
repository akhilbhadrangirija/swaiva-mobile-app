import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:swaiva_app/core/ai/structured_extraction_service.dart';
import 'package:swaiva_app/core/database/app_database.dart';
import 'package:swaiva_app/core/database/models/document_entry.dart';
import 'package:swaiva_app/core/database/models/observation_entry.dart';
import 'package:swaiva_app/core/normalizer/biomarker_dictionary.dart';
import 'package:swaiva_app/core/security/encrypted_vault.dart';
import 'package:swaiva_app/core/security/keystore_provider.dart';
import 'package:swaiva_app/features/appointment_prep/domain/visit_brief_service.dart';
import 'package:swaiva_app/features/qa/domain/grounded_qa_service.dart';
import 'package:swaiva_app/features/trends/domain/trend_calculator.dart';
import 'package:swaiva_app/features/vault/data/document_vault_repository.dart';

void main() {
  group('PRD Invariant 1-4 & Acceptance Criteria: Full Offline E2E Pipeline', () {
    late Directory tempVaultDir;
    late AppDatabase db;
    late EncryptedVault vault;
    late DocumentVaultRepository repository;
    late BiomarkerDictionary dictionary;
    late StructuredExtractionService extractionService;
    late GroundedQaService qaService;
    late VisitBriefService briefService;

    setUp(() async {
      tempVaultDir = await Directory.systemTemp.createTemp('swaiva_e2e_vault_');
      db = AppDatabase.openInMemory();
      final keystore = KeystoreProvider();
      vault = EncryptedVault(
        keystoreProvider: keystore,
        customVaultDir: tempVaultDir.path,
      );
      repository = DocumentVaultRepository(db: db, vault: vault, profileId: 1);

      final jsonFile = File('assets/data/biomarker_dictionary.json');
      dictionary = BiomarkerDictionary.fromJsonString(
        jsonFile.readAsStringSync(),
      );
      extractionService = StructuredExtractionService(dictionary: dictionary);
      qaService = GroundedQaService(db: db, dictionary: dictionary, profileId: 1);
      briefService = VisitBriefService(db: db, profileId: 1);
    });

    tearDown(() async {
      db.dispose();
      if (await tempVaultDir.exists()) {
        await tempVaultDir.delete(recursive: true);
      }
    });

    test('Complete E2E Journey: Ingest -> OCR Extraction -> Timeline -> Trend -> QA -> A4 PDF -> Cascade Deletion', () async {
      // -----------------------------------------------------------------------
      // STAGE 1: INGEST FIRST LAB REPORT (Jan 2026)
      // -----------------------------------------------------------------------
      const rawPdf1 =
          '%PDF-1.4 Dr Lal PathLabs Patient Anil Kumar HbA1c 6.8 % Fasting Glucose 110 mg/dL Metformin 500mg';
      final doc1 = await repository.ingestBytes(
        bytes: utf8.encode(rawPdf1),
        title: 'Dr Lal PathLabs Blood Test',
        mimeType: 'application/pdf',
        providerName: 'Dr. Lal PathLabs',
        reportDate: 1767225600000, // Jan 2026
      );

      expect(doc1.processingStatus, ProcessingStatus.queued);

      // Verify file is encrypted on disk
      final file1 = File('${tempVaultDir.path}/${doc1.encryptedFilePath}');
      expect(await file1.exists(), isTrue);
      final rawFileBytes = await file1.readAsBytes();
      expect(
        utf8.decode(rawFileBytes, allowMalformed: true).contains('HbA1c'),
        isFalse,
      );

      // -----------------------------------------------------------------------
      // STAGE 2: OCR & STRUCTURED EXTRACTION
      // -----------------------------------------------------------------------
      final extraction1 = extractionService.processDocumentExtraction(
        docId: doc1.id,
        rawOcrText: rawPdf1,
        fallbackReportDate: doc1.reportDate,
        rawExtractionJson: {
          'doc_type': 'LAB_REPORT',
          'provider_name': 'Dr. Lal PathLabs',
          'observations': [
            {
              'raw_test_name': 'Glycosylated Hemoglobin',
              'value_numeric': 6.8,
              'value_text': '6.8',
              'unit': 'percent',
              'ref_range_raw': '4.0 - 5.6',
              'page_num': 1,
              'bbox': [0.1, 0.2, 0.4, 0.25],
              'confidence': 0.95,
            },
            {
              'raw_test_name': 'Fasting Blood Sugar',
              'value_numeric': 110.0,
              'value_text': '110',
              'unit': 'mg/dl',
              'ref_range_raw': '70.0 - 99.0',
              'page_num': 1,
              'bbox': [0.1, 0.3, 0.4, 0.35],
              'confidence': 0.92,
            },
          ],
          'medications': [
            {
              'drug_name_raw': 'Metformin 500mg',
              'generic_name': 'Metformin',
              'dosage': '500 mg',
              'frequency': '1-0-1',
              'page_num': 1,
              'bbox': [0.1, 0.5, 0.5, 0.55],
            },
          ],
          'clinical_events': <Map<String, dynamic>>[],
        },
      );

      db.insertObservations(extraction1.observations, profileId: 1);
      db.insertMedications(extraction1.medications, profileId: 1);
      db.updateDocument(
        doc1.copyWith(processingStatus: extraction1.finalStatus),
        profileId: 1,
      );

      // Assert verified observations stored
      final storedObs1 = db.getObservationsForDocument(doc1.id, profileId: 1);
      expect(storedObs1.length, 2);
      expect(storedObs1.first.canonicalCode, 'HBA1C');
      expect(storedObs1.first.abnormalFlag, AbnormalFlag.high);
      expect(storedObs1.first.unit, '%'); // Normalized unit

      // -----------------------------------------------------------------------
      // STAGE 3: INGEST SECOND LAB REPORT (May 2026) FOR LONGITUDINAL COMPARISON
      // -----------------------------------------------------------------------
      const rawPdf2 = '%PDF-1.4 Thyrocare Patient Anil Kumar HbA1c 6.4 %';
      final doc2 = await repository.ingestBytes(
        bytes: utf8.encode(rawPdf2),
        title: 'Thyrocare HbA1c Followup',
        mimeType: 'application/pdf',
        providerName: 'Thyrocare',
        reportDate: 1777593600000, // May 2026
      );

      final extraction2 = extractionService.processDocumentExtraction(
        docId: doc2.id,
        rawOcrText: rawPdf2,
        fallbackReportDate: doc2.reportDate,
        rawExtractionJson: {
          'doc_type': 'LAB_REPORT',
          'provider_name': 'Thyrocare',
          'observations': [
            {
              'raw_test_name': 'HbA1c',
              'value_numeric': 6.4,
              'value_text': '6.4',
              'unit': '%',
              'ref_range_raw': '4.0 - 5.6',
              'page_num': 1,
              'bbox': [0.1, 0.2, 0.4, 0.25],
              'confidence': 0.95,
            },
          ],
          'medications': <Map<String, dynamic>>[],
          'clinical_events': <Map<String, dynamic>>[],
        },
      );

      db.insertObservations(extraction2.observations, profileId: 1);
      db.updateDocument(
        doc2.copyWith(processingStatus: extraction2.finalStatus),
        profileId: 1,
      );

      // -----------------------------------------------------------------------
      // STAGE 4: LONGITUDINAL BIOMARKER TRENDS (FEAT-04)
      // -----------------------------------------------------------------------
      final allDocs = db.getAllDocuments(profileId: 1);
      expect(allDocs.length, 2);
      expect(allDocs.first.id, doc2.id); // Newer report date first

      final allObservations = allDocs
          .expand((d) => db.getObservationsForDocument(d.id, profileId: 1))
          .toList();
      final trends = TrendCalculator.computeTrends(
        allObservations,
        minCount: 2,
      );

      expect(trends.length, 1);
      final hba1cTrend = trends.first;
      expect(hba1cTrend.canonicalCode, 'HBA1C');
      expect(hba1cTrend.latestObservation.valueNumeric, 6.4);
      expect(hba1cTrend.previousObservation?.valueNumeric, 6.8);
      // Prior was 6.8, latest is 6.4 -> delta is -0.4
      expect((hba1cTrend.deltaFromPrevious! - (-0.4)).abs() < 0.001, isTrue);

      // -----------------------------------------------------------------------
      // STAGE 5: GROUNDED Q&A & CITATION VERIFICATION (FEAT-05)
      // -----------------------------------------------------------------------
      final qaResponse = await qaService.answerQuestion(
        'What was my last HbA1c?',
      );

      expect(qaResponse.isDeflected, isFalse);
      expect(qaResponse.sourceFacts.isNotEmpty, isTrue);
      final fact = qaResponse.sourceFacts.last; // latest
      expect(fact.statement.contains('6.4 %'), isTrue);
      expect(fact.documentId, doc2.id);
      expect(fact.pageNum, 1);
      expect(
        qaResponse.educationalExplanation.contains('Glycosylated Hemoglobin'),
        isTrue,
      );

      // -----------------------------------------------------------------------
      // STAGE 6: APPOINTMENT VISIT BRIEF & A4 PDF EXPORT (FEAT-06)
      // -----------------------------------------------------------------------
      final brief = briefService.buildBrief(timeframe: BriefTimeframe.allTime);
      expect(brief.abnormalTrends.isNotEmpty, isTrue);
      expect(brief.medications.isNotEmpty, isTrue);
      expect(brief.clarifyingQuestions.isNotEmpty, isTrue);

      final pdfBytes = await briefService.generatePdfBytes(brief);
      expect(pdfBytes.length, greaterThan(2000));
      expect(utf8.decode(pdfBytes.sublist(0, 4)), '%PDF');

      // -----------------------------------------------------------------------
      // STAGE 7: CITATION INTEGRITY & CASCADING DELETION (PRD Invariant 3)
      // -----------------------------------------------------------------------
      // Delete doc1 -> must cascade delete doc1's observations, while preserving doc2's
      await repository.deleteDocument(doc1.id);

      expect(db.getDocumentById(doc1.id, profileId: 1), isNull);
      expect(db.getObservationsForDocument(doc1.id, profileId: 1).isEmpty, isTrue);
      expect(db.getMedicationsForDocument(doc1.id, profileId: 1).isEmpty, isTrue);

      // doc2 observations must remain intact
      expect(db.getObservationsForDocument(doc2.id, profileId: 1).length, 1);
    });
  });
}
