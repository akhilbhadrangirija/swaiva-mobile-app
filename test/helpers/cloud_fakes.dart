import 'dart:async';

import 'package:swaiva_app/core/ai/grounding/fact.dart';
import 'package:swaiva_app/core/ai/writer/device_check.dart';
import 'package:swaiva_app/core/ai/writer/on_device_writer.dart';
import 'package:swaiva_app/core/cloud/cloud_config.dart';
import 'package:swaiva_app/core/cloud/cloud_gateway.dart';
import 'package:swaiva_app/core/database/app_database.dart';
import 'package:swaiva_app/core/firebase/firebase_bootstrap.dart';
import 'package:swaiva_app/features/consent/data/consent_repository.dart';

/// Records every prompt that would have been sent to Gemini.
class FakeGeminiClient implements GeminiClient {
  final List<String> prompts = [];
  final List<String> models = [];
  final List<Map<String, Object?>?> schemas = [];
  String Function(String prompt) reply;
  Completer<void>? gate;
  Object? error;

  FakeGeminiClient({String Function(String)? reply})
    : reply = reply ?? ((_) => 'Your fasting glucose was 110 mg/dL [f1].');

  @override
  String get provider => 'google';

  @override
  Future<String> generate({
    required String model,
    required String prompt,
    Map<String, Object?>? jsonSchema,
  }) async {
    prompts.add(prompt);
    models.add(model);
    schemas.add(jsonSchema);
    if (gate != null) await gate!.future;
    if (error != null) throw error!;
    return reply(prompt);
  }

  /// The same reply as [generate], in small pieces (like Gemini streaming).
  /// If [streamError] is set, it is thrown after the first piece.
  Object? streamError;

  @override
  Stream<String> generateStream({
    required String model,
    required String prompt,
  }) async* {
    final text = await generate(model: model, prompt: prompt);
    var first = true;
    for (final piece in splitIntoPieces(text)) {
      yield piece;
      if (first && streamError != null) throw streamError!;
      first = false;
    }
  }
}

/// Splits text into 5-character pieces, so sentences and numbers are cut
/// mid-way, as real token streams do.
List<String> splitIntoPieces(String text, {int size = 5}) => [
  for (var i = 0; i < text.length; i += size)
    text.substring(i, i + size > text.length ? text.length : i + size),
];

class FakeGemmaRuntime implements GemmaRuntime {
  final List<String> prompts = [];
  bool failLoad;
  bool failGenerate;
  bool _loaded = false;
  String reply;

  FakeGemmaRuntime({
    this.failLoad = false,
    this.failGenerate = false,
    this.reply = 'Your fasting glucose was 110 mg/dL [f1].',
  });

  @override
  bool get isLoaded => _loaded;

  @override
  Future<void> load(String modelPath) async {
    if (failLoad) throw StateError('native load failed');
    _loaded = true;
  }

  @override
  Future<String> generate(String prompt) async {
    prompts.add(prompt);
    if (failGenerate) throw StateError('native generate failed');
    return reply;
  }

  /// Pieces handed out so far; a cancelled stream stops growing this.
  int piecesSent = 0;

  @override
  Stream<String> generateStream(String prompt) async* {
    prompts.add(prompt);
    if (failGenerate) throw StateError('native generate failed');
    for (final piece in splitIntoPieces(reply)) {
      piecesSent++;
      yield piece;
    }
  }
}

class FakeDeviceSpecSource implements DeviceSpecSource {
  final DeviceSpec spec;
  FakeDeviceSpecSource(this.spec);
  @override
  Future<DeviceSpec> read() async => spec;
}

const flagshipSpec = DeviceSpec(
  isAndroid: true,
  sdkInt: 35,
  supportedAbis: ['arm64-v8a', 'armeabi-v7a'],
  ramMb: 11800,
);
const everydaySpec = DeviceSpec(
  isAndroid: true,
  sdkInt: 33,
  supportedAbis: ['arm64-v8a', 'armeabi-v7a'],
  ramMb: 3900,
);

const readyCloud = FirebaseBootstrapResult(CloudAvailability.ready);

CloudGateway makeGateway(
  AppDatabase db,
  ConsentRepository consents,
  FakeGeminiClient client, {
  FirebaseBootstrapResult availability = readyCloud,
  CloudConfig config = CloudConfig.defaults,
  DateTime? now,
}) => CloudGateway(
  db: db,
  consents: consents,
  availability: availability,
  config: StaticCloudConfigSource(config),
  client: client,
  now: () => now ?? DateTime(2026, 11, 23, 10),
);

/// Fictional facts (spec demo series for the parent: 95, 104, 110).
List<Fact> glucoseFacts({DateTime? now}) {
  final n = now ?? DateTime(2026, 11, 23, 10);
  return [
    Fact(
      id: 'f1',
      testName: 'Fasting glucose',
      valueText: '110',
      unit: 'mg/dL',
      rangeText: '70-100',
      observedAt: n.subtract(const Duration(days: 92)),
      reportId: 'b1c2d3e4-0000-4000-8000-000000000001',
      reportTitle: 'Fictional Diagnostics Sugar Panel',
      labName: 'Fictional Diagnostics',
    ),
    Fact(
      id: 'f2',
      testName: 'Fasting glucose',
      valueText: '104',
      unit: 'mg/dL',
      rangeText: '70-100',
      observedAt: n.subtract(const Duration(days: 200)),
      reportId: 'b1c2d3e4-0000-4000-8000-000000000002',
      reportTitle: 'Fictional Diagnostics Sugar Panel',
      labName: 'Fictional Diagnostics',
    ),
  ];
}
