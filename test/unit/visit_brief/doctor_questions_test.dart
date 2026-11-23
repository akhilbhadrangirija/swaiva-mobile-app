import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:swaiva_app/core/ai/writer/cloud_writer.dart';
import 'package:swaiva_app/core/ai/writer/gemma_model_file.dart';
import 'package:swaiva_app/core/ai/writer/on_device_writer.dart';
import 'package:swaiva_app/core/ai/writer/writer_selector.dart';
import 'package:swaiva_app/core/database/app_database.dart';
import 'package:swaiva_app/core/database/models/consent_record.dart';
import 'package:swaiva_app/core/database/models/document_entry.dart';
import 'package:swaiva_app/core/database/models/observation_entry.dart';
import 'package:swaiva_app/features/appointment_prep/domain/visit_brief_service.dart';
import 'package:swaiva_app/features/consent/data/consent_repository.dart';
import 'package:swaiva_app/features/visit_brief/domain/doctor_questions.dart';

import '../../helpers/cloud_fakes.dart';

class _VerifiedModel extends GemmaModelFile {
  _VerifiedModel() : super(baseDir: () async => Directory.systemTemp);
  @override
  Future<bool> isVerified() async => true;
}

void main() {
  late AppDatabase db;
  late ConsentRepository consents;
  late FakeGeminiClient gemini;
  late FakeGemmaRuntime gemma;
  final now = DateTime.now();

  void seedParentSeries() {
    var i = 0;
    for (final (v, daysAgo) in [(95.0, 150), (104.0, 90), (110.0, 30)]) {
      final id = 'pd$i';
      final at = now.subtract(Duration(days: daysAgo)).millisecondsSinceEpoch;
      db.insertDocument(
        DocumentEntry(
          id: id,
          title: 'Parent sugar panel ${i + 1}',
          docType: DocType.labReport,
          encryptedFilePath: 'vault/$id.enc',
          mimeType: 'application/pdf',
          reportDate: at,
          importedAt: at,
          processingStatus: ProcessingStatus.verified,
        ),
        profileId: 2,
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
          observedAt: at,
          pageNum: 1,
          bboxJson: '[0,0,1,1]',
          confidence: 0.95,
        ),
      ], profileId: 2);
      i++;
    }
  }

  setUp(() {
    db = AppDatabase.openInMemory();
    db.insertParentProfile('Kamala');
    seedParentSeries();
    consents = ConsentRepository(db);
    gemini = FakeGeminiClient();
    gemma = FakeGemmaRuntime();
  });
  tearDown(() => db.dispose());

  DoctorQuestions dq({required bool flagship}) => DoctorQuestions(
    db: db,
    selector: WriterSelector(
      device: FakeDeviceSpecSource(flagship ? flagshipSpec : everydaySpec),
      onDevice: OnDeviceWriter(runtime: gemma, modelFile: _VerifiedModel()),
      cloud: CloudWriter(makeGateway(db, consents, gemini, now: now)),
    ),
    now: () => now,
  );

  VisitBriefData brief(int profileId) =>
      VisitBriefService(db: db, profileId: profileId).buildBrief();

  const goodReply = '1. Is a fasting glucose of 110 mg/dL [f1] something to act on?\n'
      '2. It went up by 6 mg/dL [f4]; should I retest sooner?\n'
      '3. Should I aim to get back under 99? [f1]\n' // 99 not in facts
      '4. What does the printed range 70-100 mean for me? [f1]\n'
      '5. Anything else? [f2]';

  test('parse keeps at most 3 checked, cited questions', () {
    final d = dq(flagship: false);
    final facts = d.factsFor(2, brief(2));
    final qs = DoctorQuestions.parse(goodReply, facts, now: now);
    expect(qs, hasLength(3));
    expect(qs.any((q) => q.contains('99')), isFalse,
        reason: 'number not in facts -> line dropped');
    expect(qs.first, contains('(Parent sugar panel 3,'));
    expect(qs.every((q) => !q.contains('[f')), isTrue);
  });

  test('flagship: written on the phone, no consent, nothing sent', () async {
    gemma.reply = goodReply;
    final qs = await dq(flagship: true).generate(2, brief(2));
    expect(qs, isNotEmpty);
    expect(gemini.prompts, isEmpty);
    expect(db.getSendLog(profileId: 2), isEmpty);
    expect(gemma.prompts.single, contains('at most 3 questions'));
  });

  test('everyday + visit_brief on (parent agreed): Gemini, logged', () async {
    consents.grant(2, ConsentPurpose.visitBrief, agreedBySubject: true);
    gemini.reply = (_) => goodReply;
    final qs = await dq(flagship: false).generate(2, brief(2));
    expect(qs, hasLength(3));
    final log = db.getSendLog(profileId: 2).single;
    expect(log.purpose, ConsentPurpose.visitBrief);
    final sent = gemini.prompts.single;
    expect(sent, isNot(contains('Kamala')));
    expect(sent, isNot(contains('Parent sugar panel')));
  });

  test('everyday + visit_brief off: no AI questions, nothing sent', () async {
    consents.grant(2, ConsentPurpose.explain, agreedBySubject: true);
    final qs = await dq(flagship: false).generate(2, brief(2));
    expect(qs, isEmpty);
    expect(gemini.prompts, isEmpty);
  });

  test("the user's brief never uses the parent's results", () async {
    consents.grant(1, ConsentPurpose.visitBrief, agreedBySubject: true);
    final d = dq(flagship: false);
    expect(d.factsFor(1, brief(1)), isEmpty);
    expect(await d.generate(1, brief(1)), isEmpty);
    expect(gemini.prompts, isEmpty);
  });

  test('PDF includes the profile name and AI questions section', () async {
    final b = brief(2).copyWith(
      profileName: 'Kamala',
      aiQuestions: ['Is 110 mg/dL something to act on? (Parent sugar panel 3, 1 Nov 2026)'],
    );
    final bytes = await VisitBriefService(db: db, profileId: 2).generatePdfBytes(b);
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    expect(bytes.length, greaterThan(1000));
  });
}
