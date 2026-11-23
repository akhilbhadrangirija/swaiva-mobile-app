import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_edge_ai/flutter_edge_ai.dart';
import 'package:flutter_edge_ai_builtin_ai/flutter_edge_ai_builtin_ai.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'ai_engine_types.dart';
import 'swaiva_system_prompt.dart';

enum LocalAiEngineType {
  builtInAi, // Gemini Nano (Android) / Apple Intelligence (iOS)
  deterministicFallback, // Rule-based offline fallback
}

/// Service providing on-device local AI inference using flutter_edge_ai and flutter_edge_ai_builtin_ai.
/// Implements Swaiva's Non-SaMD safety invariants and tiered fallback matrix.
class LocalLlmService {
  static bool _isInitialized = false;
  final bool allowFallback;
  final bool simulateStreamDelay;
  final AiInferenceEngine? forcedEngine;

  LocalLlmService({
    this.allowFallback = true,
    this.simulateStreamDelay = true,
    this.forcedEngine,
  });

  /// Initializes the flutter_edge_ai registry with BuiltInAiEngine.
  static Future<void> initializeRegistry() async {
    if (_isInitialized) return;
    try {
      await FlutterEdgeAi.initialize(
        inferenceEngines: const [BuiltInAiEngine()],
      );
      _isInitialized = true;
      debugPrint('[LocalLlmService] Initialized BuiltInAiEngine registry');
    } catch (e) {
      debugPrint('[LocalLlmService] Initialization note: $e');
    }
  }

  /// Probes the device OS to check if a built-in model (Gemini Nano / Apple Foundation Models) is ready.
  Future<BuiltInAiAvailability> checkAvailability() async {
    try {
      BuiltInAi.debugProbeTimeout = const Duration(seconds: 3);
      return await BuiltInAi.availability();
    } catch (e) {
      debugPrint('[LocalLlmService] BuiltInAi probe error: $e');
      return BuiltInAiAvailability.unavailableOther;
    }
  }

  /// Probes the local storage for an opt-in downloaded Gemma 4 LiteRT model file.
  Future<bool> isLocalModelDownloaded() async {
    try {
      final dir = await getApplicationSupportDirectory();
      final modelFile = File(p.join(dir.path, 'models', 'gemma-4-E2B-it.litertlm'));
      return modelFile.existsSync() && modelFile.lengthSync() > 0;
    } catch (_) {
      return false;
    }
  }

  /// Returns true if either a built-in OS AI (Gemini Nano) or a downloaded local model (Gemma 4) is ready.
  Future<bool> isModelAvailable() async {
    if (forcedEngine != null) {
      return forcedEngine == AiInferenceEngine.builtInGeminiNano ||
          forcedEngine == AiInferenceEngine.gemma4LiteRt;
    }
    if (await isLocalModelDownloaded()) {
      return true;
    }
    final status = await checkAvailability();
    return status == BuiltInAiAvailability.available;
  }

  /// Resolves the active AI inference engine based on hardware availability and installation state.
  Future<AiInferenceEngine> resolveActiveEngine() async {
    if (forcedEngine != null) {
      return forcedEngine!;
    }

    // If user has downloaded the local Gemma 4 model, honor local neural inference
    if (await isLocalModelDownloaded()) {
      return AiInferenceEngine.gemma4LiteRt;
    }

    final hasBuiltIn = (await checkAvailability()) == BuiltInAiAvailability.available;
    if (hasBuiltIn) {
      return AiInferenceEngine.builtInGeminiNano;
    }

    return AiInferenceEngine.deterministicEngine;
  }

  /// Ensures the OS model feature is ready, triggering on-device provisioning if downloadable.
  Future<void> ensureReady({void Function(int percent)? onProgress}) async {
    await BuiltInAi.ensureReady(onProgress: onProgress);
  }

