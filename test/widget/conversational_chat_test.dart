import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swaiva_app/core/ai/ai_engine_types.dart';
import 'package:swaiva_app/core/ai/local_llm_service.dart';
import 'package:swaiva_app/core/database/app_database.dart';
import 'package:swaiva_app/core/database/models/document_entry.dart';
import 'package:swaiva_app/core/database/models/observation_entry.dart';
import 'package:swaiva_app/core/normalizer/biomarker_dictionary.dart';
import 'package:swaiva_app/features/qa/presentation/ask_prep_screen.dart';
import 'package:swaiva_app/features/qa/presentation/chat_providers.dart';
import 'package:swaiva_app/features/vault/presentation/vault_providers.dart';

void main() {
  late AppDatabase testDb;
  late BiomarkerDictionary testDict;

  setUp(() {
    testDb = AppDatabase.openInMemory();
    final jsonFile = File('assets/data/biomarker_dictionary.json');
    testDict = BiomarkerDictionary.fromJsonString(jsonFile.readAsStringSync());

    // Seed test report and observation
    final doc = DocumentEntry(
      id: 'doc-test-1',
      title: 'Apollo Diagnostic Lab Report',
      docType: DocType.labReport,
      encryptedFilePath: 'vault/test.enc',
      mimeType: 'application/pdf',
      pageCount: 1,
      providerName: 'Apollo Diagnostics',
      reportDate: 1770000000000,
      importedAt: 1770000000000,
      processingStatus: ProcessingStatus.verified,
    );
    testDb.insertDocument(doc, profileId: 1);

    final obs = ObservationEntry(
      id: 'obs-test-1',
      docId: 'doc-test-1',
      canonicalCode: 'GLUCOSE_FASTING',
      rawTestName: 'Fasting Blood Sugar',
      valueNumeric: 98.0,
      valueText: '98',
      unit: 'mg/dL',
      refRangeLow: 70.0,
      refRangeHigh: 100.0,
      refRangeRaw: '70 - 100',
      abnormalFlag: AbnormalFlag.normal,
      observedAt: 1770000000000,
      pageNum: 1,
      bboxJson: '[0.1, 0.2, 0.8, 0.25]',
      confidence: 0.95,
      isUserVerified: true,
    );
    testDb.insertObservations([obs], profileId: 1);
  });

  tearDown(() {
    testDb.dispose();
  });

  testWidgets(
    'Conversational Chat renders ModelAttributionBadge, message history, and citations',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(testDb),
            biomarkerDictionaryProvider.overrideWith(
              (ref) => Future.value(testDict),
            ),
            localLlmServiceProvider.overrideWithValue(
              LocalLlmService(
                forcedEngine: AiInferenceEngine.deterministicEngine,
              ),
            ),
          ],
          child: const MaterialApp(home: AskPrepScreen()),
        ),
      );

      await tester.pumpAndSettle();

      // Verify Header and Model Attribution Badge exist
      expect(find.text('Ask your records'), findsOneWidget);
      expect(find.byKey(const ValueKey('ask-path-chip')), findsOneWidget);
      expect(find.text('Ask your health memory'), findsOneWidget);

      // Submit a query via TextField
      final inputFinder = find.byType(TextField);
      expect(inputFinder, findsOneWidget);

      await tester.enterText(inputFinder, 'What was my fasting blood sugar?');
      await tester.pump();
      await tester.tap(find.byIcon(Icons.send_rounded));
      await tester.pumpAndSettle();

      // Verify User Message Bubble appears
      expect(find.text('What was my fasting blood sugar?'), findsOneWidget);

      // Verify Assistant Bubble with lab trend section, citations, and model badge
      expect(find.textContaining('98 mg/dL'), findsWidgets);
      expect(find.text('Details'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('answer-details')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Sources'), findsOneWidget);
      expect(find.text('Normal'), findsOneWidget);

      // Verify Non-SaMD safety disclaimer is one tap away
      await tester.tap(find.byTooltip('Medical disclaimer'));
      await tester.pumpAndSettle();
      expect(find.textContaining('healthcare provider'), findsWidgets);
      await tester.tap(find.text('Got it'));
      await tester.pumpAndSettle();

      // Send a second turn to test multi-turn conversation
      await tester.enterText(inputFinder, 'When was this taken?');
      await tester.pump();
      await tester.tap(find.byIcon(Icons.send_rounded));
      await tester.pumpAndSettle();

      // Verify both turns are present in conversation history
      expect(find.text('What was my fasting blood sugar?'), findsOneWidget);
      expect(find.text('When was this taken?'), findsOneWidget);

      // Send in-between natural language query: "is this dangerous?"
      await tester.enterText(inputFinder, 'is this dangerous?');
      await tester.pump();
      await tester.tap(find.byIcon(Icons.send_rounded));
      await tester.pumpAndSettle();

      expect(find.text('is this dangerous?'), findsOneWidget);
      expect(find.textContaining('Reference Ranges'), findsWidgets);
      expect(find.textContaining('No medical records matching'), findsNothing);

      // Tap clear history button
      final clearButton = find.byTooltip('Clear history');
      expect(clearButton, findsOneWidget);
      await tester.tap(clearButton);
      await tester.pumpAndSettle();

      // History should be cleared, returning to empty state
      expect(find.text('Ask your health memory'), findsOneWidget);

      // Verify sending "Hi" returns a warm conversational greeting instead of a vault search failure
      await tester.enterText(inputFinder, 'Hi');
      await tester.pump();
      await tester.tap(find.byIcon(Icons.send_rounded));
      await tester.pumpAndSettle();

      expect(find.textContaining('Swaiva'), findsWidgets);
      expect(find.textContaining('No medical records matching'), findsNothing);
    },
  );
}
