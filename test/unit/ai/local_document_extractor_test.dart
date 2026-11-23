import 'dart:io';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:swaiva_app/core/ai/local_document_extractor.dart';
import 'package:swaiva_app/core/database/app_database.dart';
import 'package:swaiva_app/core/database/models/document_entry.dart';
import 'package:swaiva_app/core/database/models/observation_entry.dart';
import 'package:swaiva_app/core/normalizer/biomarker_dictionary.dart';

void main() {
  group('LocalDocumentExtractor On-Device Parsing Suite', () {
    late AppDatabase db;
    late BiomarkerDictionary dictionary;
    late LocalDocumentExtractor extractor;

    setUp(() {
      db = AppDatabase.openInMemory();
      final jsonFile = File('assets/data/biomarker_dictionary.json');
      dictionary = BiomarkerDictionary.fromJsonString(
        jsonFile.readAsStringSync(),
      );
      extractor = LocalDocumentExtractor(dictionary: dictionary);
    });

    tearDown(() {
      db.dispose();
    });

    test('Extracts canonical biomarkers, values, units, and ranges from raw lab text', () async {
      final doc = DocumentEntry(
        id: 'doc_test_1',
        title: 'Apollo Lab Report',
        mimeType: 'image/jpeg',
        docType: DocType.labReport,
        encryptedFilePath: 'doc_test_1.enc',
        pageCount: 1,
        importedAt: DateTime.now().millisecondsSinceEpoch,
        processingStatus: ProcessingStatus.queued,
      );
      db.insertDocument(doc, profileId: 1);

      const rawText = '''
Apollo Diagnostics
Patient: Ramesh Kumar
Date of Collection: 15/01/2026

INVESTIGATION RESULTS REF RANGE
GLYCOSYLATED HEMOGLOBIN (HbA1c) 6.8 % 4.0 - 5.6
FASTING BLOOD GLUCOSE 115.0 mg/dL 70.0 - 99.0
TOTAL CHOLESTEROL 210 mg/dL < 200
SERUM CREATININE 0.9 mg/dL 0.7 - 1.3
TSH 2.50 uIU/mL 0.35 - 4.94

Rx: Metformin 500mg once daily
''';

      final summary = await extractor.extractAndSaveFromText(
        docId: doc.id,
        rawText: rawText,
        db: db,
        profileId: 1,
      );

      expect(summary.detectedProvider, 'Apollo Diagnostics');
      expect(summary.detectedReportDate, isNotNull);

      // Verify observations inserted in DB
      final savedObs = db.getObservationsForDocument(doc.id, profileId: 1);
      expect(savedObs.length, greaterThanOrEqualTo(4));

      // 1. HbA1c
      final hba1c = savedObs.firstWhere((o) => o.canonicalCode == 'HBA1C');
      expect(hba1c.valueNumeric, 6.8);
      expect(hba1c.unit, '%');
      expect(hba1c.refRangeLow, 4.0);
      expect(hba1c.refRangeHigh, 5.6);
      expect(hba1c.abnormalFlag, AbnormalFlag.high);

      // 2. Fasting Glucose
      final glucose = savedObs.firstWhere(
        (o) => o.canonicalCode == 'GLU_FASTING',
      );
      expect(glucose.valueNumeric, 115.0);
      expect(glucose.unit, 'mg/dL');
      expect(glucose.abnormalFlag, AbnormalFlag.high);

      // 3. Total Cholesterol
      final chol = savedObs.firstWhere((o) => o.canonicalCode == 'CHOL_TOTAL');
      expect(chol.valueNumeric, 210.0);
      expect(chol.abnormalFlag, AbnormalFlag.high);

      // 4. Creatinine
      final creat = savedObs.firstWhere((o) => o.canonicalCode == 'CREATININE');
      expect(creat.valueNumeric, 0.9);
      expect(creat.abnormalFlag, AbnormalFlag.normal);

      // 5. Medication
      final meds = db.getMedicationsForDocument(doc.id, profileId: 1);
      expect(meds.isNotEmpty, isTrue);
      expect(meds.first.drugNameRaw, 'Metformin');
    });

    test(
      'Extracts Dr Lal PathLabs and computes normal/low flags correctly',
      () async {
        final doc = DocumentEntry(
          id: 'doc_test_2',
          title: 'Dr Lal PathLabs',
          mimeType: 'image/jpeg',
          docType: DocType.labReport,
          encryptedFilePath: 'doc_test_2.enc',
          pageCount: 1,
          importedAt: DateTime.now().millisecondsSinceEpoch,
          processingStatus: ProcessingStatus.queued,
        );
        db.insertDocument(doc, profileId: 1);

        const rawText = '''
Dr. Lal PathLabs
Report Date: 20 Aug 2025

Hemoglobin 11.2 g/dL 12.0 - 15.0
Platelet Count 240000 /cumm 150000 - 450000
Vitamin D (25-OH) 18.0 ng/mL 30.0 - 100.0
''';

        final summary = await extractor.extractAndSaveFromText(
          docId: doc.id,
          rawText: rawText,
          db: db,
          profileId: 1,
        );

        expect(summary.detectedProvider, 'Dr. Lal PathLabs');
        final savedObs = db.getObservationsForDocument(doc.id, profileId: 1);

        // Hemoglobin low (11.2 < 12.0)
        final hb = savedObs.firstWhere((o) => o.canonicalCode == 'HEMOGLOBIN');
        expect(hb.valueNumeric, 11.2);
        expect(hb.abnormalFlag, AbnormalFlag.low);

        // Platelets normal (240000 in 150000 - 450000)
        final plt = savedObs.firstWhere(
          (o) => o.canonicalCode == 'PLATELET_COUNT',
        );
        expect(plt.valueNumeric, 240000.0);
        expect(plt.abnormalFlag, AbnormalFlag.normal);

        // Vitamin D low (18.0 < 30.0)
        final vitD = savedObs.firstWhere(
          (o) => o.canonicalCode == 'VIT_D_25OH',
        );
        expect(vitD.valueNumeric, 18.0);
        expect(vitD.abnormalFlag, AbnormalFlag.low);
      },
    );

    test('Reconstructs spatial rows from multi-column OCR blocks (columnar lab report)', () {
      // Simulates ML Kit reading columns vertically as separate blocks
      final col1Block = TextBlock(
        text: 'TOTAL CHOLESTEROL\nTRIGLYCERIDES',
        lines: [
          TextLine(
            text: 'TOTAL CHOLESTEROL',
            elements: [],
            boundingBox: const Rect.fromLTWH(50, 100, 200, 20),
            recognizedLanguages: ['en'],
            cornerPoints: [],
            confidence: 0.95,
            angle: 0.0,
          ),
          TextLine(
            text: 'TRIGLYCERIDES',
            elements: [],
            boundingBox: const Rect.fromLTWH(50, 130, 180, 20),
            recognizedLanguages: ['en'],
            cornerPoints: [],
            confidence: 0.95,
            angle: 0.0,
          ),
        ],
        boundingBox: const Rect.fromLTWH(50, 100, 200, 50),
        recognizedLanguages: ['en'],
        cornerPoints: [],
      );

      final col2Block = TextBlock(
        text: '210.0\n165.0',
        lines: [
          TextLine(
            text: '210.0',
            elements: [],
            boundingBox: const Rect.fromLTWH(300, 100, 60, 20),
            recognizedLanguages: ['en'],
            cornerPoints: [],
            confidence: 0.95,
            angle: 0.0,
          ),
          TextLine(
            text: '165.0',
            elements: [],
            boundingBox: const Rect.fromLTWH(300, 130, 60, 20),
            recognizedLanguages: ['en'],
            cornerPoints: [],
            confidence: 0.95,
            angle: 0.0,
          ),
        ],
        boundingBox: const Rect.fromLTWH(300, 100, 60, 50),
        recognizedLanguages: ['en'],
        cornerPoints: [],
      );

      final col3Block = TextBlock(
        text: 'mg/dL\nmg/dL',
        lines: [
          TextLine(
            text: 'mg/dL',
            elements: [],
            boundingBox: const Rect.fromLTWH(400, 100, 50, 20),
            recognizedLanguages: ['en'],
            cornerPoints: [],
            confidence: 0.95,
            angle: 0.0,
          ),
          TextLine(
            text: 'mg/dL',
            elements: [],
            boundingBox: const Rect.fromLTWH(400, 130, 50, 20),
            recognizedLanguages: ['en'],
            cornerPoints: [],
            confidence: 0.95,
            angle: 0.0,
          ),
        ],
        boundingBox: const Rect.fromLTWH(400, 100, 50, 50),
        recognizedLanguages: ['en'],
        cornerPoints: [],
      );

      final col4Block = TextBlock(
        text: '< 200\n< 150',
        lines: [
          TextLine(
            text: '< 200',
            elements: [],
            boundingBox: const Rect.fromLTWH(500, 100, 60, 20),
            recognizedLanguages: ['en'],
            cornerPoints: [],
            confidence: 0.95,
            angle: 0.0,
          ),
          TextLine(
            text: '< 150',
            elements: [],
            boundingBox: const Rect.fromLTWH(500, 130, 60, 20),
            recognizedLanguages: ['en'],
            cornerPoints: [],
            confidence: 0.95,
            angle: 0.0,
          ),
        ],
        boundingBox: const Rect.fromLTWH(500, 100, 60, 50),
        recognizedLanguages: ['en'],
        cornerPoints: [],
      );

      final recognizedText = RecognizedText(
        text: 'TOTAL CHOLESTEROL\nTRIGLYCERIDES\n210.0\n165.0\nmg/dL\nmg/dL\n< 200\n< 150',
        blocks: [col1Block, col2Block, col3Block, col4Block],
      );

      final summary = extractor.extractFromRecognizedText(
        docId: 'doc_col_test',
        recognizedText: recognizedText,
        imageWidth: 1000.0,
        imageHeight: 1400.0,
      );

      expect(summary.observations.length, 2);

      // Verify Total Cholesterol extracted from multi-block row
      final chol = summary.observations.firstWhere((o) => o.canonicalCode == 'CHOL_TOTAL');
      expect(chol.valueNumeric, 210.0);
      expect(chol.unit, 'mg/dL');
      expect(chol.refRangeHigh, 200.0);
      expect(chol.abnormalFlag, AbnormalFlag.high);

      // Verify Triglycerides extracted from multi-block row
      final tg = summary.observations.firstWhere((o) => o.canonicalCode == 'TRIGLYCERIDES');
      expect(tg.valueNumeric, 165.0);
      expect(tg.unit, 'mg/dL');
      expect(tg.refRangeHigh, 150.0);
      expect(tg.abnormalFlag, AbnormalFlag.high);
    });
  });
}
