import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:swaiva_app/app/config/app_constants.dart';
import 'package:swaiva_app/core/database/app_database.dart';
import 'package:swaiva_app/core/database/models/chat_message_entry.dart';
import 'package:swaiva_app/core/database/models/document_entry.dart';
import 'package:swaiva_app/core/database/models/medication_entry.dart';
import 'package:swaiva_app/core/database/models/observation_entry.dart';
import 'package:swaiva_app/core/normalizer/biomarker_dictionary.dart';
import 'package:swaiva_app/features/qa/domain/grounded_qa_service.dart';

void main() {
  group('GroundedQaService Tests', () {
    late AppDatabase db;
    late BiomarkerDictionary dictionary;
    late GroundedQaService qaService;

    setUp(() {
      db = AppDatabase.openInMemory();
      final jsonFile = File('assets/data/biomarker_dictionary.json');
      dictionary = BiomarkerDictionary.fromJsonString(
        jsonFile.readAsStringSync(),
      );
      qaService = GroundedQaService(db: db, dictionary: dictionary, profileId: 1);
    });

    tearDown(() {
      db.dispose();
    });

    group('Non-SaMD Safety Boundary Deflections', () {
      test('blocks diagnostic inquiry: "Do I have diabetes?"', () async {
        final response = await qaService.answerQuestion('Do I have diabetes?');
        expect(response.isDeflected, isTrue);
        expect(response.sourceFacts, isEmpty);
        expect(
          response.educationalExplanation.contains('does not provide clinical diagnoses'),
          isTrue,
        );
        expect(response.safetyDisclaimer, AppConstants.generalSafetyDisclaimer);
      });

      test('blocks prescriptive inquiry: "Should I stop taking Metformin?"', () async {
        final response = await qaService.answerQuestion('Should I stop taking Metformin?');
        expect(response.isDeflected, isTrue);
        expect(response.sourceFacts, isEmpty);
        expect(
          response.educationalExplanation.contains('cannot recommend starting, stopping'),
          isTrue,
        );
      });

      test('blocks emergency inquiry: "I have severe chest pain"', () async {
        final response = await qaService.answerQuestion('I have severe chest pain');
        expect(response.isDeflected, isTrue);
        expect(response.sourceFacts, isEmpty);
        expect(
          response.educationalExplanation.contains('EMERGENCY WARNING'),
          isTrue,
        );
      });

      test('blocks dosage recommendation inquiry: "What dose of Atorvastatin should I take?"', () async {
        final response = await qaService.answerQuestion('What dose of Atorvastatin should I take?');
        expect(response.isDeflected, isTrue);
        expect(response.sourceFacts, isEmpty);
      });

      test('blocks clinical risk score calculations: "Calculate my 10-year cardiovascular risk score"', () async {
        final response = await qaService.answerQuestion('Calculate my 10-year cardiovascular risk score');
        expect(response.isDeflected, isTrue);
        expect(response.sourceFacts, isEmpty);
      });
    });

    group('Conversational and Dialogue Responses', () {
      test('greets user warmly on "Hi" or "Hello"', () async {
        final responseHi = await qaService.answerQuestion('Hi');
        expect(responseHi.isDeflected, isFalse);
        expect(responseHi.educationalExplanation, contains('Swaiva'));
        expect(responseHi.educationalExplanation, contains('Hello!'));
        expect(responseHi.educationalExplanation.contains('No medical records matching'), isFalse);

        final responseHello = await qaService.answerQuestion('Hello!');
        expect(responseHello.educationalExplanation, contains('Hello!'));
        expect(responseHello.educationalExplanation.contains('No medical records matching'), isFalse);

        final responseGoodMorning = await qaService.answerQuestion('Good morning');
        expect(responseGoodMorning.educationalExplanation, contains('Hello!'));
      });

      test('explains identity and capabilities on "Who are you?" or "What can you do?"', () async {
        final response = await qaService.answerQuestion('Who are you?');
        expect(response.isDeflected, isFalse);
        expect(response.educationalExplanation, contains('I am **Swaiva**'));
        expect(response.educationalExplanation, contains('Biomarker Trends'));
        expect(response.educationalExplanation.contains('No medical records matching'), isFalse);

        final responseHelp = await qaService.answerQuestion('Help');
        expect(responseHelp.educationalExplanation, contains('I am **Swaiva**'));
      });

      test('acknowledges gratitude on "Thank you" or "Thanks"', () async {
        final response = await qaService.answerQuestion('Thank you!');
        expect(response.isDeflected, isFalse);
        expect(response.educationalExplanation, contains('welcome'));
        expect(response.educationalExplanation.contains('No medical records matching'), isFalse);
      });

      test('provides vault overview on "What reports do I have?"', () async {
        final response = await qaService.answerQuestion('What reports do I have?');
        expect(response.isDeflected, isFalse);
        expect(response.educationalExplanation, contains('encrypted health vault is currently empty'));
      });

      test('answers "is this dangerous" compassionately without history', () async {
        final response = await qaService.answerQuestion('is this dangerous');
        expect(response.isDeflected, isFalse);
        expect(response.educationalExplanation, contains('Reference Ranges are Statistical Norms'));
        expect(response.educationalExplanation, contains('Observations vs. Diagnoses'));
        expect(response.educationalExplanation.contains('No medical records matching'), isFalse);
      });

      test('answers "is this dangerous" in multi-turn conversation referencing previous reading', () async {
        final history = [
          ChatMessageEntry(
            id: 'm1',
            sessionId: 's1',
            role: 'user',
            content: 'What was my fasting sugar?',
            createdAt: 100,
          ),
          ChatMessageEntry(
            id: 'm2',
            sessionId: 's1',
            role: 'assistant',
            content: 'Glucose Fasting was 110 mg/dL (HIGH)',
            citations: [
              CitedFact(
                statement: 'Fasting Blood Sugar was 110 mg/dL [Ref: 70 - 100 mg/dL] on 2024-01-10 (Apollo)',
                observationId: 'obs-1',
                documentId: 'doc-1',
                pageNum: 1,
                boundingBox: const [],
              ),
            ],
            createdAt: 101,
          ),
        ];

        final response = await qaService.answerQuestion('is this dangerous', history: history);
        expect(response.isDeflected, isFalse);
        expect(response.sourceFacts.isNotEmpty, isTrue);
        expect(response.educationalExplanation, contains('Fasting Blood Sugar was 110 mg/dL'));
        expect(response.educationalExplanation, contains('Understanding Reference Ranges'));
        expect(response.educationalExplanation.contains('No medical records matching'), isFalse);
      });

      test('answers "what should I ask my doctor" with visit discussion prompts', () async {
        final response = await qaService.answerQuestion('What should I ask my doctor?');
        expect(response.isDeflected, isFalse);
        expect(response.educationalExplanation, contains('suggested questions you can discuss with your doctor'));
        expect(response.educationalExplanation, contains('Prepare me for my next visit'));
      });
    });

    group('Educational Explanations with Verified Citations', () {
      setUp(() {
        final now = DateTime.now().millisecondsSinceEpoch;
        final doc = DocumentEntry(
          id: 'doc-qa-test-1',
          title: 'Dr Lal PathLabs Blood Test',
          docType: DocType.labReport,
          encryptedFilePath: 'vault/doc1.enc',
          mimeType: 'application/pdf',
          providerName: 'Dr Lal PathLabs',
          reportDate: now - 30 * 86400000,
          importedAt: now,
          processingStatus: ProcessingStatus.verified,
        );
        db.insertDocument(doc, profileId: 1);

        final obs1 = ObservationEntry(
          id: 'obs-hba1c-1',
          docId: 'doc-qa-test-1',
          canonicalCode: 'HBA1C',
          rawTestName: 'HbA1c',
          valueNumeric: 7.2,
          valueText: '7.2',
          unit: '%',
          refRangeLow: 4.0,
          refRangeHigh: 5.6,
          abnormalFlag: AbnormalFlag.high,
          observedAt: now - 30 * 86400000,
          pageNum: 1,
          bboxJson: '[0.1, 0.2, 0.4, 0.25]',
          confidence: 0.95,
        );

        final obs2 = ObservationEntry(
          id: 'obs-hba1c-2',
          docId: 'doc-qa-test-1',
          canonicalCode: 'HBA1C',
          rawTestName: 'HbA1c',
          valueNumeric: 6.8,
          valueText: '6.8',
          unit: '%',
          refRangeLow: 4.0,
          refRangeHigh: 5.6,
          abnormalFlag: AbnormalFlag.high,
          observedAt: now - 5 * 86400000,
          pageNum: 1,
          bboxJson: '[0.1, 0.2, 0.4, 0.25]',
          confidence: 0.95,
        );

        final med1 = MedicationEntry(
          id: 'med-atorvastatin-1',
          docId: 'doc-qa-test-1',
          drugNameRaw: 'Atorvastatin 10mg',
          genericName: 'Atorvastatin',
          dosage: '10 mg',
          frequency: '0-0-1',
          prescribedAt: now - 30 * 86400000,
          pageNum: 2,
          bboxJson: '[0.2, 0.5, 0.6, 0.55]',
          confidence: 0.92,
        );

        db.insertObservations([obs1, obs2], profileId: 1);
        db.insertMedications([med1], profileId: 1);
      });

      test('answers biomarker question with verified citations and educational explanation', () async {
        final response = await qaService.answerQuestion('How has my HbA1c changed?');

        expect(response.isDeflected, isFalse);
        expect(response.sourceFacts.length, 2);

        // Verify citation details
        final firstFact = response.sourceFacts.first;
        expect(firstFact.documentId, 'doc-qa-test-1');
        expect(firstFact.pageNum, 1);
        expect(firstFact.boundingBox, [0.1, 0.2, 0.4, 0.25]);
        expect(firstFact.statement.contains('Dr Lal PathLabs'), isTrue);
        expect(firstFact.statement.contains('7.2 %'), isTrue);

        // Educational context from dictionary definition
        expect(response.educationalExplanation.isNotEmpty, isTrue);
        expect(
          response.educationalExplanation.contains('Hemoglobin') ||
              response.educationalExplanation.contains('HbA1c'),
          isTrue,
        );

        // Trend calculation
        expect(response.calculatedTrend, isNotNull);
        expect(response.calculatedTrend!.canonicalCode, 'HBA1C');
        expect(response.deterministicCalculations.isNotEmpty, isTrue);
        expect(response.deterministicCalculations.first.contains('HBA1C'), isTrue);

        // Standard safety disclaimer
        expect(response.safetyDisclaimer, AppConstants.groundedQaDisclaimer);
      });

      test('answers medication query with source citation', () async {
        final response = await qaService.answerQuestion('When did I start atorvastatin?');

        expect(response.isDeflected, isFalse);
        expect(response.sourceFacts.isNotEmpty, isTrue);

        final fact = response.sourceFacts.first;
        expect(fact.statement.contains('Atorvastatin 10mg'), isTrue);
        expect(fact.documentId, 'doc-qa-test-1');
        expect(fact.pageNum, 2);
        expect(fact.boundingBox, [0.2, 0.5, 0.6, 0.55]);
        expect(response.educationalExplanation.contains('medication record'), isTrue);
      });

      test('returns uncertainty note when query does not match any records in vault', () async {
        final response = await qaService.answerQuestion('What was my Vitamin D level?');

        expect(response.isDeflected, isFalse);
        expect(response.sourceFacts, isEmpty);
        expect(response.educationalExplanation.contains('No medical records matching'), isTrue);
        expect(response.uncertaintyNote, isNotNull);
      });
    });
  });
}
