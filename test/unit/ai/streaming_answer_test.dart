import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:swaiva_app/core/ai/ai_engine_types.dart';
import 'package:swaiva_app/core/ai/grounding/fact_prompt_builder.dart';
import 'package:swaiva_app/core/ai/grounding/grounded_answerer.dart';
import 'package:swaiva_app/core/ai/grounding/sentence_splitter.dart';
import 'package:swaiva_app/core/ai/writer/answer_writer.dart';
import 'package:swaiva_app/core/ai/writer/cloud_writer.dart';
import 'package:swaiva_app/core/ai/writer/gemma_model_file.dart';
import 'package:swaiva_app/core/ai/writer/on_device_writer.dart';
import 'package:swaiva_app/core/ai/writer/writer_selector.dart';
import 'package:swaiva_app/core/cloud/cloud_gateway.dart';
import 'package:swaiva_app/core/database/app_database.dart';
import 'package:swaiva_app/core/database/models/consent_record.dart';
import 'package:swaiva_app/features/consent/data/consent_repository.dart';

import '../../helpers/cloud_fakes.dart';

class _VerifiedModel extends GemmaModelFile {
  _VerifiedModel() : super(baseDir: () async => Directory.systemTemp);
  @override
  Future<bool> isVerified() async => true;
}

void main() {
  final now = DateTime(2026, 11, 23, 10);

  group('SentenceSplitter', () {
    test('ends at . ? ! before a space, or a line break', () {
      final (s, rest) = SentenceSplitter.take(
        'HbA1c was 5.9 % [f1]. Is that high? Yes!\nIt was 6.1',
      );
      expect(s, ['HbA1c was 5.9 % [f1]. ', 'Is that high? ', 'Yes!\n']);
      expect(rest, 'It was 6.1', reason: 'unfinished, and 6.1 is not cut');
    });

    test('keeps line breaks as the separator', () {
      expect(SentenceSplitter.separatorOf('A. '), ' ');
      expect(SentenceSplitter.separatorOf('A.\n'), '\n');
      expect(SentenceSplitter.separatorOf('A.\n\n\n'), '\n\n');
    });
  });

  group('GroundedAnswerer.answerStream', () {
    late AppDatabase db;
    late ConsentRepository consents;
    late FakeGeminiClient gemini;
    late FakeGemmaRuntime gemma;

    setUp(() {
      db = AppDatabase.openInMemory();
      consents = ConsentRepository(db)..grant(1, ConsentPurpose.explain);
      gemini = FakeGeminiClient();
      gemma = FakeGemmaRuntime();
    });
    tearDown(() => db.dispose());

    GroundedAnswerer answerer({bool flagship = true}) => GroundedAnswerer(
      WriterSelector(
        device: FakeDeviceSpecSource(flagship ? flagshipSpec : everydaySpec),
        onDevice: OnDeviceWriter(runtime: gemma, modelFile: _VerifiedModel()),
        cloud: CloudWriter(makeGateway(db, consents, gemini, now: now)),
        override: 'auto',
      ),
      now: () => now,
    );

    WriterRequest request() => WriterRequest(
      purpose: ConsentPurpose.explain,
      profileId: 1,
      task: WriterTask.answer,
      question: 'Has my fasting glucose changed?',
      facts: glucoseFacts(now: now),
    );

    test('shows each checked sentence as soon as it is finished', () async {
      gemma.reply =
          'Your fasting glucose was 110 mg/dL [f1]. '
          'Before that it was 104 mg/dL [f2].';
      final updates = await answerer().answerStream(request()).toList();
      expect(updates.where((u) => !u.isDone), hasLength(1));
      final first = updates.first;
      expect(first.text, contains('110 mg/dL (Fictional Diagnostics'));
      expect(first.text, isNot(contains('104')));
      expect(first.engine, AiInferenceEngine.gemma4LiteRt);
      final last = updates.last;
      expect(last.isDone, isTrue);
      expect(last.usedTemplate, isFalse);
      expect(last.text, contains('104 mg/dL'));
      expect(last.cited, hasLength(2));
    });

    test('a report is named once, at its first citation', () async {
      gemma.reply =
          'Your fasting glucose was 110 mg/dL [f1]. '
          'That is above the printed range of 70-100 [f1]. '
          'Earlier it was 104 mg/dL [f2].';
      final last = await answerer().answerStream(request()).last;
      expect(last.usedTemplate, isFalse);
      expect('Fictional Diagnostics Sugar Panel'.allMatches(last.text).length,
          lessThanOrEqualTo(2),
          reason: 'f1 and f2 are two dates, each named once');
      expect(last.text, contains('range of 70-100.'),
          reason: 'the repeat citation is dropped cleanly');
      expect(last.cited, hasLength(2), reason: 'sources still list both');
      final oneShot = await answerer().answer(request());
      expect(oneShot.text, last.text);
    });

    test('the streamed answer matches the one-shot answer', () async {
      gemma.reply =
          'Your fasting glucose was 110 mg/dL [f1]. '
          'Before that it was 104 mg/dL [f2].';
      final streamed = await answerer().answerStream(request()).last;
      final oneShot = await answerer().answer(request());
      expect(streamed.text, oneShot.text);
    });

    test(
      'a sentence with an unknown number stops the writer; template shown',
      () async {
        gemma.reply =
            'Your fasting glucose was 110 mg/dL [f1]. '
            'That is 999 above normal [f1]. '
            'This sentence is never needed because the model is stopped.';
        final total = splitIntoPieces(gemma.reply).length;
        final updates = await answerer().answerStream(request()).toList();
        final last = updates.last;
        expect(last.usedTemplate, isTrue);
        expect(last.reason, TemplateReason.numberNotInFacts);
        expect(last.engine, AiInferenceEngine.deterministicEngine);
        expect(last.text, isNot(contains('999')));
        expect(
          gemma.piecesSent,
          lessThan(total),
          reason: 'generation is cancelled at the failing sentence',
        );
      },
    );

    test('an unknown fact id fails the sentence', () async {
      gemma.reply = 'It was 110 mg/dL [f9]. More text here.';
      final last = await answerer().answerStream(request()).last;
      expect(last.reason, TemplateReason.badCitation);
    });

    test('uncited sentences wait until a cited one passes', () async {
      gemma.reply =
          'Fasting glucose is measured after not eating. '
          'Yours was 110 mg/dL [f1]. '
          'It was 104 mg/dL before [f2].';
      final updates = await answerer().answerStream(request()).toList();
      final first = updates.first;
      expect(first.text, startsWith('Fasting glucose is measured'));
      expect(first.text, contains('110 mg/dL ('));
    });

    test('a reply that never cites shows nothing, then the template', () async {
      gemma.reply = 'Fasting glucose is a blood test. It is common.';
      final updates = await answerer().answerStream(request()).toList();
      expect(updates, hasLength(1));
      expect(updates.single.reason, TemplateReason.noCitation);
    });

    test('no facts -> template at once, writer never asked', () async {
      final updates = await answerer()
          .answerStream(
            const WriterRequest(
              purpose: ConsentPurpose.explain,
              profileId: 1,
              task: WriterTask.answer,
              question: 'q',
              facts: [],
            ),
          )
          .toList();
      expect(updates.single.reason, TemplateReason.noFacts);
      expect(gemma.prompts, isEmpty);
    });

    test('Gemma fails before any text -> Gemini streams instead', () async {
      gemma.failGenerate = true;
      gemini.reply = (_) => 'It was 110 mg/dL [f1].';
      final last = await answerer().answerStream(request()).last;
      expect(last.engine, AiInferenceEngine.cloudRelayGeminiFlash);
      expect(last.usedTemplate, isFalse);
      expect(db.getSendLog(profileId: 1), hasLength(1));
    });

    test('Gemini stream: one send_log row with counts only', () async {
      gemini.reply = (_) =>
          'Your fasting glucose was 110 mg/dL [f1]. It was 104 mg/dL [f2].';
      final updates = await answerer(flagship: false)
          .answerStream(request())
          .toList();
      expect(updates.last.engine, AiInferenceEngine.cloudRelayGeminiFlash);
      expect(updates.where((u) => !u.isDone), isNotEmpty);
      final log = db.getSendLog(profileId: 1).single;
      expect(log.factCount, 2);
      expect(log.charsSent, gemini.prompts.single.length);
    });

    test('Gemini error after the first piece -> template', () async {
      gemini.streamError = StateError('connection reset');
      final last = await answerer(flagship: false).answerStream(request()).last;
      expect(last.reason, TemplateReason.writerUnavailable);
      expect(
        db.getSendLog(profileId: 1),
        hasLength(1),
        reason: 'the request left the phone, so it is logged',
      );
    });
  });

  group('CloudGateway.writeStream', () {
    late AppDatabase db;
    late ConsentRepository consents;
    late FakeGeminiClient gemini;
    late CloudGateway gateway;

    setUp(() {
      db = AppDatabase.openInMemory();
      consents = ConsentRepository(db)..grant(1, ConsentPurpose.explain);
      gemini = FakeGeminiClient(
        reply: (_) => 'A long reply that arrives in many small pieces [f1].',
      );
      gateway = makeGateway(db, consents, gemini, now: now);
    });
    tearDown(() => db.dispose());

    final request = WriterRequest(
      purpose: ConsentPurpose.explain,
      profileId: 1,
      task: WriterTask.answer,
      question: 'Has my fasting glucose changed?',
      facts: glucoseFacts(),
    );

    test('consent off before the call: nothing sent, no log row', () async {
      consents.revoke(1, ConsentPurpose.explain);
      await expectLater(
        gateway.writeStream(request).toList(),
        throwsA(isA<CloudCallBlocked>()),
      );
      expect(gemini.prompts, isEmpty);
      expect(db.getSendLog(profileId: 1), isEmpty);
    });

    test('consent turned off mid-reply ends the stream at once', () async {
      final pieces = <String>[];
      final done = Completer<Object?>();
      gateway
          .writeStream(request)
          .listen(
            (p) {
              pieces.add(p);
              if (pieces.length == 1) {
                consents.revoke(1, ConsentPurpose.explain);
              }
            },
            onError: (Object e) => done.complete(e),
            onDone: () => done.isCompleted ? null : done.complete(null),
            cancelOnError: true,
          );
      final error = await done.future;
      expect(error, isA<CloudCallBlocked>());
      expect(pieces, hasLength(1));
      expect(
        db.getSendLog(profileId: 1),
        hasLength(1),
        reason: 'the request had already left the phone',
      );
    });

    test('streamed calls are payload-guarded like one-shot calls', () async {
      await gateway.writeStream(request).toList();
      expect(gemini.prompts.single, FactPromptBuilder.build(request, now: now));
    });

    test('streamed writer path is the cloud', () {
      expect(CloudWriter(gateway).path, AiPath.cloud);
    });
  });
}
