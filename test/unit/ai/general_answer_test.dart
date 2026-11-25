import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:swaiva_app/core/ai/ai_engine_types.dart';
import 'package:swaiva_app/core/ai/grounding/fact_prompt_builder.dart';
import 'package:swaiva_app/core/ai/grounding/general_answerer.dart';
import 'package:swaiva_app/core/ai/grounding/grounded_answerer.dart';
import 'package:swaiva_app/core/ai/writer/cloud_writer.dart';
import 'package:swaiva_app/core/ai/writer/gemma_model_file.dart';
import 'package:swaiva_app/core/ai/writer/on_device_writer.dart';
import 'package:swaiva_app/core/ai/writer/writer_selector.dart';
import 'package:swaiva_app/core/cloud/payload_guard.dart';
import 'package:swaiva_app/core/database/app_database.dart';
import 'package:swaiva_app/core/database/models/consent_record.dart';
import 'package:swaiva_app/core/database/models/document_entry.dart';
import 'package:swaiva_app/core/database/models/observation_entry.dart';
import 'package:swaiva_app/core/normalizer/biomarker_dictionary.dart';
import 'package:swaiva_app/features/consent/data/consent_repository.dart';
import 'package:swaiva_app/features/qa/domain/grounded_qa_service.dart';

import '../../helpers/cloud_fakes.dart';

class _VerifiedModel extends GemmaModelFile {
  _VerifiedModel() : super(baseDir: () async => Directory.systemTemp);
  @override
  Future<bool> isVerified() async => true;
}