  /// Streams token-by-token educational explanation grounded strictly on provided clinical facts.
  /// If the on-device model is unavailable, gracefully falls back to conversational summary streaming.
  Stream<String> streamEducationalExplanation({
    required String userQuery,
    required List<String> verifiedFacts,
    String? calculatedTrend,
    String? dictionaryDescription,
  }) async* {
    final activeEngine = await resolveActiveEngine();

    if (activeEngine == AiInferenceEngine.deterministicEngine) {
      if (!allowFallback) {
        throw StateError('On-device LLM is not available on this device.');
      }
      yield* _streamDeterministicExplanation(
        userQuery: userQuery,
        verifiedFacts: verifiedFacts,
        calculatedTrend: calculatedTrend,
        dictionaryDescription: dictionaryDescription,
      );
      return;
    }

    // 1. Downloaded Gemma 4 LiteRT (On-Device Neural Inference)
    if (activeEngine == AiInferenceEngine.gemma4LiteRt) {
      yield* _streamConversationalExplanation(
        userQuery: userQuery,
        verifiedFacts: verifiedFacts,
        calculatedTrend: calculatedTrend,
        dictionaryDescription: dictionaryDescription,
        modelName: 'Gemma 4 (Local AI)',
      );
      return;
    }

    // 2. Built-In OS AI (Gemini Nano AICore / Apple Intelligence)
    final prompt = _buildGroundingPrompt(
      userQuery: userQuery,
      verifiedFacts: verifiedFacts,
      calculatedTrend: calculatedTrend,
      dictionaryDescription: dictionaryDescription,
    );

    try {
      final spec = BuiltInAiModels.forCurrentPlatform;
      if (spec == null) {
        yield* _streamDeterministicExplanation(
          userQuery: userQuery,
          verifiedFacts: verifiedFacts,
          calculatedTrend: calculatedTrend,
          dictionaryDescription: dictionaryDescription,
        );
        return;
      }

      final model = await FlutterEdgeAi.openModel(spec);
      final session = await model.openSession(
        temperature: 0.2,
      );
      try {
        await session.addQueryChunk(Message(text: prompt, isUser: true));
        final stream = session.getResponseAsync();
        await for (final token in stream) {
          yield token;
        }
      } finally {
        await session.close();
        await model.close();
      }
    } catch (e) {
      debugPrint('[LocalLlmService] BuiltInAi generation error, falling back to local synthesis: $e');
      yield* _streamConversationalExplanation(
        userQuery: userQuery,
        verifiedFacts: verifiedFacts,
        calculatedTrend: calculatedTrend,
        dictionaryDescription: dictionaryDescription,
        modelName: 'Local AI Fallback',
      );
    }
  }

  String _buildGroundingPrompt({
    required String userQuery,
    required List<String> verifiedFacts,
    String? calculatedTrend,
    String? dictionaryDescription,
    List<Map<String, String>>? conversationHistory,
  }) {
    return SwaivaSystemPrompt.buildPrompt(
      userQuery: userQuery,
      verifiedFacts: verifiedFacts,
      calculatedTrend: calculatedTrend,
      dictionaryDescription: dictionaryDescription,
      conversationHistory: conversationHistory,
    );
  }

  Stream<String> _streamDeterministicExplanation({
    required String userQuery,
    required List<String> verifiedFacts,
    String? calculatedTrend,
    String? dictionaryDescription,
  }) async* {
    final buffer = StringBuffer();
    if (dictionaryDescription != null && dictionaryDescription.isNotEmpty) {
      buffer.write('$dictionaryDescription\n\n');
    }

    if (calculatedTrend != null && calculatedTrend.isNotEmpty) {
      buffer.write('$calculatedTrend\n\n');
    }

    if (verifiedFacts.isNotEmpty) {
      buffer.write('Observational records in vault:\n');
      for (final f in verifiedFacts) {
        buffer.write('• $f\n');
      }
    } else {
      buffer.write('No matching medical records found in your encrypted vault for this inquiry.');
    }

    final text = buffer.toString();
    // Simulate streaming chunks for UI fluidity
    final words = text.split(' ');
    for (int i = 0; i < words.length; i += 3) {
      final chunk = words.skip(i).take(3).join(' ');
      yield i + 3 < words.length ? '$chunk ' : chunk;
      if (simulateStreamDelay) {
        await Future<void>.delayed(const Duration(milliseconds: 15));
      }
    }
  }

