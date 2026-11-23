import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swaiva_app/core/database/app_database.dart';
import 'package:swaiva_app/core/database/models/consent_record.dart';
import 'package:swaiva_app/core/firebase/firebase_bootstrap.dart';
import 'package:swaiva_app/core/firebase/firebase_providers.dart';
import 'package:swaiva_app/features/consent/presentation/consent_notice_sheet.dart';
import 'package:swaiva_app/features/privacy_center/presentation/cloud_privacy_section.dart';
import 'package:swaiva_app/features/profiles/presentation/active_profile_provider.dart';
import 'package:swaiva_app/features/vault/presentation/vault_providers.dart';

void main() {
  late AppDatabase db;
  setUp(() {
    db = AppDatabase.openInMemory();
    db.insertParentProfile('Kamala');
  });
  tearDown(() => db.dispose());

  Widget wrap(Widget child, {int activeProfile = 1}) {
    db.setSetting('active_profile_id', '$activeProfile');
    return ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(db),
        cloudAvailabilityProvider.overrideWithValue(
          const FirebaseBootstrapResult(CloudAvailability.ready),
        ),
      ],
      child: MaterialApp(
        home: Scaffold(body: SingleChildScrollView(child: child)),
      ),
    );
  }

  /// A button that opens the notice, to test the sheet on its own.
  Widget opener(int profileId, ConsentPurpose purpose, List<bool> results) =>
      Builder(
        builder: (context) => ElevatedButton(
          onPressed: () async => results.add(await ConsentNoticeSheet.show(
              context,
              profileId: profileId,
              purpose: purpose)),
          child: const Text('open'),
        ),
      );

  group('ConsentNoticeSheet', () {
    testWidgets('lists data sent, purpose, provider and how to turn off',
        (tester) async {
      final results = <bool>[];
      await tester.pumpWidget(wrap(opener(1, ConsentPurpose.explain, results)));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(find.text('Explain results with Google AI'), findsOneWidget);
      expect(find.textContaining('test, value, unit, printed range'),
          findsOneWidget);
      expect(find.textContaining('Google (Gemini'), findsOneWidget);
      expect(find.textContaining('Turn this off any time'), findsOneWidget);
      expect(find.textContaining('names, phone numbers'), findsOneWidget);
      expect(find.byKey(const ValueKey('parent-handover')), findsNothing);
    });

    testWidgets('I agree records a grant for the user', (tester) async {
      final results = <bool>[];
      await tester.pumpWidget(wrap(opener(1, ConsentPurpose.explain, results)));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('consent-agree')));
      await tester.tap(find.byKey(const ValueKey('consent-agree')));
      await tester.pumpAndSettle();
      expect(results, [true]);
      final latest = db.getLatestConsent(
          profileId: 1, purpose: ConsentPurpose.explain)!;
      expect(latest.granted, isTrue);
      expect(latest.noticeVersion, 'v1');
    });

    testWidgets('Not now records a decline (notice not shown again)',
        (tester) async {
      final results = <bool>[];
      await tester.pumpWidget(wrap(opener(1, ConsentPurpose.visitBrief, results)));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('consent-decline')));
      await tester.tap(find.byKey(const ValueKey('consent-decline')));
      await tester.pumpAndSettle();
      expect(results, [false]);
      expect(
          db.getLatestConsent(profileId: 1, purpose: ConsentPurpose.visitBrief)!
              .granted,
          isFalse);
    });

    testWidgets("parent's notice asks to hand over and the parent agrees",
        (tester) async {
      final results = <bool>[];
      await tester.pumpWidget(
          wrap(opener(2, ConsentPurpose.explain, results), activeProfile: 2));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('parent-handover')), findsOneWidget);
      expect(find.textContaining('hand the phone to Kamala'), findsOneWidget);
      expect(find.text('Kamala: I agree'), findsOneWidget);
      await tester.ensureVisible(find.byKey(const ValueKey('consent-agree')));
      await tester.tap(find.byKey(const ValueKey('consent-agree')));
      await tester.pumpAndSettle();
      expect(results, [true]);
      expect(
          db.getLatestConsent(profileId: 2, purpose: ConsentPurpose.explain)!
              .granted,
          isTrue);
      expect(
          db.getLatestConsent(profileId: 1, purpose: ConsentPurpose.explain),
          isNull,
          reason: "parent's agreement never stands in for the user's");
    });
  });

  group('CloudPrivacySection', () {
    testWidgets('three switches, off by default, fictional-data banner',
        (tester) async {
      await tester.pumpWidget(wrap(const CloudPrivacySection()));
      await tester.pumpAndSettle();
      for (final p in ConsentPurpose.values) {
        final tile = tester.widget<SwitchListTile>(
            find.byKey(ValueKey('consent-switch-${p.value}')));
        expect(tile.value, isFalse, reason: p.value);
      }
      expect(find.byKey(const ValueKey('fictional-data-banner')), findsOneWidget);
      expect(find.textContaining('Nothing has left this phone'), findsOneWidget);
    });

    testWidgets('switch on shows the notice; agreeing turns it on',
        (tester) async {
      await tester.pumpWidget(wrap(const CloudPrivacySection()));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('consent-switch-explain')));
      await tester.pumpAndSettle();
      expect(find.text('Explain results with Google AI'), findsOneWidget);
      await tester.ensureVisible(find.byKey(const ValueKey('consent-agree')));
      await tester.tap(find.byKey(const ValueKey('consent-agree')));
      await tester.pumpAndSettle();
      final tile = tester.widget<SwitchListTile>(
          find.byKey(const ValueKey('consent-switch-explain')));
      expect(tile.value, isTrue);
    });

    testWidgets('switch off revokes at once and keeps history (new row)',
        (tester) async {
      db.insertConsent(
          profileId: 1,
          purpose: ConsentPurpose.explain,
          granted: true,
          noticeVersion: 'v1');
      await tester.pumpWidget(wrap(const CloudPrivacySection()));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('consent-switch-explain')));
      await tester.pumpAndSettle();
      final tile = tester.widget<SwitchListTile>(
          find.byKey(const ValueKey('consent-switch-explain')));
      expect(tile.value, isFalse);
      expect(db.getConsentHistory(profileId: 1).map((c) => c.granted),
          [false, true]);
    });

    testWidgets('send log lists each call with counts, never payload text',
        (tester) async {
      db.insertSendLog(
          profileId: 1,
          purpose: ConsentPurpose.explain,
          provider: 'google',
          model: 'gemini-2.5-flash',
          factCount: 3,
          charsSent: 512);
      db.insertSendLog(
          profileId: 2,
          purpose: ConsentPurpose.explain,
          provider: 'google',
          model: 'gemini-2.5-flash',
          factCount: 9,
          charsSent: 999);
      await tester.pumpWidget(wrap(const CloudPrivacySection()));
      await tester.pumpAndSettle();
      expect(find.text('SEND LOG · 1 CALL'), findsOneWidget);
      expect(find.textContaining('3 facts · 512 characters · gemini-2.5-flash'),
          findsOneWidget);
      expect(find.textContaining('999'), findsNothing,
          reason: "the parent's log is not shown on the user's profile");
    });

    testWidgets('switches follow the active profile', (tester) async {
      db.insertConsent(
          profileId: 2,
          purpose: ConsentPurpose.readReport,
          granted: true,
          noticeVersion: 'v1');
      await tester.pumpWidget(wrap(const CloudPrivacySection()));
      await tester.pumpAndSettle();
      expect(
          tester
              .widget<SwitchListTile>(
                  find.byKey(const ValueKey('consent-switch-read_report')))
              .value,
          isFalse);
      final c = ProviderScope.containerOf(
          tester.element(find.byType(CloudPrivacySection)));
      c.read(activeProfileIdProvider.notifier).select(2);
      await tester.pumpAndSettle();
      expect(find.textContaining('KAMALA'), findsOneWidget);
      expect(
          tester
              .widget<SwitchListTile>(
                  find.byKey(const ValueKey('consent-switch-read_report')))
              .value,
          isTrue);
    });

    testWidgets('shows when the cloud is not configured', (tester) async {
      await tester.pumpWidget(ProviderScope(
        overrides: [databaseProvider.overrideWithValue(db)],
        child: const MaterialApp(
            home: Scaffold(
                body: SingleChildScrollView(child: CloudPrivacySection()))),
      ));
      await tester.pumpAndSettle();
      expect(find.textContaining('not set up in this build'), findsOneWidget);
    });
  });
}
