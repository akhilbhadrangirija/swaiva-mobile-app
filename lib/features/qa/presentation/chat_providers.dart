import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/ai/ai_engine_types.dart';
import '../../../core/ai/local_llm_service.dart';
import '../../../core/ai/writer/writer_providers.dart';
import '../../../core/database/app_database.dart';
import '../../../core/database/models/chat_message_entry.dart';
import '../../../core/normalizer/biomarker_dictionary.dart';
import '../../profiles/presentation/active_profile_provider.dart';
import '../../vault/presentation/vault_providers.dart';
import '../domain/grounded_qa_service.dart';

class ChatState {
  final List<ChatMessageEntry> messages;
  final bool isThinking;
  final bool isStreaming;
  final AiInferenceEngine activeEngine;
  final String? activeSessionId;

  const ChatState({
    required this.messages,
    this.isThinking = false,
    this.isStreaming = false,
    this.activeEngine = AiInferenceEngine.deterministicEngine,
    this.activeSessionId = 'default_session',
  });

  ChatState copyWith({
    List<ChatMessageEntry>? messages,
    bool? isThinking,
    bool? isStreaming,
    AiInferenceEngine? activeEngine,
    String? activeSessionId,
  }) {
    return ChatState(
      messages: messages ?? this.messages,
      isThinking: isThinking ?? this.isThinking,
      isStreaming: isStreaming ?? this.isStreaming,
      activeEngine: activeEngine ?? this.activeEngine,
      activeSessionId: activeSessionId ?? this.activeSessionId,
    );
  }
}

final localLlmServiceProvider = Provider<LocalLlmService>((ref) {
  return LocalLlmService(simulateStreamDelay: true);
});

final activeAiEngineProvider = FutureProvider<AiInferenceEngine>((ref) async {
  final llm = ref.watch(localLlmServiceProvider);
  return await llm.resolveActiveEngine();
});

final groundedQaServiceProvider = Provider<GroundedQaService>((ref) {
  final db = ref.watch(databaseProvider);
  final dictAsync = ref.watch(biomarkerDictionaryProvider);
  final dict = dictAsync.value ?? BiomarkerDictionary(const []);
  final llm = ref.watch(localLlmServiceProvider);
  final profileId = ref.watch(activeProfileIdProvider);
  return GroundedQaService(
    db: db,
    dictionary: dict,
    profileId: profileId,
    answerer: ref.watch(groundedAnswererProvider),
    general: ref.watch(generalAnswererProvider),
    localLlmService: llm,
  );
});

class ChatNotifier extends StateNotifier<ChatState> {
  final AppDatabase _db;
  final Ref _ref;
  final Uuid _uuid;

  /// The chat history and answers of this notifier belong to this profile.
  final int profileId;

  ChatNotifier(this._db, this._ref, {required this.profileId, Uuid? uuid})
    : _uuid = uuid ?? const Uuid(),
      super(
        ChatState(
          messages: _db.getChatMessages(
            profileId: profileId,
            sessionId: 'default_session',
          ),
        ),
      ) {
    _initEngine();
  }

  Future<void> _initEngine() => refreshEngine();

  /// The header shows who is set to write the next answer (Privacy Center
  /// choice, model file, cloud), not the engine of the last reply.
  Future<void> refreshEngine() async {
    final activeEngine = await _expectedEngine();
    if (!mounted) return;
    state = state.copyWith(activeEngine: activeEngine);
  }

  Future<AiInferenceEngine> _expectedEngine() async {
    final forced = _ref.read(localLlmServiceProvider).forcedEngine;
    if (forced != null) return forced;
    try {
      return await _ref.read(writerSelectorProvider).expectedEngine();
    } catch (_) {
      return AiInferenceEngine.deterministicEngine;
    }
  }

