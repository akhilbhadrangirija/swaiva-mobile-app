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

      expect(find.text('100% ON-DEVICE PRIVACY'), findsOneWidget);
      expect(find.text('AES-256-GCM VAULT · ZERO EGRESS'), findsOneWidget);
      expect(find.text('Hardware Keystore-derived master key'), findsOneWidget);
      expect(find.text('Next'), findsOneWidget);
      expect(find.text('Skip'), findsOneWidget);
    });

    testWidgets('Tapping Next navigates across slides to Provenance, Trends, and Prep', (tester) async {
      await tester.pumpWidget(createTestWidget());
      await tester.pumpAndSettle();

      // Slide 1 -> Slide 2
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();

      expect(find.text('PROVENANCE & INTEGRITY'), findsOneWidget);
      expect(find.text('Side-by-side original scanned PDF and image view'), findsOneWidget);

      // Slide 2 -> Slide 3
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();

      expect(find.text('LONGITUDINAL COMPARISON'), findsOneWidget);
      expect(find.text('Auto-grouped biomarker history across years'), findsOneWidget);

      // Slide 3 -> Slide 4 (Final)
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();

      expect(find.text('CITED Q&A & DOCTOR VISIT PREP'), findsOneWidget);
      expect(find.text('Get Started'), findsOneWidget);
      expect(find.text('Explore with Sample Reports'), findsOneWidget);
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

      await tester.tap(find.text('Get Started'));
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
        await tester.tap(find.text('Explore with Sample Reports'));
        await Future<void>.delayed(const Duration(milliseconds: 150));
      });
      await tester.pump();

      expect(testDb.getSetting('has_completed_onboarding'), equals('true'));
      expect(testDb.getAllDocuments(profileId: 1).isNotEmpty, isTrue);
    });
  });
}
