import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swaiva_app/app/theme/app_theme.dart';
import 'package:swaiva_app/core/ai/ai_engine_types.dart';
import 'package:swaiva_app/core/ai/local_llm_service.dart';
import 'package:swaiva_app/core/database/app_database.dart';
import 'package:swaiva_app/core/database/models/chat_message_entry.dart';
import 'package:swaiva_app/core/normalizer/biomarker_dictionary.dart';
import 'package:swaiva_app/core/security/encrypted_vault.dart';
import 'package:swaiva_app/core/security/keystore_provider.dart';
import 'package:swaiva_app/features/qa/domain/grounded_qa_service.dart';
import 'package:swaiva_app/features/qa/presentation/chat_providers.dart';
import 'package:swaiva_app/features/qa/presentation/widgets/health_chat_message.dart';
import 'package:swaiva_app/features/vault/data/document_vault_repository.dart';
import 'package:swaiva_app/features/vault/presentation/vault_providers.dart';

void main() {
  group('Streaming Chat Unit & Widget Tests', () {
    late AppDatabase testDb;
    late BiomarkerDictionary dictionary;

    setUp(() {
      testDb = AppDatabase.openInMemory();
      dictionary = BiomarkerDictionary([
        BiomarkerDefinition(
          code: 'HBA1C',
          name: 'HbA1c Glycated Hemoglobin',
          category: 'Glycemic Control',
          description: 'Reflects average blood glucose over past 2-3 months.',
          canonicalUnit: '%',
          refLow: 4.0,
          refHigh: 5.6,
          aliases: ['hba1c', 'glycated hemoglobin'],
        ),
      ]);
    });

    tearDown(() {
      testDb.close();
    });

    test('GroundedQaService.streamQuestionResponse emits sequential events terminating with isDone', () async {
      final qaService = GroundedQaService(
        db: testDb,
        dictionary: dictionary,
        localLlmService: LocalLlmService(
          forcedEngine: AiInferenceEngine.deterministicEngine,
          simulateStreamDelay: false,
        ),
        profileId: 1,
      );

      final events = await qaService.streamQuestionResponse('Hello Swaiva').toList();

      expect(events.isNotEmpty, isTrue);
      expect(events.last.isDone, isTrue);
      expect(events.last.accumulatedText, contains('Swaiva'));
    });

    test('ChatNotifier.sendMessage streams tokens, updates state, and persists final message', () async {
      final vaultRepo = DocumentVaultRepository(
        db: testDb,
        vault: EncryptedVault(keystoreProvider: KeystoreProvider()),
        profileId: 1,
      );
      await vaultRepo.seedDemoData();

      final container = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(testDb),
          biomarkerDictionaryProvider.overrideWith((ref) => Future.value(dictionary)),
          localLlmServiceProvider.overrideWithValue(
            LocalLlmService(
              forcedEngine: AiInferenceEngine.deterministicEngine,
              simulateStreamDelay: false,
            ),
          ),
        ],
      );

      final notifier = container.read(chatNotifierProvider.notifier);

      expect(notifier.state.messages.isEmpty, isTrue);

      await notifier.sendMessage('What is my HbA1c?');

      final finalState = notifier.state;
      expect(finalState.isThinking, isFalse);
      expect(finalState.isStreaming, isFalse);
      expect(finalState.messages.length, greaterThanOrEqualTo(2)); // User + Assistant

      final userMsg = finalState.messages.first;
      expect(userMsg.role, equals('user'));
      expect(userMsg.content, equals('What is my HbA1c?'));

      final assistantMsg = finalState.messages.last;
      expect(assistantMsg.role, equals('assistant'));
      expect(assistantMsg.content.isNotEmpty, isTrue);

      // Verify message is persisted in SQLite
      final dbMessages = testDb.getChatMessages(profileId: 1);
      expect(dbMessages.any((m) => m.id == assistantMsg.id), isTrue);

      container.dispose();
    });

    test('a reply that arrives after the chat is disposed is saved, not thrown', () async {
      final vaultRepo = DocumentVaultRepository(
        db: testDb,
        vault: EncryptedVault(keystoreProvider: KeystoreProvider()),
        profileId: 1,
      );
      await vaultRepo.seedDemoData();
      final container = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(testDb),
          biomarkerDictionaryProvider.overrideWith((ref) => Future.value(dictionary)),
          localLlmServiceProvider.overrideWithValue(
            LocalLlmService(
              forcedEngine: AiInferenceEngine.deterministicEngine,
              simulateStreamDelay: true,
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(chatNotifierProvider.notifier);
      final pending = notifier.sendMessage('What is my HbA1c?');
      // Leaving Ask or switching profile rebuilds the chat mid-reply.
      container.invalidate(chatNotifierProvider);
      container.read(chatNotifierProvider);
      expect(notifier.mounted, isFalse);

      await expectLater(pending, completes);
      final saved = testDb.getChatMessages(profileId: 1);
      expect(saved.map((m) => m.role), containsAllInOrder(['user', 'assistant']));
    });

    testWidgets('HealthChatMessage renders Streaming indicator and cursor when isStreaming is true', (tester) async {
      final message = ChatMessageEntry(
        id: 'msg_stream_1',
        sessionId: 'default_session',
        role: 'assistant',
        content: 'Analyzing your blood sugar levels across recent reports',
        engine: AiInferenceEngine.deterministicEngine,
        createdAt: DateTime.now().millisecondsSinceEpoch,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: Scaffold(
            body: HealthChatMessage(
              message: message,
              isStreaming: true,
              database: testDb,
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Streaming…'), findsOneWidget);
      expect(find.textContaining('▍'), findsOneWidget);
    });
  });
}
