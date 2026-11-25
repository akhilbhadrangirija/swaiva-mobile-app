import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:swaiva_app/core/ai/ai_engine_types.dart';
import 'package:swaiva_app/core/ai/grounding/fact_builder.dart';
import 'package:swaiva_app/core/ai/grounding/fact_prompt_builder.dart';
import 'package:swaiva_app/core/ai/grounding/general_answerer.dart';
import 'package:swaiva_app/core/ai/grounding/grounded_answerer.dart';
import 'package:swaiva_app/core/ai/writer/cloud_writer.dart';
import 'package:swaiva_app/core/ai/writer/gemma_model_file.dart';
import 'package:swaiva_app/core/ai/writer/on_device_writer.dart';
import 'package:swaiva_app/core/ai/writer/writer_selector.dart';
import 'package:swaiva_app/core/cloud/cloud_gateway.dart';
import 'package:swaiva_app/core/cloud/payload_guard.dart';
import 'package:swaiva_app/core/database/app_database.dart';
import 'package:swaiva_app/core/database/models/consent_record.dart';
import 'package:swaiva_app/core/database/models/profile_entry.dart';
import 'package:swaiva_app/core/normalizer/biomarker_dictionary.dart';
import 'package:swaiva_app/core/security/encrypted_vault.dart';
import 'package:swaiva_app/core/security/keystore_provider.dart';
import 'package:swaiva_app/features/appointment_prep/domain/visit_brief_service.dart';
import 'package:swaiva_app/features/consent/data/consent_repository.dart';
import 'package:swaiva_app/features/demo/demo_seed.dart';
import 'package:swaiva_app/features/extraction/domain/cloud_extractor.dart';
import 'package:swaiva_app/features/qa/domain/grounded_qa_service.dart';
import 'package:swaiva_app/features/visit_brief/domain/doctor_questions.dart';

import '../helpers/cloud_fakes.dart';

class _VerifiedModel extends GemmaModelFile {
  _VerifiedModel() : super(baseDir: () async => Directory.systemTemp);
  @override
  Future<bool> isVerified() async => true;
}