void main() {
  const label = '**${GeneralAnswerer.label}**';
  final now = DateTime(2026, 11, 23, 10);

  late AppDatabase db;
  late ConsentRepository consents;
  late FakeGeminiClient gemini;
  late FakeGemmaRuntime gemma;

  setUp(() {
    db = AppDatabase.openInMemory();
    consents = ConsentRepository(db)..grant(1, ConsentPurpose.explain);
    gemini = FakeGeminiClient();
    gemma = FakeGemmaRuntime(
      reply:
          'Fasting glucose is measured after 8 hours without food. '
          'Many labs print a range of about 70-100 mg/dL. '
          'Ask your doctor what your own numbers mean.',
    );
  });
  tearDown(() => db.dispose());

  GroundedQaService qa({
    bool flagship = true,
    BiomarkerDictionary? dictionary,
  }) {
    final selector = WriterSelector(
      device: FakeDeviceSpecSource(flagship ? flagshipSpec : everydaySpec),
      onDevice: OnDeviceWriter(runtime: gemma, modelFile: _VerifiedModel()),
      cloud: CloudWriter(makeGateway(db, consents, gemini, now: now)),
      override: 'auto',
    );
    return GroundedQaService(
      db: db,
      dictionary: dictionary ?? BiomarkerDictionary(const []),
      profileId: 1,
      answerer: GroundedAnswerer(selector, now: () => now),
      general: GeneralAnswerer(selector),
    );
  }

  test(
    'a question with no matching records gets a labelled AI answer',
    () async {
      final events = await qa()
          .streamQuestionResponse('Why do doctors ask for fasting?')
          .toList();
      final last = events.last;
      expect(last.isDone, isTrue);
      expect(last.accumulatedText, startsWith(label));
      expect(
        last.accumulatedText,
        contains('70-100 mg/dL'),
        reason: 'general numbers are allowed, under the label',
      );
      expect(last.engineUsed, AiInferenceEngine.gemma4LiteRt);
      expect(last.sourceFacts, isEmpty);
      expect(events.where((e) => !e.isDone), isNotEmpty, reason: 'streamed');
    },
  );

  test(
    'the general prompt has no facts section and forbids record claims',
    () async {
      await qa().answerQuestion('Why do doctors ask for fasting?');
      final prompt = gemma.prompts.single;
      expect(prompt, isNot(contains('Facts:')));
      expect(prompt, contains("You cannot see the person's records"));
      expect(prompt, contains('Question: Why do doctors ask for fasting?'));
    },
  );

  test(
    'Gemini general call: de-identified question only, counted in the log',
    () async {
      gemini.reply = (_) => 'Fasting means no food for about 8 hours.';
      final r = await qa(flagship: false).answerQuestion(
        "Why must Amma fast before her test on 12/08/2026? Call 9876543210",
      );
      expect(r.educationalExplanation, startsWith(label));
      expect(r.engineUsed, AiInferenceEngine.cloudRelayGeminiFlash);
      final payload = gemini.prompts.single;
      PayloadGuard.verify(payload);
      expect(payload, isNot(contains('12/08/2026')));
      expect(payload, isNot(contains('9876543210')));
      expect(payload, isNot(contains('Facts:')));
      final log = db.getSendLog(profileId: 1).single;
      expect(log.factCount, 0);
      expect(log.purpose, ConsentPurpose.explain);
    },
  );

  for (final bad in [
    'You should stop taking metformin before the test.',
    'Take 500 mg of vitamin C daily.',
    'You probably have diabetes.',
    'Your latest result was high.',
    'See the fact [f1] for details.',
  ]) {
    test('refused sentence -> fixed text, writer stopped: "$bad"', () async {
      gemma.reply =
          'Fasting glucose is a common test. $bad More text follows '
          'here so the stream would go on.';
      final total = splitIntoPieces(gemma.reply).length;
      final r = await qa().answerQuestion(
        'Tell me about fasting glucose tests',
      );
      expect(r.educationalExplanation, isNot(contains(GeneralAnswerer.label)));
      expect(
        r.educationalExplanation,
        startsWith("I couldn't write a general answer right now."),
      );
      expect(r.engineUsed, AiInferenceEngine.deterministicEngine);
      expect(gemma.piecesSent, lessThan(total));
    });
  }

  test('a general question is not answered from the records, even when '
      'it names a test the records have (D-033)', () async {
    db.insertDocument(
      DocumentEntry(
        id: 'g1',
        title: 'Northwind panel',
        docType: DocType.labReport,
        encryptedFilePath: 'vault/g1.enc',
        mimeType: 'application/pdf',
        reportDate: DateTime(2026, 9, 1).millisecondsSinceEpoch,
        importedAt: DateTime(2026, 9, 1).millisecondsSinceEpoch,
        processingStatus: ProcessingStatus.verified,
      ),
      profileId: 1,
    );
    db.insertReportText(
      reportId: 'g1',
      body: 'Fasting blood sugar 88 mg/dL',
      profileId: 1,
    );
    final events = await qa()
        .streamQuestionResponse(
          'Why do doctors ask for fasting before a sugar test?',
        )
        .toList();
    expect(events.last.accumulatedText, startsWith(label));
    expect(events.every((e) => e.sourceFacts.isEmpty), isTrue,
        reason: 'no report is attached to a general answer');
    expect(gemma.prompts.single, isNot(contains('Facts:')));
  });

  test('"How can I reduce my cholesterol level": latest value, then a '
      'general answer, not a list of readings', () async {
    db.insertDocument(
      DocumentEntry(
        id: 'c1',
        title: 'Northwind Diagnostics · Lipid and vitamin check',
        docType: DocType.labReport,
        encryptedFilePath: 'vault/c1.enc',
        mimeType: 'application/pdf',
        reportDate: DateTime(2026, 10, 25).millisecondsSinceEpoch,
        importedAt: DateTime(2026, 10, 25).millisecondsSinceEpoch,
        processingStatus: ProcessingStatus.verified,
      ),
      profileId: 1,
    );
    ObservationEntry chol(String id, double v, DateTime at) => ObservationEntry(
          id: id,
          docId: 'c1',
          canonicalCode: 'CHOL_TOTAL',
          rawTestName: 'Total Cholesterol',
          valueNumeric: v,
          valueText: v.toStringAsFixed(0),
          unit: 'mg/dL',
          refRangeHigh: 200,
          refRangeRaw: '< 200',
          abnormalFlag: AbnormalFlag.normal,
          observedAt: at.millisecondsSinceEpoch,
          pageNum: 1,
          bboxJson: '[0,0,1,1]',
          confidence: 0.9,
        );
    db.insertObservations([
      chol('old', 212, DateTime(2026, 2, 27)),
      chol('new', 189, DateTime(2026, 10, 25)),
    ], profileId: 1);
    final dict = BiomarkerDictionary([
      BiomarkerDefinition(
        code: 'CHOL_TOTAL',
        name: 'Total Cholesterol',
        category: 'Lipids',
        description: '',
        canonicalUnit: 'mg/dL',
        refHigh: 200,
        aliases: ['cholesterol', 'total cholesterol'],
      ),
    ]);
    gemma.reply = 'Eating more fibre and less saturated fat can help. '
        'Regular activity helps too. Your doctor can advise what suits you.';
    final r = await qa(dictionary: dict)
        .answerQuestion('How can I reduce my cholesterol level');
    expect(
      r.educationalExplanation,
      startsWith('Your latest Total Cholesterol was 189 mg/dL, printed range '
          '< 200 (Northwind Diagnostics · Lipid and vitamin check, 25 Oct 2026).'
          '\n\n$label'),
    );
    expect(r.educationalExplanation, contains('fibre'));
    expect(r.educationalExplanation, isNot(contains('212')));
    expect(r.sourceFacts.single.observationId, 'new');
    expect(gemma.prompts.single, isNot(contains('189')),
        reason: 'the value is written by code, never sent to the writer');
  });

  test('allowed wording passes the sentence check', () {
    for (final ok in [
      'Ask your doctor before you change any medicine.',
      'Your doctor may repeat the test.',
      'A typical range is 4.0-5.6 %.',
    ]) {
      expect(GeneralAnswerer.passes(ok), isTrue, reason: ok);
    }
  });

  test(
    'cloud consent off and no Gemma -> fixed text with how to allow it',
    () async {
      consents.revoke(1, ConsentPurpose.explain);
      final r = await qa(flagship: false)
          .answerQuestion('What is a lipid profile?');
      expect(r.engineUsed, AiInferenceEngine.deterministicEngine);
      expect(
        r.educationalExplanation,
        contains('Explain results with Google AI'),
      );
      expect(gemini.prompts, isEmpty);
    },
  );

  test(
    'a known test with no results: says so, then general information',
    () async {
      final dict = BiomarkerDictionary([
        BiomarkerDefinition(
          code: 'VIT_B12',
          name: 'Vitamin B12',
          category: 'Vitamins',
          description: 'Vitamin B12 helps make red blood cells.',
          canonicalUnit: 'pg/mL',
          refLow: 200,
          refHigh: 900,
          aliases: ['vitamin b12', 'b12'],
        ),
      ]);
      gemma.reply = 'Vitamin B12 is needed for nerves and blood cells.';
      final r = await qa(dictionary: dict)
          .answerQuestion('What was my last vitamin B12?');
      expect(
        r.educationalExplanation,
        startsWith('${GroundedQaService.noResultsForTest}\n\n$label'),
      );
      expect(r.engineUsed, AiInferenceEngine.gemma4LiteRt);
      expect(
        gemma.prompts.single,
        contains('Question: What is the Vitamin B12 test, and what does it show?'),
        reason: 'asks about the test, not "my last" value',
      );
    },
  );

  test(
    'a report that mentions it but has no results stays code-written',
    () async {
      db.insertDocument(
        DocumentEntry(
          id: 'us',
          title: 'Abdomen ultrasound',
          docType: DocType.labReport,
          encryptedFilePath: 'vault/us.enc',
          mimeType: 'application/pdf',
          reportDate: DateTime(2026, 9, 1).millisecondsSinceEpoch,
          importedAt: DateTime(2026, 9, 1).millisecondsSinceEpoch,
          processingStatus: ProcessingStatus.verified,
        ),
        profileId: 1,
      );
      db.insertReportText(
        reportId: 'us',
        body: 'Mild fatty liver.',
        profileId: 1,
      );
      final r = await qa().answerQuestion(
        'Did any report mention fatty liver?',
      );
      expect(r.educationalExplanation, contains('Abdomen ultrasound'));
      expect(r.educationalExplanation, isNot(contains(GeneralAnswerer.label)));
      expect(gemma.prompts, isEmpty);
    },
  );

  test('general prompt builder output is the whole payload', () {
    final p = FactPromptBuilder.build(
      const WriterRequest(
        purpose: ConsentPurpose.explain,
        profileId: 1,
        task: WriterTask.general,
        question: '  What is HbA1c?  ',
        facts: [],
      ),
    );
    expect(p, endsWith('Purpose: explain\nQuestion: What is HbA1c?\n'));
  });
}
