import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:swaiva_app/core/database/app_database.dart';
import 'package:swaiva_app/core/database/models/clinical_event_entry.dart';
import 'package:swaiva_app/core/database/models/document_entry.dart';
import 'package:swaiva_app/core/database/models/medication_entry.dart';
import 'package:swaiva_app/core/database/models/observation_entry.dart';
import 'package:swaiva_app/features/appointment_prep/domain/visit_brief_service.dart';

void main() {
  late AppDatabase db;
  late VisitBriefService briefService;

  setUp(() {
    db = AppDatabase.openInMemory();
    briefService = VisitBriefService(db: db, profileId: 1);
  });

  tearDown(() {
    db.dispose();
  });

  test('VisitBriefService aggregates abnormal trends and generates clarifying questions', () {
    final now = DateTime.now().millisecondsSinceEpoch;

    final doc = DocumentEntry(
      id: 'doc-brief-test',
      title: 'Dr Lal PathLabs Annual Health Check',
      docType: DocType.labReport,
      encryptedFilePath: 'vault/brief.enc',
      mimeType: 'application/pdf',
      reportDate: now,
      importedAt: now,
      processingStatus: ProcessingStatus.verified,
    );
    db.insertDocument(doc, profileId: 1);

    // Two HbA1c observations showing a delta
    final obs1 = ObservationEntry(
      id: 'obs-1',
      docId: 'doc-brief-test',
      canonicalCode: 'HBA1C',
      rawTestName: 'HbA1c',
      valueNumeric: 7.2,
      valueText: '7.2',
      unit: '%',
      refRangeLow: 4.0,
      refRangeHigh: 5.6,
      abnormalFlag: AbnormalFlag.high,
      observedAt: now - 90 * 86400000, // 90 days ago
      pageNum: 1,
      bboxJson: '[0.1, 0.2, 0.4, 0.25]',
      confidence: 0.95,
    );

    final obs2 = ObservationEntry(
      id: 'obs-2',
      docId: 'doc-brief-test',
      canonicalCode: 'HBA1C',
      rawTestName: 'HbA1c',
      valueNumeric: 6.8,
      valueText: '6.8',
      unit: '%',
      refRangeLow: 4.0,
      refRangeHigh: 5.6,
      abnormalFlag: AbnormalFlag.high,
      observedAt: now - 10 * 86400000, // 10 days ago
      pageNum: 1,
      bboxJson: '[0.1, 0.2, 0.4, 0.25]',
      confidence: 0.95,
    );

    final med = MedicationEntry(
      id: 'med-1',
      docId: 'doc-brief-test',
      drugNameRaw: 'Metformin 500mg',
      dosage: '500 mg',
      frequency: '1-0-1',
      prescribedAt: now,
      pageNum: 1,
      bboxJson: '[0.1, 0.5, 0.5, 0.55]',
      confidence: 0.90,
    );

    db.insertObservations([obs1, obs2], profileId: 1);
    db.insertMedications([med], profileId: 1);

    final brief = briefService.buildBrief(
      timeframe: BriefTimeframe.last6Months,
    );

    expect(brief.abnormalTrends.length, 1);
    expect(brief.abnormalTrends.first.canonicalCode, 'HBA1C');
    expect(brief.medications.length, 1);
    expect(brief.clarifyingQuestions.isNotEmpty, isTrue);

    // Question must reference delta or target range without prescribing
    final question = brief.clarifyingQuestions.first;
    expect(
      question.contains('HbA1c') || question.contains('target range'),
      isTrue,
    );
  });

  test('VisitBriefService compiles single out-of-range observations, clinical events, and respects timeframe', () {
    final now = DateTime.now().millisecondsSinceEpoch;

    final doc = DocumentEntry(
      id: 'doc-brief-test-2',
      title: 'Apollo Clinic Report',
      docType: DocType.dischargeSummary,
      encryptedFilePath: 'vault/apollo.enc',
      mimeType: 'application/pdf',
      reportDate: now,
      importedAt: now,
      processingStatus: ProcessingStatus.verified,
    );
    db.insertDocument(doc, profileId: 1);

    // Single abnormal observation (e.g. TSH high)
    final singleAbnormalObs = ObservationEntry(
      id: 'obs-tsh-1',
      docId: 'doc-brief-test-2',
      canonicalCode: 'TSH',
      rawTestName: 'Thyroid Stimulating Hormone',
      valueNumeric: 6.5,
      valueText: '6.5',
      unit: 'uIU/mL',
      refRangeLow: 0.35,
      refRangeHigh: 4.94,
      abnormalFlag: AbnormalFlag.high,
      observedAt: now - 20 * 86400000, // 20 days ago
      pageNum: 1,
      bboxJson: '[0.1, 0.3, 0.4, 0.35]',
      confidence: 0.94,
    );

    // Older observation outside 30 days
    final oldObs = ObservationEntry(
      id: 'obs-old-1',
      docId: 'doc-brief-test-2',
      canonicalCode: 'VIT_D',
      rawTestName: 'Vitamin D 25-OH',
      valueNumeric: 14.0,
      valueText: '14.0',
      unit: 'ng/mL',
      refRangeLow: 30.0,
      refRangeHigh: 100.0,
      abnormalFlag: AbnormalFlag.low,
      observedAt: now - 120 * 86400000, // 120 days ago
      pageNum: 1,
      bboxJson: '[0.1, 0.4, 0.4, 0.45]',
      confidence: 0.90,
    );

    // Clinical Event
    final event = ClinicalEventEntry(
      id: 'evt-1',
      docId: 'doc-brief-test-2',
      eventType: ClinicalEventType.impression,
      summaryText: 'Mild subclinical hypothyroidism, re-test in 3 months',
      eventDate: now - 20 * 86400000,
      pageNum: 1,
      bboxJson: '[0.1, 0.7, 0.8, 0.75]',
      confidence: 0.91,
    );

    db.insertObservations([singleAbnormalObs, oldObs], profileId: 1);
    db.insertClinicalEvents([event], profileId: 1);

    // Query with 3-month timeframe (90 days): oldObs (120 days ago) should be excluded
    final brief3M = briefService.buildBrief(timeframe: BriefTimeframe.last3Months);
    expect(brief3M.abnormalObservations.any((o) => o.canonicalCode == 'TSH'), isTrue);
    expect(brief3M.abnormalObservations.any((o) => o.canonicalCode == 'VIT_D'), isFalse);
    expect(brief3M.clinicalEvents.length, 1);
    expect(brief3M.clinicalEvents.first.summaryText.contains('hypothyroidism'), isTrue);

    // Query with 6-month timeframe (180 days): both should be included
    final brief6M = briefService.buildBrief(timeframe: BriefTimeframe.last6Months);
    expect(brief6M.abnormalObservations.any((o) => o.canonicalCode == 'TSH'), isTrue);
    expect(brief6M.abnormalObservations.any((o) => o.canonicalCode == 'VIT_D'), isTrue);
  });

  test('generatePdfBytes produces valid A4 vector PDF bytes starting with %PDF header', () async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final brief = VisitBriefData(
      timeframe: BriefTimeframe.last6Months,
      abnormalTrends: [],
      abnormalObservations: [
        ObservationEntry(
          id: 'obs-single',
          docId: 'doc-1',
          canonicalCode: 'TSH',
          rawTestName: 'TSH',
          valueNumeric: 6.2,
          valueText: '6.2',
          unit: 'uIU/mL',
          refRangeLow: 0.4,
          refRangeHigh: 4.5,
          refRangeRaw: '0.4 - 4.5',
          abnormalFlag: AbnormalFlag.high,
          observedAt: now,
          pageNum: 1,
          bboxJson: '[]',
          confidence: 0.9,
        ),
      ],
      medications: [
        MedicationEntry(
          id: 'med-1',
          docId: 'doc-1',
          drugNameRaw: 'Thyronorm 25mcg',
          dosage: '25 mcg',
          frequency: '1-0-0',
          prescribedAt: now,
          pageNum: 1,
          bboxJson: '[]',
          confidence: 0.9,
        ),
      ],
      clinicalEvents: [
        ClinicalEventEntry(
          id: 'evt-1',
          docId: 'doc-1',
          eventType: ClinicalEventType.impression,
          summaryText: 'Thyroid evaluation indicated',
          eventDate: now,
          pageNum: 1,
          bboxJson: '[]',
          confidence: 0.9,
        ),
      ],
      clarifyingQuestions: ['What target range should I aim for next year?'],
      generatedAt: now,
    );

    final pdfBytes = await briefService.generatePdfBytes(brief);

    expect(pdfBytes.isNotEmpty, isTrue);
    // Standard PDF header signature check: '%PDF'
    final header = utf8.decode(pdfBytes.sublist(0, 4));
    expect(header, '%PDF');
    expect(pdfBytes.length, greaterThan(1000));
  });
}