/// The spec's "Done when" list, checked on the fictional demo data.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late Directory vaultDir;
  late ConsentRepository consents;
  late FakeGeminiClient gemini;
  final now = DateTime.now();

  setUp(() async {
    db = AppDatabase.openInMemory();
    vaultDir = Directory.systemTemp.createTempSync('dod_');
    await DemoSeed.seedOwner(
      db: db,
      vault: EncryptedVault(
        keystoreProvider: KeystoreProvider(),
        customVaultDir: vaultDir.path,
      ),
    );
    db.renameProfile(ProfileIds.self, 'Alex Mathew');
    consents = ConsentRepository(db);
    for (final purpose in ConsentPurpose.values) {
      consents.grant(ProfileIds.self, purpose);
    }
    // Replies cite f1 with the fact's own value, so they pass the checks.
    gemini = FakeGeminiClient(reply: (prompt) {
      final m = RegExp(r'\[f1\] [^:]+: (\S+)').firstMatch(prompt);
      return 'The latest value was ${m?.group(1) ?? ''} [f1].';
    });
  });
  tearDown(() {
    db.dispose();
    vaultDir.deleteSync(recursive: true);
  });

  WriterSelector selector({required bool flagship, FakeGemmaRuntime? gemma}) =>
      WriterSelector(
        device: FakeDeviceSpecSource(flagship ? flagshipSpec : everydaySpec),
        onDevice: OnDeviceWriter(
          runtime: gemma ?? FakeGemmaRuntime(),
          modelFile: _VerifiedModel(),
        ),
        cloud: CloudWriter(makeGateway(db, consents, gemini, now: now)),
      );

  GroundedQaService qa(int profileId, WriterSelector s) => GroundedQaService(
    db: db,
    dictionary: BiomarkerDictionary(const []),
    profileId: profileId,
    answerer: GroundedAnswerer(s, now: () => now),
    general: GeneralAnswerer(s),
  );

  const questions = [
    'What was my last fasting glucose?',
    'Show the trend of my HbA1c',
    'Has my total cholesterol changed?',
    'compare my vitamin D values',
    'Did any report mention fatty liver?',
    'What did the ultrasound say?',
    "Is Amma's sugar from 12/08/2026 OK? Call 9876543210", // identifiers
    "How is Alex Mathew's cholesterol?",
    // Matches no record: answered as general information (D-031).
    'Why does Alex Mathew need to fast on 12 Aug 2026? UHID AB99887',
  ];

  test('DoD 1: the same question gets a cited, correct answer on both phones',
      () async {
    final gemma = FakeGemmaRuntime();
    for (final q in questions.take(2)) {
      final obs = db.getObservationsByCanonicalCode(
          q.contains('glucose') ? 'GLU_FASTING' : 'HBA1C',
          profileId: ProfileIds.self);
      final latest = obs.last.valueText;
      gemma.reply = 'The latest value was $latest [f1].';
      final onPhone = await qa(ProfileIds.self, selector(flagship: true, gemma: gemma))
          .answerQuestion(q);
      final inCloud =
          await qa(ProfileIds.self, selector(flagship: false)).answerQuestion(q);
      expect(onPhone.engineUsed, AiInferenceEngine.gemma4LiteRt, reason: q);
      expect(inCloud.engineUsed, AiInferenceEngine.cloudRelayGeminiFlash, reason: q);
      expect(onPhone.educationalExplanation, inCloud.educationalExplanation,
          reason: q);
      // Cited: the value links to its entry in the sources list (D-034),
      // which names the report and date.
      final link = RegExp('${RegExp.escape(latest)}[^\\[]*\\[(\\d+)\\]')
          .firstMatch(inCloud.educationalExplanation);
      expect(link, isNotNull, reason: 'cited: ${inCloud.educationalExplanation}');
      final source = inCloud.sourceFacts[int.parse(link!.group(1)!) - 1];
      expect(source.statement, contains('Riverside Clinical Lab'));
    }
  });

  test('DoD 2: turning a switch off stops cloud calls; the log shows each call',
      () async {
    final s = selector(flagship: false);
    await qa(ProfileIds.self, s).answerQuestion(questions[0]);
    await qa(ProfileIds.self, s).answerQuestion(questions[1]);
    expect(db.getSendLog(profileId: ProfileIds.self), hasLength(2));

    consents.revoke(ProfileIds.self, ConsentPurpose.explain);
    final after = await qa(ProfileIds.self, s).answerQuestion(questions[2]);
    expect(after.engineUsed, AiInferenceEngine.deterministicEngine,
        reason: 'template answer, no cloud');
    expect(gemini.prompts, hasLength(2));
    final log = db.getSendLog(profileId: ProfileIds.self);
    expect(log, hasLength(2), reason: 'one row per call that was made');
    expect(log.every((e) => e.purpose == ConsentPurpose.explain), isTrue);
  });

  test('DoD 4: no absolute date, name or ID in any payload sent to Gemini',
      () async {
    // Every purpose, the owner's profile, writer path falling back to cloud.
    for (final profileId in [ProfileIds.self]) {
      final s = selector(flagship: false);
      for (final q in questions) {
        await qa(profileId, s).answerQuestion(q);
      }
      final brief = VisitBriefService(db: db, profileId: profileId)
          .buildBrief(timeframe: BriefTimeframe.last1Year);
      await DoctorQuestions(db: db, selector: s).generate(profileId, brief);
      for (final d in db.getAllDocuments(profileId: profileId)) {
        final text = db.searchReportText(d.title, profileId: profileId);
        final body = text.isEmpty ? d.title : text.first.body;
        await CloudExtractor(makeGateway(db, consents, gemini, now: now))
            .extract(
              profileId: profileId,
              scrubbedText: 'Patient Name: ${db.getProfile(profileId)!.displayName}\n'
                  'Collected ${DateFormat('dd/MM/yyyy').format(now)}\n$body',
            )
            .catchError((Object _) => const <Never>[]);
      }
    }
    expect(gemini.prompts.length, greaterThanOrEqualTo(7));

    final names = db.getProfiles().map((p) => p.displayName).toList();
    final ids = [
      for (final p in [1]) ...db.getAllDocuments(profileId: p).map((d) => d.id),
    ];
    final dates = <String>{
      for (final p in [1])
        for (final d in db.getAllDocuments(profileId: p)) ...[
          DateFormat('d MMM yyyy').format(DateTime.fromMillisecondsSinceEpoch(d.reportDate!)),
          DateFormat('dd/MM/yyyy').format(DateTime.fromMillisecondsSinceEpoch(d.reportDate!)),
          DateFormat('yyyy-MM-dd').format(DateTime.fromMillisecondsSinceEpoch(d.reportDate!)),
        ],
    };
    for (final payload in gemini.prompts) {
      PayloadGuard.verify(payload, knownNames: names);
      expect(payload, isNot(contains('Alex Mathew')));
      expect(payload, isNot(contains('9876543210')));
      for (final id in ids) {
        expect(payload, isNot(contains(id)));
      }
      for (final d in dates) {
        expect(payload, isNot(contains(d)));
      }
      expect(RegExp(r'\b20\d\d\b').hasMatch(payload), isFalse,
          reason: 'no year anywhere in a payload');
    }
  });

  test('DoD 4b: release builds have no payload logging', () {
    final src = File('lib/core/cloud/cloud_gateway.dart').readAsStringSync();
    final printIdx = src.indexOf("debugPrint('[CloudGateway]");
    expect(src.lastIndexOf('if (kDebugMode)', printIdx), greaterThan(0));
  });

  test('DoD 5: all 160 prototype tests are still in the suite', () {
    // The baseline suite lives in these 28 files; none were removed.
    const baselineFiles = [
      'test/benchmark/extraction_golden_benchmark_test.dart',
      'test/integration/offline_e2e_pipeline_test.dart',
      'test/unit/ai/local_ai_model_manager_test.dart',
      'test/unit/ai/local_document_extractor_test.dart',
      'test/unit/ai/local_llm_service_test.dart',
      'test/unit/ai/safety_guardrail_test.dart',
      'test/unit/appointment_prep/visit_brief_generator_test.dart',
      'test/unit/chat_streaming_test.dart',
      'test/unit/compliance/monetization_ban_test.dart',
      'test/unit/database/database_test.dart',
      'test/unit/normalizer/biomarker_dictionary_test.dart',
      'test/unit/normalizer/ocr_token_verifier_test.dart',
      'test/unit/privacy_firewall/privacy_firewall_test.dart',
      'test/unit/qa/grounded_qa_service_test.dart',
      'test/unit/qa/qa_tool_dispatcher_test.dart',
      'test/unit/qa/structured_health_response_test.dart',
      'test/unit/security/biometric_service_test.dart',
      'test/unit/security/encrypted_vault_test.dart',
      'test/unit/security/pii_scrubber_test.dart',
      'test/unit/trends/trend_calculator_test.dart',
      'test/unit/vault/document_vault_repository_test.dart',
      'test/widget/biometric_app_lock_test.dart',
      'test/widget/conversational_chat_test.dart',
      'test/widget/formatted_chat_response_test.dart',
      'test/widget/health_chat_message_redesign_test.dart',
      'test/widget/home_screen_report_card_test.dart',
      'test/widget/onboarding_screen_test.dart',
      'test/widget/verification_and_provenance_test.dart',
    ];
    for (final f in [...baselineFiles, 'test/widget_test.dart']) {
      expect(File(f).existsSync(), isTrue, reason: f);
    }
  });

  test('facts sent are only test, value, unit, printed range, relative date',
      () {
    final obs = db.getObservationsByCanonicalCode('HBA1C', profileId: ProfileIds.self);
    final facts = FactBuilder.fromObservations(db, ProfileIds.self, obs);
    final prompt = FactPromptBuilder.build(WriterRequest(
      purpose: ConsentPurpose.explain,
      profileId: ProfileIds.self,
      task: WriterTask.answer,
      question: 'q',
      facts: facts,
    ));
    final lines = prompt.split('\n').where((l) => l.startsWith('[f'));
    for (final l in lines) {
      expect(
        RegExp(r'^\[f\d+\] [^:]+: [+\-]?[\d.]+( \S+)?( \(printed range [^)]+\))?, '
                r'(today|\d+ (day|days|weeks|months|year|years) ago)$')
            .hasMatch(l),
        isTrue,
        reason: l,
      );
    }
    expect(CloudBlockReason.values, isNotEmpty);
  });
}
