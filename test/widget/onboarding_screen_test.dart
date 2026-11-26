import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swaiva_app/app/theme/app_theme.dart';
import 'package:swaiva_app/core/database/app_database.dart';
import 'package:swaiva_app/features/onboarding/presentation/onboarding_screen.dart';
import 'package:swaiva_app/features/vault/presentation/vault_providers.dart';

void main() {
  group('OnboardingScreen Widget Tests', () {
    late AppDatabase testDb;

    setUp(() {
      testDb = AppDatabase.openInMemory();
    });

    tearDown(() {
      testDb.close();
    });

    Widget createTestWidget({VoidCallback? onComplete}) {
      return ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(testDb),
        ],
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          home: OnboardingScreen(onComplete: onComplete ?? () {}),
        ),
      );
    }

    testWidgets('Renders first slide: On-Device Encrypted Vault', (tester) async {
      await tester.pumpWidget(createTestWidget());
      await tester.pumpAndSettle();

      expect(find.text('PRIVATE'), findsOneWidget);
      expect(find.text('AES-256 vault'), findsOneWidget);
      expect(find.text('On this phone'), findsOneWidget);
      expect(find.text('Next'), findsOneWidget);
      expect(find.text('Skip'), findsOneWidget);
    });

    testWidgets('Tapping Next navigates across slides to Provenance, Trends, and Prep', (tester) async {
      await tester.pumpWidget(createTestWidget());
      await tester.pumpAndSettle();

      // Slide 1 -> Slide 2
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();

      expect(find.text('SOURCE'), findsOneWidget);
      expect(find.text('Original page'), findsOneWidget);

      // Slide 2 -> Slide 3
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();

      expect(find.text('TRENDS'), findsOneWidget);
      expect(find.text('Auto-grouped'), findsOneWidget);

      // Slide 3 -> Slide 4 (Final)
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();

      expect(find.text('ASK'), findsOneWidget);
      expect(find.text('Start'), findsOneWidget);
      expect(find.text('Try samples'), findsOneWidget);
      expect(find.text('Skip'), findsNothing); // Skip hidden on last slide
    });

    testWidgets('Tapping Skip on first slide records completion in database', (tester) async {
      await tester.pumpWidget(createTestWidget());
      await tester.pumpAndSettle();

      expect(testDb.getSetting('has_completed_onboarding'), isNull);

      await tester.tap(find.text('Skip'));
      await tester.pumpAndSettle();

      expect(testDb.getSetting('has_completed_onboarding'), equals('true'));
    });

    testWidgets('Tapping Get Started on final slide marks onboarding complete', (tester) async {
      await tester.pumpWidget(createTestWidget());
      await tester.pumpAndSettle();

      // Navigate to final slide
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Start'));
      await tester.pumpAndSettle();

      expect(testDb.getSetting('has_completed_onboarding'), equals('true'));
    });

    testWidgets('Tapping Explore with Sample Reports seeds demo data and completes onboarding', (tester) async {
      await tester.pumpWidget(createTestWidget());
      await tester.pumpAndSettle();

      // Navigate to final slide
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();

      await tester.runAsync(() async {
        await tester.tap(find.text('Try samples'));
        await Future<void>.delayed(const Duration(milliseconds: 150));
      });
      await tester.pump();

      expect(testDb.getSetting('has_completed_onboarding'), equals('true'));
      expect(testDb.getAllDocuments(profileId: 1).isNotEmpty, isTrue);
    });
  });
}