  Future<void> sendMessage(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return;

    final now = DateTime.now().millisecondsSinceEpoch;
    final userMsg = ChatMessageEntry(
      id: _uuid.v4(),
      sessionId: state.activeSessionId ?? 'default_session',
      role: 'user',
      content: trimmed,
      createdAt: now,
    );

    // Capture current history before adding the new user message
    final previousHistory = List<ChatMessageEntry>.from(state.messages);

    // Persist and show user message
    _db.insertChatMessage(userMsg, profileId: profileId);
    state = state.copyWith(
      messages: [...state.messages, userMsg],
      isThinking: true,
    );

    final engineAtStart = state.activeEngine;
    final stopwatch = Stopwatch()..start();
    try {
      final qaService = _ref.read(groundedQaServiceProvider);
      if (qaService.profileId != profileId) {
        // The active profile changed after this chat was opened; never answer
        // one profile's question from the other's records.
        throw StateError('Active profile changed during the request');
      }
      final stream = qaService.streamQuestionResponse(
        trimmed,
        history: previousHistory,
      );

      final assistantId = _uuid.v4();
      bool hasEmittedFirst = false;
      ChatMessageEntry? liveAssistantMsg;

      await for (final event in stream) {
        // The screen (and this notifier) can go away while the writer is
        // still working, e.g. on leaving Ask or switching profile. The reply
        // is still saved below, but state is no longer touched.
        if (!mounted) {
          liveAssistantMsg = _assistantMessage(
            assistantId,
            userMsg.sessionId,
            event,
            stopwatch.elapsedMilliseconds,
          );
          continue;
        }
        ChatTrendSummary? trendSummary;
        if (event.calculatedTrend != null) {
          trendSummary = ChatTrendSummary.fromBiomarkerTrend(
            event.calculatedTrend!,
          );
        }

        liveAssistantMsg = ChatMessageEntry(
          id: assistantId,
          sessionId: state.activeSessionId ?? 'default_session',
          role: 'assistant',
          content: event.accumulatedText,
          engine: event.engineUsed,
          citations: event.sourceFacts,
          trend: trendSummary,
          createdAt: DateTime.now().millisecondsSinceEpoch,
          latencyMs: stopwatch.elapsedMilliseconds,
          isDeflected: event.isDeflected,
        );

        if (!hasEmittedFirst) {
          hasEmittedFirst = true;
          state = state.copyWith(
            messages: [...state.messages, liveAssistantMsg],
            isThinking: false,
            isStreaming: !event.isDone,
          );
        } else {
          final updatedList = List<ChatMessageEntry>.from(state.messages);
          if (updatedList.isNotEmpty && updatedList.last.id == assistantId) {
            updatedList[updatedList.length - 1] = liveAssistantMsg;
          } else {
            updatedList.add(liveAssistantMsg);
          }
          state = state.copyWith(
            messages: updatedList,
            isThinking: false,
            isStreaming: !event.isDone,
          );
        }
      }

      stopwatch.stop();

      if (liveAssistantMsg != null) {
        final finalMsg = liveAssistantMsg.copyWith(
          latencyMs: stopwatch.elapsedMilliseconds,
        );
        _db.insertChatMessage(finalMsg, profileId: profileId);
        if (!mounted) return;
        final updatedList = List<ChatMessageEntry>.from(state.messages);
        if (updatedList.isNotEmpty && updatedList.last.id == assistantId) {
          updatedList[updatedList.length - 1] = finalMsg;
        }
        state = state.copyWith(
          messages: updatedList,
          isStreaming: false,
          isThinking: false,
        );
      }
    } catch (e) {
      stopwatch.stop();
      final errorMsg = ChatMessageEntry(
        id: _uuid.v4(),
        sessionId: userMsg.sessionId,
        role: 'assistant',
        content: 'Unable to process query at this time. Please try again.',
        engine: engineAtStart,
        createdAt: DateTime.now().millisecondsSinceEpoch,
        latencyMs: stopwatch.elapsedMilliseconds,
      );

      _db.insertChatMessage(errorMsg, profileId: profileId);
      if (!mounted) return;
      state = state.copyWith(
        messages: [...state.messages, errorMsg],
        isThinking: false,
        isStreaming: false,
      );
    }
  }

  ChatMessageEntry _assistantMessage(
    String id,
    String sessionId,
    GroundedQaStreamEvent event,
    int latencyMs,
  ) => ChatMessageEntry(
    id: id,
    sessionId: sessionId,
    role: 'assistant',
    content: event.accumulatedText,
    engine: event.engineUsed,
    citations: event.sourceFacts,
    trend: event.calculatedTrend == null
        ? null
        : ChatTrendSummary.fromBiomarkerTrend(event.calculatedTrend!),
    createdAt: DateTime.now().millisecondsSinceEpoch,
    latencyMs: latencyMs,
    isDeflected: event.isDeflected,
  );

  void clearHistory() {
    final sessionId = state.activeSessionId ?? 'default_session';
    _db.clearChatMessages(profileId: profileId, sessionId: sessionId);
    state = state.copyWith(messages: []);
  }

  void addMessage(ChatMessageEntry msg) {
    _db.insertChatMessage(msg, profileId: profileId);
    state = state.copyWith(messages: [...state.messages, msg]);
  }
}

final chatNotifierProvider = StateNotifierProvider<ChatNotifier, ChatState>((
  ref,
) {
  final db = ref.watch(databaseProvider);
  final profileId = ref.watch(activeProfileIdProvider);
  final notifier = ChatNotifier(db, ref, profileId: profileId);
  ref.listen(writerPreferenceProvider, (_, _) => notifier.refreshEngine());
  return notifier;
});
