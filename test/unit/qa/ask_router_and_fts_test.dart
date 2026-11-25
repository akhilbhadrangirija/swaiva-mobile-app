import 'package:flutter_test/flutter_test.dart';
import 'package:swaiva_app/core/ai/ai_engine_types.dart';
import 'package:swaiva_app/core/ai/grounding/grounded_answerer.dart';
import 'package:swaiva_app/core/ai/writer/cloud_writer.dart';
import 'package:swaiva_app/core/ai/writer/on_device_writer.dart';
import 'package:swaiva_app/core/ai/writer/writer_selector.dart';
import 'package:swaiva_app/core/database/app_database.dart';
import 'package:swaiva_app/core/database/models/consent_record.dart';
import 'package:swaiva_app/core/database/models/document_entry.dart';
import 'package:swaiva_app/core/database/models/observation_entry.dart';
import 'package:swaiva_app/core/normalizer/biomarker_dictionary.dart';
import 'package:swaiva_app/features/consent/data/consent_repository.dart';
import 'package:swaiva_app/features/qa/domain/ask_router.dart';
import 'package:swaiva_app/features/qa/domain/grounded_qa_service.dart';

import '../../helpers/cloud_fakes.dart';

void main() {
  group('AskRouter (rule-based)', () {
    final router = AskRouter(BiomarkerDictionary(const []));
    test('value questions -> SQL', () {
      for (final q in [
        'What was my last cholesterol?',
        'Show the trend',
        'Has it changed since March?',
        'compare my two reports',
        'my latest results',
        'which values are out of range',
        'what was my sugar',
      ]) {
        expect(router.route(q), AskRoute.sql, reason: q);
      }
    });
    test('open questions -> FTS', () {
      for (final q in [
        'Did any report mention fatty liver?',
        'What did the ultrasound say about the kidneys',
        'thyroid antibodies',
      ]) {
        expect(router.route(q), AskRoute.fts, reason: q);
      }
    });
  });

  group('report_text', () {
    late AppDatabase db;
    DocumentEntry doc(String id, String title) => DocumentEntry(
      id: id,
      title: title,
      docType: DocType.labReport,
      encryptedFilePath: 'vault/$id.enc',
      mimeType: 'application/pdf',
      reportDate: DateTime(2026, 9, 1).millisecondsSinceEpoch,
      importedAt: DateTime(2026, 9, 1).millisecondsSinceEpoch,
      processingStatus: ProcessingStatus.verified,
    );

    setUp(() {
      db = AppDatabase.openInMemory();
      db.insertDocument(doc('s-us', 'Abdomen ultrasound'), profileId: 1);
      db.insertReportText(
        reportId: 's-us',
        body: 'Ultrasound abdomen: mild fatty liver. Kidneys normal. '
            'Patient Name: Alex Mathew, Ph 9876543210, UHID AB99887',
        profileId: 1,
      );
      db.insertObservations([
        ObservationEntry(
          id: 's-alt',
          docId: 's-us',
          canonicalCode: 'ALT',
          rawTestName: 'ALT (SGPT)',
          valueNumeric: 52,
          valueText: '52',
          unit: 'U/L',
          refRangeLow: 7,
          refRangeHigh: 56,
          refRangeRaw: '7-56',
          abnormalFlag: AbnormalFlag.normal,
          observedAt: DateTime(2026, 9, 1).millisecondsSinceEpoch,
          pageNum: 1,
          bboxJson: '[0,0,1,1]',
          confidence: 0.9,
        ),
      ], profileId: 1);
    });
    tearDown(() => db.dispose());

    test('text is scrubbed on every write', () {
      final body = db.searchReportText('fatty liver', profileId: 1).single.body;
      expect(body, contains('fatty liver'));
      expect(body, isNot(contains('9876543210')));
      expect(body, isNot(contains('AB99887')));
      expect(body, isNot(contains('Alex Mathew')));
    });

    test('search finds matching reports only', () {
      expect(db.searchReportText('liver', profileId: 1).map((r) => r.reportId),
          ['s-us']);
      expect(db.searchReportText('gallstones', profileId: 1), isEmpty);
      expect(db.searchReportText('the and of', profileId: 1), isEmpty,
          reason: 'stop words only');
    });

    test('deleting a report removes its text', () {
      db.deleteDocument('s-us', profileId: 1);
      expect(db.searchReportText('liver', profileId: 1), isEmpty);
    });

    test('open question -> FTS -> facts -> cited answer', () async {
      final consents = ConsentRepository(db)
        ..grant(1, ConsentPurpose.explain);
      final gemini = FakeGeminiClient(
          reply: (_) => 'The report with fatty liver also lists ALT 52 U/L [f1].');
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
      final r = await qa.answerQuestion('Did any report mention fatty liver?');
      // The text links to source 1; its name and date are in the sources list.
      expect(r.educationalExplanation, contains('ALT 52 U/L [1]'));
      expect(r.sourceFacts.single.statement, contains('Abdomen ultrasound'));
      expect(r.sourceFacts.single.observationId, 's-alt');
      expect(r.engineUsed, AiInferenceEngine.cloudRelayGeminiFlash);
      // The report text itself never goes to the cloud, only facts.
      expect(gemini.prompts.single, isNot(contains('fatty liver.')));
      expect(gemini.prompts.single, contains('[f1] ALT (SGPT): 52 U/L'));
    });

    test('Ask streams the checked answer sentence by sentence', () async {
      final consents = ConsentRepository(db)
        ..grant(1, ConsentPurpose.explain);
      final gemini = FakeGeminiClient(
        reply: (_) => 'The ultrasound report also lists ALT [f1]. '
            'Its value was 52 U/L [f1].',
      );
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
      final events = await qa
          .streamQuestionResponse('Did any report mention fatty liver?')
          .toList();
      // Citations first (no text yet), then sentence 1, then the whole answer.
      expect(events.first.accumulatedText, isEmpty);
      expect(events.first.sourceFacts.single.observationId, 's-alt');
      final partial = events.where((e) => !e.isDone && e.accumulatedText.isNotEmpty);
      expect(partial.single.accumulatedText, contains('lists ALT [1].'));
      expect(partial.single.accumulatedText, isNot(contains('52')));
      expect(events.last.isDone, isTrue);
      expect(events.last.accumulatedText, contains('52 U/L'));
      expect(events.last.engineUsed, AiInferenceEngine.cloudRelayGeminiFlash);
    });
  });
}
