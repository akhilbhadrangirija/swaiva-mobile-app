import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:swaiva_app/core/ai/ai_engine_types.dart';
import 'package:swaiva_app/core/firebase/firebase_bootstrap.dart';
import 'package:swaiva_app/core/ai/grounding/fact_prompt_builder.dart';
import 'package:swaiva_app/core/ai/writer/answer_writer.dart';
import 'package:swaiva_app/core/ai/writer/cloud_writer.dart';
import 'package:swaiva_app/core/ai/writer/device_check.dart';
import 'package:swaiva_app/core/ai/writer/gemma_model_file.dart';
import 'package:swaiva_app/core/ai/writer/on_device_writer.dart';
import 'package:swaiva_app/core/ai/writer/writer_preference.dart';
import 'package:swaiva_app/core/ai/writer/writer_selector.dart';
import 'package:swaiva_app/core/cloud/cloud_gateway.dart';
import 'package:swaiva_app/core/database/app_database.dart';
import 'package:swaiva_app/core/database/models/consent_record.dart';
import 'package:swaiva_app/features/consent/data/consent_repository.dart';

import '../../helpers/cloud_fakes.dart';

/// Model file that reports verified without a 2.5 GB file on disk.
class _VerifiedModel extends GemmaModelFile {
  final bool verified;
  _VerifiedModel(this.verified)
    : super(baseDir: () async => Directory.systemTemp);
  @override
  Future<bool> isVerified() async => verified;
}

