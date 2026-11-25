import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:swaiva_app/core/ai/ai_engine_types.dart';
import 'package:swaiva_app/core/ai/grounding/citation_swapper.dart';
import 'package:swaiva_app/core/ai/grounding/fact.dart';
import 'package:swaiva_app/core/ai/grounding/fact_builder.dart';
import 'package:swaiva_app/core/ai/grounding/fact_prompt_builder.dart';
import 'package:swaiva_app/core/ai/grounding/grounded_answerer.dart';
import 'package:swaiva_app/core/ai/grounding/number_check.dart';
import 'package:swaiva_app/core/ai/grounding/template_answer.dart';
import 'package:swaiva_app/core/ai/writer/cloud_writer.dart';
import 'package:swaiva_app/core/ai/writer/gemma_model_file.dart';
import 'package:swaiva_app/core/ai/writer/on_device_writer.dart';
import 'package:swaiva_app/core/ai/writer/writer_selector.dart';
import 'package:swaiva_app/core/cloud/cloud_gateway.dart';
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

final _now = DateTime(2026, 11, 23, 10);

void main() {
  final facts = glucoseFacts(now: _now);

  group('NumberCheck', () {
    test('numbers from facts pass; fact ids are not numbers', () {
      expect(
        NumberCheck.passes(
            'Your fasting glucose was 110 mg/dL [f1], up from 104 [f2]; the '
            'printed range is 70-100. That was 3 months ago.',
            facts,
            now: _now),
        isTrue,
      );
    });

    test('any number not in the facts fails', () {
      // (6 would pass: f2 reads "6 months ago", which is a fact.)
      expect(NumberCheck.unknownNumbers('It rose by 15 [f1].', facts, now: _now),
          {'15'});
      expect(NumberCheck.passes('Aim for under 99 [f1].', facts, now: _now),
          isFalse);
      expect(NumberCheck.passes('110.0 mg/dL [f1]', facts, now: _now), isTrue,
          reason: '110.0 equals 110');
    });

    test('a computed change fact makes the delta citable', () {
      final withDelta = [
        ...facts,
        Fact(
          id: 'f3',
          testName: 'Change in Fasting glucose since the previous report',
          valueText: '+6',
          unit: 'mg/dL',
          observedAt: _now,
          reportId: 'x',
          reportTitle: '',
          computedLabel: 'calculated from your last 2 reports',
        ),
      ];
      expect(NumberCheck.passes('It rose by 6 mg/dL [f3].', withDelta, now: _now),
          isTrue);
    });

    test('list numbering is not a number; values still are', () {
      expect(
        NumberCheck.passes(
            '1. Your fasting glucose was 110 mg/dL [f1].\n'
            '2) It was 104 before [f2].',
            facts,
            now: _now),
        isTrue,
      );
      // A streamed sentence that is only the marker.
      expect(NumberCheck.passes('1.', facts, now: _now), isTrue);
      // A decimal at the start of a line is a value, not a marker.
      expect(NumberCheck.passes('5.4 is high [f1].', facts, now: _now),
          isFalse);
      // A number after the marker still has to be in the facts.
      expect(NumberCheck.passes('3. Aim for 99 [f1].', facts, now: _now),
          isFalse);
      // Three digits are never a marker.
      expect(NumberCheck.passes('120. That is high [f1].', facts, now: _now),
          isFalse);
    });
  });

  group('CitationSwapper', () {
    test('swaps single, grouped and adjacent ids for report name and date', () {
      final s = CitationSwapper.swap(
          'Latest 110 [f1]. Before that 104 [f2]. Both [f1, f2]. Again [f1][f2].',
          facts);
      expect(s.text, contains('Latest 110 (Fictional Diagnostics Sugar Panel, 23 Aug 2026).'));
      expect(s.text, contains('Before that 104 (Fictional Diagnostics Sugar Panel, 7 May 2026).'));
      expect(s.text, isNot(contains('[f')));
      expect(s.cited.map((f) => f.id), ['f1', 'f2']);
    });

    test('unknown id throws', () {
      expect(() => CitationSwapper.swap('x [f9]', facts),
          throwsA(isA<CitationError>()));
    });
  });

  group('TemplateAnswer', () {
    test('built only from facts, latest first, with sources', () {
      final t = TemplateAnswer.build(facts);
      expect(t, startsWith('Latest Fasting glucose: 110 mg/dL (printed range 70-100)'));
      expect(t, contains('Fictional Diagnostics Sugar Panel, 23 Aug 2026'));
      expect(t, contains('Earlier: 104 mg/dL on 7 May 2026.'));
    });

    test('no facts', () {
      expect(TemplateAnswer.build(const []), contains('No matching results'));
    });
  });

  group('GroundedAnswerer (both writers)', () {
    late AppDatabase db;
    late ConsentRepository consents;
    late FakeGeminiClient gemini;
    late FakeGemmaRuntime gemma;

    final request = WriterRequest(
      purpose: ConsentPurpose.explain,
      profileId: 1,
      task: WriterTask.answer,
      question: 'Has my fasting glucose changed?',
      facts: facts,
    );

    setUp(() {
      db = AppDatabase.openInMemory();
      consents = ConsentRepository(db)
        ..grant(1, ConsentPurpose.explain);
      gemini = FakeGeminiClient();
      gemma = FakeGemmaRuntime();
    });
    tearDown(() => db.dispose());

    GroundedAnswerer answerer({required bool flagship}) => GroundedAnswerer(
      WriterSelector(
        device: FakeDeviceSpecSource(flagship ? flagshipSpec : everydaySpec),
        onDevice: OnDeviceWriter(runtime: gemma, modelFile: _VerifiedModel()),
        cloud: CloudWriter(makeGateway(db, consents, gemini, now: _now)),
      ),
      now: () => _now,
    );

    for (final flagship in [true, false]) {
      final label = flagship ? 'Gemma (flagship)' : 'Gemini (everyday)';

      test('$label: good reply is checked and cited', () async {
        const reply = 'Your fasting glucose was 110 mg/dL [f1], up from 104 [f2].';
        gemma.reply = reply;
        gemini.reply = (_) => reply;
        final a = await answerer(flagship: flagship).answer(request);
        expect(a.usedTemplate, isFalse);
        expect(a.text, contains('110 mg/dL (Fictional Diagnostics Sugar Panel, 23 Aug 2026)'));
        expect(a.engine,
            flagship ? AiInferenceEngine.gemma4LiteRt : AiInferenceEngine.cloudRelayGeminiFlash);
      });

      test('$label: invented number -> template answer', () async {
        const reply = 'Your glucose is 126, which is diabetic [f1].';
        gemma.reply = reply;
        gemini.reply = (_) => reply;
        final a = await answerer(flagship: flagship).answer(request);
        expect(a.usedTemplate, isTrue);
        expect(a.reason, TemplateReason.numberNotInFacts);
        expect(a.text, isNot(contains('126')));
        expect(a.engine, AiInferenceEngine.deterministicEngine);
      });

      test('$label: unknown fact id -> template', () async {
        gemma.reply = '110 [f7]';
        gemini.reply = (_) => '110 [f7]';
        final a = await answerer(flagship: flagship).answer(request);
        expect(a.reason, TemplateReason.badCitation);
      });

      test('$label: no citation -> template', () async {
        gemma.reply = 'It was 110.';
        gemini.reply = (_) => 'It was 110.';
        final a = await answerer(flagship: flagship).answer(request);
        expect(a.reason, TemplateReason.noCitation);
      });
    }

    test('DoD: same question, same cited answer on both phones', () async {
      const reply = 'Your latest fasting glucose was 110 mg/dL [f1]; before '
          'that it was 104 mg/dL [f2]. The printed range is 70-100 [f1].';
      gemma.reply = reply;
      gemini.reply = (_) => reply;
      final onPhone = await answerer(flagship: true).answer(request);
      final inCloud = await answerer(flagship: false).answer(request);
      expect(onPhone.usedTemplate, isFalse);
      expect(inCloud.usedTemplate, isFalse);
      expect(onPhone.text, inCloud.text);
      expect(gemma.prompts.single, gemini.prompts.single,
          reason: 'same prompt, fact ids included, on both paths');
      expect(gemma.prompts.single, contains('[f1] Fasting glucose: 110 mg/dL'));
    });

    test('consent off on everyday phone -> template, nothing sent', () async {
      consents.revoke(1, ConsentPurpose.explain);
      final a = await answerer(flagship: false).answer(request);
      expect(a.usedTemplate, isTrue);
      expect(a.reason, TemplateReason.writerUnavailable);
      expect(a.error, isA<CloudCallBlocked>());
      expect(gemini.prompts, isEmpty);
      expect(a.text, contains('110 mg/dL'));
    });

    test('no facts -> template without calling a writer', () async {
      final a = await answerer(flagship: false).answer(const WriterRequest(
        purpose: ConsentPurpose.explain,
        profileId: 1,
        task: WriterTask.answer,
        question: 'q',
        facts: [],
      ));
      expect(a.reason, TemplateReason.noFacts);
      expect(gemini.prompts, isEmpty);
    });
  });

  group('FactBuilder + GroundedQaService on DB rows', () {
    late AppDatabase db;
    late FakeGeminiClient gemini;

    setUp(() {
      db = AppDatabase.openInMemory();
      var i = 0;
      for (final (v, month) in [(95.0, 1), (104.0, 5), (110.0, 8)]) {
        final id = 'p$i';
        db.insertDocument(
          DocumentEntry(
            id: id,
            title: 'Parent sugar panel ${i + 1}',
            docType: DocType.labReport,
            encryptedFilePath: 'vault/$id.enc',
            mimeType: 'application/pdf',
            reportDate: DateTime(2026, month, 10).millisecondsSinceEpoch,
            importedAt: DateTime(2026, month, 10).millisecondsSinceEpoch,
            processingStatus: ProcessingStatus.verified,
          ),
          profileId: 1,
        );
        db.insertObservations([
          ObservationEntry(
            id: 'po$i',
            docId: id,
            canonicalCode: 'GLUCOSE_FASTING',
            rawTestName: 'Fasting Glucose',
            valueNumeric: v,
            valueText: v.toStringAsFixed(0),
            unit: 'mg/dL',
            refRangeLow: 70,
            refRangeHigh: 100,
            refRangeRaw: '70-100',
            abnormalFlag: v > 100 ? AbnormalFlag.high : AbnormalFlag.normal,
            observedAt: DateTime(2026, month, 10).millisecondsSinceEpoch,
            pageNum: 1,
            bboxJson: '[0,0,1,1]',
            confidence: 0.95,
          ),
        ], profileId: 1);
        i++;
      }
      gemini = FakeGeminiClient();
    });
    tearDown(() => db.dispose());

    test('facts are newest first with a Dart-computed change', () {
      final obs = db.getObservationsByCanonicalCode('GLUCOSE_FASTING', profileId: 1);
      final facts = FactBuilder.fromObservations(db, 1, obs);
      expect(facts.take(3).map((f) => f.valueText), ['110', '104', '95']);
      final delta = facts.last;
      expect(delta.computedLabel, isNotNull);
      expect(delta.valueText, '+6');
    });

    test("Ask on the owner's profile: cited answer via Gemini", () async {
      final consents = ConsentRepository(db)
        ..grant(1, ConsentPurpose.explain);
      gemini.reply = (_) =>
          'Fasting glucose was 110 mg/dL [f1], up 6 mg/dL since the previous report [f4].';
      final qa = GroundedQaService(
        db: db,
        dictionary: BiomarkerDictionary(const []),
        profileId: 1,
        answerer: GroundedAnswerer(WriterSelector(
          device: FakeDeviceSpecSource(everydaySpec),
          onDevice: OnDeviceWriter(runtime: FakeGemmaRuntime()),
          cloud: CloudWriter(makeGateway(db, consents, gemini)),
        )),
      );
      final r = await qa.answerQuestion('show my last 3 fasting glucose values');
      // Link to the source entry; its report and date are in sourceFacts.
      final link = RegExp(r'110 mg/dL \[(\d)\]')
          .firstMatch(r.educationalExplanation);
      expect(link, isNotNull, reason: r.educationalExplanation);
      final source = r.sourceFacts[int.parse(link!.group(1)!) - 1];
      expect(source.statement, contains('2026-08-10'), reason: 'panel 3');
      expect(r.educationalExplanation,
          contains('(calculated from your last 2 reports)'));
      expect(r.engineUsed, AiInferenceEngine.cloudRelayGeminiFlash);
      final sent = gemini.prompts.single;
      expect(sent, isNot(contains('Kamala')));
      expect(sent, isNot(contains('Parent sugar panel')));
      expect(sent, isNot(contains('2026')));
      expect(db.getSendLog(profileId: 1), hasLength(1));
    });
  });
}
