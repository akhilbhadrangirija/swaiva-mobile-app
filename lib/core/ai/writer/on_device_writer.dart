import 'package:flutter_edge_ai/flutter_edge_ai.dart';
import 'package:flutter_edge_ai_builtin_ai/flutter_edge_ai_builtin_ai.dart';
import 'package:flutter_edge_ai_litertlm/flutter_edge_ai_litertlm.dart';

import '../ai_engine_types.dart';
import '../grounding/fact_prompt_builder.dart';
import 'answer_writer.dart';
import 'gemma_model_file.dart';

/// Loads and runs the on-device model. Faked in tests (native code).
abstract class GemmaRuntime {
  Future<void> load(String modelPath);
  Future<String> generate(String prompt);

  /// Text pieces as the model writes them. Cancelling the subscription
  /// stops generation and closes the session.
  Stream<String> generateStream(String prompt);
  bool get isLoaded;
}

/// Registers the flutter_edge_ai engines once for the whole app.
class EdgeAiRegistry {
  EdgeAiRegistry._();
  static Future<void>? _init;

  static Future<void> ensureInitialized() => _init ??= FlutterEdgeAi.initialize(
    inferenceEngines: const [BuiltInAiEngine(), LiteRtLmEngine()],
  );
}

/// Gemma 4 E2B through flutter_edge_ai + LiteRT-LM.
class LiteRtGemmaRuntime implements GemmaRuntime {
  InferenceModel? _model;

  @override
  bool get isLoaded => _model != null;

  @override
  Future<void> load(String modelPath) async {
    if (_model != null) return;
    await EdgeAiRegistry.ensureInitialized();
    await FlutterEdgeAi.installModel(
      modelType: ModelType.gemma4,
      fileType: ModelFileType.litertlm,
    ).fromFile(modelPath).install();
    _model = await FlutterEdgeAi.getActiveModel(maxTokens: 4096);
  }

  @override
  Future<String> generate(String prompt) async {
    final model = _model;
    if (model == null) throw StateError('Gemma not loaded');
    final session = await model.openSession(
      temperature: 0.2,
      topK: 1,
      maxOutputTokens: 400,
    );
    try {
      await session.addQueryChunk(Message.text(text: prompt, isUser: true));
      return await session.getResponse();
    } finally {
      await session.close();
    }
  }

  @override
  Stream<String> generateStream(String prompt) async* {
    final model = _model;
    if (model == null) throw StateError('Gemma not loaded');
    final session = await model.openSession(
      temperature: 0.2,
      topK: 1,
      maxOutputTokens: 400,
    );
    var finished = false;
    try {
      await session.addQueryChunk(Message.text(text: prompt, isUser: true));
      await for (final piece in session.getResponseAsync()) {
        yield piece;
      }
      finished = true;
    } finally {
      // A cancelled listener (e.g. a sentence failed the checks) must stop
      // native decoding, not just drop the output.
      if (!finished) {
        try {
          await session.stopGeneration();
        } catch (_) {}
      }
      await session.close();
    }
  }
}

/// Writer on flagship phones: the prompt never leaves the phone, so no
/// consent switch or send log applies.
class OnDeviceWriter implements AnswerWriter {
  final GemmaRuntime runtime;
  final GemmaModelFile modelFile;

  OnDeviceWriter({GemmaRuntime? runtime, GemmaModelFile? modelFile})
    : runtime = runtime ?? LiteRtGemmaRuntime(),
      modelFile = modelFile ?? GemmaModelFile();

  @override
  AiPath get path => AiPath.onDevice;

  @override
  AiInferenceEngine get engine => AiInferenceEngine.gemma4LiteRt;

  /// Loads the model; any failure becomes [OnDeviceUnavailable].
  Future<void> ensureLoaded() async {
    if (runtime.isLoaded) return;
    try {
      if (!await modelFile.isVerified()) {
        throw OnDeviceUnavailable('model file missing or not verified');
      }
      await runtime.load((await modelFile.file()).path);
    } on OnDeviceUnavailable {
      rethrow;
    } catch (e) {
      throw OnDeviceUnavailable('load failed: ${e.runtimeType}');
    }
  }

  @override
  Future<String> write(WriterRequest request) async {
    await ensureLoaded();
    try {
      return await runtime.generate(FactPromptBuilder.build(request));
    } catch (e) {
      throw OnDeviceUnavailable('generate failed: ${e.runtimeType}');
    }
  }

  @override
  Stream<String> writeStream(WriterRequest request) async* {
    await ensureLoaded();
    final pieces = runtime.generateStream(FactPromptBuilder.build(request));
    try {
      // `await for`, not `yield*`: errors from a yield*'d stream bypass this
      // catch and would reach the caller unconverted.
      await for (final piece in pieces) {
        yield piece;
      }
    } catch (e) {
      throw OnDeviceUnavailable('generate failed: ${e.runtimeType}');
    }
  }
}