void main() {
  late AppDatabase db;
  late ConsentRepository consents;
  late FakeGeminiClient gemini;
  late CloudWriter cloud;

  final request = WriterRequest(
    purpose: ConsentPurpose.explain,
    profileId: 1,
    task: WriterTask.answer,
    question: 'Has my fasting glucose changed?',
    facts: glucoseFacts(),
  );

  setUp(() {
    db = AppDatabase.openInMemory();
    consents = ConsentRepository(db)
      ..grant(1, ConsentPurpose.explain);
    gemini = FakeGeminiClient();
    cloud = CloudWriter(makeGateway(db, consents, gemini));
  });
  tearDown(() => db.dispose());

  WriterSelector selector(
    DeviceSpec spec, {
    FakeGemmaRuntime? runtime,
    bool modelVerified = true,
    String override = 'auto',
    WriterPreference preference = WriterPreference.auto,
  }) => WriterSelector(
    device: FakeDeviceSpecSource(spec),
    onDevice: OnDeviceWriter(
      runtime: runtime ?? FakeGemmaRuntime(),
      modelFile: _VerifiedModel(modelVerified),
    ),
    cloud: cloud,
    override: override,
    preference: () => preference,
  );

  group('DeviceCheck (O3)', () {
    test('flagship needs Android 11+, arm64 and an 8 GB-class phone', () {
      expect(DeviceCheck.isFlagship(flagshipSpec), isTrue);
      expect(DeviceCheck.isFlagship(everydaySpec), isFalse, reason: 'RAM');
      expect(
        DeviceCheck.isFlagship(const DeviceSpec(
            isAndroid: true, sdkInt: 29, supportedAbis: ['arm64-v8a'], ramMb: 12000)),
        isFalse,
        reason: 'Android 10',
      );
      expect(
        DeviceCheck.isFlagship(const DeviceSpec(
            isAndroid: true, sdkInt: 34, supportedAbis: ['armeabi-v7a'], ramMb: 12000)),
        isFalse,
        reason: '32-bit only',
      );
      expect(
        DeviceCheck.isFlagship(const DeviceSpec(
            isAndroid: true, sdkInt: 34, supportedAbis: ['arm64-v8a'], ramMb: 7400)),
        isTrue,
        reason: '8 GB phone reports ~7.4 GB usable',
      );
      expect(DeviceCheck.isFlagship(DeviceSpec.unknown), isFalse);
    });
  });

  group('WriterSelector', () {
    test('flagship + verified model -> Gemma, nothing sent to the cloud',
        () async {
      final rt = FakeGemmaRuntime();
      final out = await selector(flagshipSpec, runtime: rt).write(request);
      expect(out.writer.path, AiPath.onDevice);
      expect(out.fellBack, isFalse);
      expect(rt.prompts, hasLength(1));
      expect(gemini.prompts, isEmpty);
      expect(db.getSendLog(profileId: 1), isEmpty);
    });

    test('everyday phone -> Gemini', () async {
      final out = await selector(everydaySpec).write(request);
      expect(out.writer.path, AiPath.cloud);
      expect(gemini.prompts, hasLength(1));
      expect(db.getSendLog(profileId: 1), hasLength(1));
    });

    test('flagship without a verified model file -> cloud', () async {
      final out = await selector(flagshipSpec, modelVerified: false)
          .write(request);
      expect(out.writer.path, AiPath.cloud);
      expect(out.fellBack, isTrue);
    });

    test('model fails to load -> falls back to cloud for the session',
        () async {
      final rt = FakeGemmaRuntime(failLoad: true);
      final s = selector(flagshipSpec, runtime: rt);
      final out = await s.write(request);
      expect(out.writer.path, AiPath.cloud);
      expect(out.fellBack, isTrue);
      expect(s.onDeviceFailed, isTrue);
      expect((await s.select()).path, AiPath.cloud);
    });

    test('model fails while generating -> cloud answers instead', () async {
      final rt = FakeGemmaRuntime(failGenerate: true);
      final out = await selector(flagshipSpec, runtime: rt).write(request);
      expect(out.writer.path, AiPath.cloud);
      expect(out.fellBack, isTrue);
      expect(gemini.prompts, hasLength(1));
    });

    test('fallback still respects consent: switch off -> no call', () async {
      consents.revoke(1, ConsentPurpose.explain);
      final rt = FakeGemmaRuntime(failLoad: true);
      await expectLater(selector(flagshipSpec, runtime: rt).write(request),
          throwsA(isA<CloudCallBlocked>()));
      expect(gemini.prompts, isEmpty);
    });

    test('override=cloud forces Gemini on a flagship', () async {
      final out = await selector(flagshipSpec, override: 'cloud')
          .write(request);
      expect(out.writer.path, AiPath.cloud);
    });

    test('Privacy Center choice Gemini -> cloud on a flagship', () async {
      final rt = FakeGemmaRuntime();
      final out = await selector(flagshipSpec,
              runtime: rt, preference: WriterPreference.cloud)
          .write(request);
      expect(out.writer.path, AiPath.cloud);
      expect(rt.prompts, isEmpty);
      expect(gemini.prompts, hasLength(1));
    });

    test('Privacy Center choice Gemma -> on device even on an everyday phone',
        () async {
      final rt = FakeGemmaRuntime();
      final out = await selector(everydaySpec,
              runtime: rt, preference: WriterPreference.onDevice)
          .write(request);
      expect(out.writer.path, AiPath.onDevice);
      expect(gemini.prompts, isEmpty);
    });

    test('Gemini chosen but consent off -> Gemma writes, nothing sent',
        () async {
      consents.revoke(1, ConsentPurpose.explain);
      final rt = FakeGemmaRuntime();
      final out = await selector(flagshipSpec,
              runtime: rt, preference: WriterPreference.cloud)
          .write(request);
      expect(out.writer.path, AiPath.onDevice);
      expect(out.fellBack, isTrue);
      expect(gemini.prompts, isEmpty);
    });

    test('Gemini chosen, consent off, no Gemma -> blocked (template)',
        () async {
      consents.revoke(1, ConsentPurpose.explain);
      await expectLater(
          selector(everydaySpec, preference: WriterPreference.cloud)
              .write(request),
          throwsA(isA<CloudCallBlocked>()));
      expect(gemini.prompts, isEmpty);
    });

    test('override=cloud wins over the Privacy Center choice', () async {
      consents.revoke(1, ConsentPurpose.explain);
      final rt = FakeGemmaRuntime();
      await expectLater(
          selector(flagshipSpec,
                  runtime: rt,
                  override: 'cloud',
                  preference: WriterPreference.onDevice)
              .write(request),
          throwsA(isA<CloudCallBlocked>()));
      expect(rt.prompts, isEmpty, reason: 'the override tests the cloud path');
    });

    test('header engine follows the choice, not the last reply', () async {
      expect(await selector(flagshipSpec).expectedEngine(),
          AiInferenceEngine.gemma4LiteRt);
      expect(
          await selector(flagshipSpec, preference: WriterPreference.cloud)
              .expectedEngine(),
          AiInferenceEngine.cloudRelayGeminiFlash);
      expect(await selector(everydaySpec).expectedEngine(),
          AiInferenceEngine.cloudRelayGeminiFlash);
      expect(
          await selector(everydaySpec, preference: WriterPreference.onDevice)
              .expectedEngine(),
          AiInferenceEngine.gemma4LiteRt);
    });

    test('header engine: no model and no cloud -> template', () async {
      final s = WriterSelector(
        device: FakeDeviceSpecSource(flagshipSpec),
        onDevice: OnDeviceWriter(
          runtime: FakeGemmaRuntime(),
          modelFile: _VerifiedModel(false),
        ),
        cloud: CloudWriter(makeGateway(db, consents, gemini,
            availability: const FirebaseBootstrapResult(
                CloudAvailability.notConfigured))),
        override: 'auto',
      );
      expect(await s.expectedEngine(), AiInferenceEngine.deterministicEngine);
    });

    test('the choice is stored on the phone and read back', () {
      final store = WriterPreferenceStore(db);
      expect(store.read(), WriterPreference.auto);
      store.save(WriterPreference.cloud);
      expect(WriterPreferenceStore(db).read(), WriterPreference.cloud);
      db.setSetting(WriterPreferenceStore.key, 'unknown');
      expect(store.read(), WriterPreference.auto);
    });

    test('both writers receive the same shared prompt', () async {
      final rt = FakeGemmaRuntime();
      await selector(flagshipSpec, runtime: rt).write(request);
      await selector(everydaySpec).write(request);
      // Question has no identifiers, so de-identification leaves it as is.
      expect(rt.prompts.single, gemini.prompts.single);
    });
  });

  group('GemmaModelFile', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('gemma_'));
    tearDown(() => dir.deleteSync(recursive: true));

    test('verify() writes a marker on a matching hash, deletes on mismatch',
        () async {
      final m = GemmaModelFile(baseDir: () async => dir);
      final f = await m.file();
      f.parent.createSync(recursive: true);
      f.writeAsStringSync('weights');
      // sha256("weights")
      const good =
          '3c9e3e2e0e61b9b4d12a1a1ba2f8b8f5b5b2d3dd3a5e3e2e0e61b9b4d12a1a1b';
      expect(await m.verify(expected: good), isFalse);
      expect(f.existsSync(), isFalse, reason: 'mismatched file removed');

      f.writeAsStringSync('weights');
      final real = await _sha256(f);
      expect(await m.verify(expected: real), isTrue);
      expect(File('${f.path}.sha256ok').readAsStringSync(), contains(real));
      // Size differs from the real model, so it is still not "verified".
      expect(await m.isVerified(), isFalse);
    });
  });
}

Future<String> _sha256(File f) async {
  final p = await Process.run('shasum', ['-a', '256', f.path]);
  return (p.stdout as String).split(' ').first;
}
