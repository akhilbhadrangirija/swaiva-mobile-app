import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:swaiva_app/core/database/app_database.dart';
import 'package:swaiva_app/core/database/models/document_entry.dart';
import 'package:swaiva_app/core/database/models/observation_entry.dart';
import 'package:swaiva_app/core/normalizer/biomarker_dictionary.dart';
import 'package:swaiva_app/features/qa/domain/grounded_qa_service.dart';
import 'package:swaiva_app/features/qa/domain/qa_tool_dispatcher.dart';

void main() {
  late AppDatabase db;
  late BiomarkerDictionary dictionary;
  late QaToolDispatcher dispatcher;
  late GroundedQaService qaService;

  setUp(() {
    db = AppDatabase.openInMemory();
    final jsonFile = File('assets/data/biomarker_dictionary.json');
    dictionary = BiomarkerDictionary.fromJsonString(jsonFile.readAsStringSync());
    dispatcher = QaToolDispatcher(db: db, dictionary: dictionary, profileId: 1);
    qaService = GroundedQaService(db: db, dictionary: dictionary, profileId: 1);

    // Seed 4 sequential lab reports with Fasting Blood Sugar
    final dates = [
      DateTime(2025, 1, 10).millisecondsSinceEpoch,
      DateTime(2025, 6, 15).millisecondsSinceEpoch,
      DateTime(2026, 1, 5).millisecondsSinceEpoch,
      DateTime(2026, 7, 20).millisecondsSinceEpoch,
    ];

    final values = [120.0, 110.0, 105.0, 95.0];

    for (int i = 0; i < 4; i++) {
      final docId = 'doc-sugar-$i';
      db.insertDocument(
        DocumentEntry(
          id: docId,
          title: 'Lab Report #${i + 1}',
          docType: DocType.labReport,
          encryptedFilePath: 'vault/$docId.enc',
          mimeType: 'application/pdf',
          pageCount: 1,
          providerName: i % 2 == 0 ? 'Apollo Diagnostics' : 'Dr. Lal PathLabs',
          reportDate: dates[i],
          importedAt: dates[i],
          processingStatus: ProcessingStatus.verified,
        ),
        profileId: 1,
      );

      db.insertObservations([
        ObservationEntry(
          id: 'obs-sugar-$i',
          docId: docId,
          canonicalCode: 'GLUCOSE_FASTING',
          rawTestName: 'Fasting Blood Sugar',
          valueNumeric: values[i],
          valueText: values[i].toStringAsFixed(0),
          unit: 'mg/dL',
          refRangeLow: 70.0,
          refRangeHigh: 100.0,
          refRangeRaw: '70 - 100',
          abnormalFlag: values[i] > 100 ? AbnormalFlag.high : AbnormalFlag.normal,
          observedAt: dates[i],
          pageNum: 1,
          bboxJson: '[0.1, 0.2, 0.8, 0.25]',
          confidence: 0.98,
          isUserVerified: true,
        ),
      ], profileId: 1);
    }

    // Add an unrelated abnormal test: TSH in report 4
    db.insertObservations([
      ObservationEntry(
        id: 'obs-tsh-4',
        docId: 'doc-sugar-3',
        canonicalCode: 'TSH',
        rawTestName: 'Thyroid Stimulating Hormone',
        valueNumeric: 6.8,
        valueText: '6.8',
        unit: 'mIU/L',
        refRangeLow: 0.4,
        refRangeHigh: 4.5,
        refRangeRaw: '0.4 - 4.5',
        abnormalFlag: AbnormalFlag.high,
        observedAt: dates[3],
        pageNum: 1,
        bboxJson: '[0.1, 0.4, 0.8, 0.45]',
        confidence: 0.96,
        isUserVerified: true,
      ),
    ], profileId: 1);
  });

  tearDown(() {
    db.dispose();
  });

  group('QaToolDispatcher Tests', () {
    test('get_test_history: "How has my sugar changed across my last 3 reports?" slices exactly 3', () {
      final result = dispatcher.tryDispatch('How has my sugar changed across my last 3 reports?');
      expect(result, isNotNull);
      expect(result!.toolName, 'get_test_history');
      expect(result.arguments['test'], 'GLUCOSE_FASTING');
      expect(result.arguments['last_n'], 3);

      // Verify exact 3 observations were targeted (ignoring the oldest report #1)
      expect(result.observations.length, 3);
      expect(result.observations[0].valueNumeric, 110.0);
      expect(result.observations[1].valueNumeric, 105.0);
      expect(result.observations[2].valueNumeric, 95.0);

      // Verify Trend calculation
      expect(result.trend, isNotNull);
      expect(result.trend!.deltaFromPrevious, -10.0); // 95 - 105 = -10
      expect(result.trend!.percentChangeFromPrevious, closeTo(-9.52, 0.1));

      // Verify citations match the 3 documents
      expect(result.citations.length, 3);
      expect(result.citations.map((c) => c.documentId).toList(), [
        'doc-sugar-1',
        'doc-sugar-2',
        'doc-sugar-3',
      ]);
    });

    test('get_out_of_range_tests: "Which results were outside the range?" retrieves abnormal rows', () {
      final result = dispatcher.tryDispatch('Which results were outside the range?');
      expect(result, isNotNull);
      expect(result!.toolName, 'get_out_of_range_tests');

      // Reports 0, 1, 2 had glucose > 100, and report 3 had TSH > 4.5
      expect(result.observations.length, 4);
      expect(result.factualSummary, contains('outside printed reference ranges'));
      expect(result.factualSummary, contains('Thyroid Stimulating Hormone'));
      expect(result.citations.length, 4);
    });

    test('get_recent_report_summary: "What were the results of my last report?"', () {
      final result = dispatcher.tryDispatch('What were the results of my last report?');
      expect(result, isNotNull);
      expect(result!.toolName, 'get_recent_report_summary');
      expect(result.observations.length, 2); // glucose + TSH
      expect(result.factualSummary, contains('Lab Report #4'));
    });

    test('get_test_history for absent test returns clean not-found without guessing', () {
      final result = dispatcher.tryDispatch('What is my vitamin d level?');
      expect(result, isNotNull);
      expect(result!.toolName, 'get_test_history');
      expect(result.observations, isEmpty);
      expect(result.factualSummary, contains('No records for "25-Hydroxy Vitamin D" were found'));
    });
  });

  group('QaToolDispatcher whole-word matching', () {
    test('"range" alone does not mean out of range', () {
      final result = dispatcher.tryDispatch('What is the normal range for TSH?');
      expect(result?.toolName, isNot('get_out_of_range_tests'));
    });

    test('"follow" and "below" do not count as "low"', () {
      final result =
          dispatcher.tryDispatch('Should I follow up on these test results?');
      expect(result?.toolName, isNot('get_out_of_range_tests'));
    });

    test('"low" as a word still finds out-of-range results', () {
      final result = dispatcher.tryDispatch('Which results were low?');
      expect(result?.toolName, 'get_out_of_range_tests');
    });

    test('"supplement" does not pick post-meal sugar', () {
      final result =
          dispatcher.tryDispatch('Does a supplement change my sugar?');
      expect(result?.arguments['test'], 'GLUCOSE_FASTING');
    });

    test('a named test with "high" gets that test, not every flagged result',
        () {
      final result = dispatcher.tryDispatch('Is my glucose test high?');
      expect(result?.toolName, 'get_test_history');
      expect(result?.arguments['test'], 'GLUCOSE_FASTING');
    });

    test('"Is my TSH abnormal?" gets the TSH history', () {
      final result = dispatcher.tryDispatch('Is my TSH abnormal?');
      expect(result?.toolName, 'get_test_history');
      expect(result?.arguments['test'], 'TSH');
    });

    test('"pp sugar" picks post-meal sugar', () {
      final result = dispatcher.tryDispatch('What is my pp sugar?');
      expect(result?.arguments['test'], 'GLUCOSE_PP');
    });
  });

  group('GroundedQaService Integration with QaToolDispatcher', () {
    test('Answers "How has my sugar changed across my last 3 reports?" via tool dispatch', () async {
      final response = await qaService.answerQuestion('How has my sugar changed across my last 3 reports?');
      expect(response.isDeflected, isFalse);
      expect(response.sourceFacts.length, 3);
      expect(response.calculatedTrend, isNotNull);
      expect(response.educationalExplanation, contains('Observational records in vault:'));
      expect(response.educationalExplanation, contains('95 mg/dL'));
      expect(response.educationalExplanation, contains('105 mg/dL'));
      expect(response.educationalExplanation, contains('110 mg/dL'));
      expect(response.educationalExplanation, isNot(contains('120 mg/dL'))); // Oldest reading excluded!
    });
  });
}