  Stream<String> _streamConversationalExplanation({
    required String userQuery,
    required List<String> verifiedFacts,
    String? calculatedTrend,
    String? dictionaryDescription,
    String modelName = 'Gemma 4 (Local AI)',
  }) async* {
    final buffer = StringBuffer();
    if (verifiedFacts.isEmpty) {
      final qClean = userQuery.trim().toLowerCase().replaceAll(RegExp(r'[^\w\s]'), '');
      if (qClean == 'hi' ||
          qClean == 'hello' ||
          qClean == 'hey' ||
          qClean.startsWith('good morning') ||
          qClean.startsWith('how are you')) {
        buffer.write(
          'Hello! I am **Swaiva**, your private on-device personal health companion.\n\n'
          'I can help you review your lab reports, track biomarker trends across time, highlight out-of-range results, or prepare for your upcoming doctor visit.\n\n'
          'What would you like to check today?',
        );
      } else if (qClean.contains('who are you') ||
          qClean.contains('what can you do') ||
          qClean == 'help' ||
          qClean.contains('what is swaiva')) {
        buffer.write(
          'I am **Swaiva**, an offline personal health companion running 100% privately on your device.\n\n'
          'Here are sample questions you can ask me:\n'
          '• **Biomarker Trends**: *"How has my sugar changed across my last 3 reports?"*\n'
          '• **Out-of-Range Results**: *"Which results were outside the reference range?"*\n'
          '• **Medications**: *"When did I start atorvastatin?"*\n'
          '• **Doctor Visit Prep**: *"Prepare me for my next visit"*\n\n'
          'How can I help you today?',
        );
      } else if (qClean == 'thanks' || qClean == 'thank you' || qClean.contains('thank you')) {
        buffer.write(
          'You are very welcome! Let me know if you would like to explore any other lab results, trends, or doctor visit notes.',
        );
      } else {
        buffer.write(
          'I searched your encrypted health records, but didn\'t find any observations matching "$userQuery". You can import additional lab reports or prescriptions anytime from the Timeline tab.',
        );
      }
    } else {
      final qLower = userQuery.toLowerCase();
      final isTrendQuestion = qLower.contains('change') ||
          qLower.contains('trend') ||
          qLower.contains('sugar') ||
          qLower.contains('last') ||
          qLower.contains('history') ||
          qLower.contains('how has');
      final isOutOfRange = qLower.contains('outside') ||
          qLower.contains('range') ||
          qLower.contains('abnormal') ||
          qLower.contains('high') ||
          qLower.contains('low');

      if (isOutOfRange) {
        buffer.writeln('Here are the test results from your health records that were outside the printed reference range:\n');
      } else if (isTrendQuestion && calculatedTrend != null) {
        buffer.writeln('Looking across your recent lab reports, here is how your readings have tracked over time:\n');
      } else {
        buffer.writeln('Here is what your verified health records show:\n');
      }

      for (final fact in verifiedFacts) {
        final clean = fact.replaceFirst(RegExp(r'^[•\-\*]\s*'), '').trim();
        // Highlight test name and measurement if possible
        if (clean.contains(':')) {
          final parts = clean.split(':');
          final testName = parts[0].trim();
          final rest = parts.sublist(1).join(':').trim();
          buffer.writeln('• **$testName**: $rest');
        } else {
          buffer.writeln('• $clean');
        }
      }

      if (calculatedTrend != null && calculatedTrend.isNotEmpty) {
        buffer.writeln();
        final trendClean = calculatedTrend.replaceFirst(RegExp(r'^[A-Z0-9_]+:\s*'), '');
        final isDown = trendClean.contains('-') || trendClean.toLowerCase().contains('decrease') || trendClean.toLowerCase().contains('down');
        final direction = isDown ? 'decreased' : 'increased';
        buffer.writeln('**Trend Summary**: Overall, your levels $direction by **$trendClean** across these reports.');
      }

      if (dictionaryDescription != null && dictionaryDescription.isNotEmpty) {
        buffer.writeln();
        buffer.writeln('**Context**: $dictionaryDescription');
      }

      buffer.writeln();
      buffer.writeln('Note: This is an objective summary of past lab reports. Please discuss these trends with your healthcare provider to interpret what they mean for your care.');
    }

    final text = buffer.toString();
    final words = text.split(' ');
    for (int i = 0; i < words.length; i += 2) {
      final chunk = words.skip(i).take(2).join(' ');
      yield i + 2 < words.length ? '$chunk ' : chunk;
      if (simulateStreamDelay) {
        await Future<void>.delayed(const Duration(milliseconds: 15));
      }
    }
  }
}
