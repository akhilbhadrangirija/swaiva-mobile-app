import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swaiva_app/core/ai/ai_engine_types.dart';
import 'package:swaiva_app/core/ai/local_llm_service.dart';
import 'package:swaiva_app/core/ai/writer/writer_preference.dart';
import 'package:swaiva_app/core/database/app_database.dart';
import 'package:swaiva_app/core/normalizer/biomarker_dictionary.dart';
import 'package:swaiva_app/features/qa/presentation/ask_prep_screen.dart';
import 'package:swaiva_app/features/qa/presentation/chat_providers.dart';
import 'package:swaiva_app/features/qa/presentation/widgets/model_attribution_badge.dart';
import 'package:swaiva_app/features/vault/presentation/vault_providers.dart';

void main() {
  testWidgets('the engine badge in Ask opens the writer choice', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    final db = AppDatabase.openInMemory();
    addTearDown(db.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          biomarkerDictionaryProvider.overrideWith(
            (ref) => Future.value(BiomarkerDictionary(const [])),
          ),
          localLlmServiceProvider.overrideWithValue(
            LocalLlmService(forcedEngine: AiInferenceEngine.gemma4LiteRt),
          ),
        ],
        child: const MaterialApp(home: AskPrepScreen()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byType(ModelAttributionBadge).first);
    await tester.pumpAndSettle();
    expect(find.text('AI for Ask'), findsOneWidget);
    expect(find.text('Automatic'), findsOneWidget);
    expect(find.text('Google AI (Gemini)'), findsOneWidget);
    expect(find.textContaining('Native OS AI'), findsNothing);

    await tester.ensureVisible(find.text('On this phone (Gemma)'));
    await tester.tap(find.text('On this phone (Gemma)'));
    await tester.pumpAndSettle();
    expect(WriterPreferenceStore(db).read(), WriterPreference.onDevice);
  });
}
