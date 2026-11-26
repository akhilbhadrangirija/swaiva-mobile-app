import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swaiva_app/core/database/app_database.dart';
import 'package:swaiva_app/core/database/models/consent_record.dart';
import 'package:swaiva_app/core/firebase/firebase_bootstrap.dart';
import 'package:swaiva_app/core/firebase/firebase_providers.dart';
import 'package:swaiva_app/features/consent/presentation/consent_notice_sheet.dart';
import 'package:swaiva_app/features/privacy_center/presentation/cloud_privacy_section.dart';
import 'package:swaiva_app/features/vault/presentation/vault_providers.dart';
import 'package:swaiva_app/shared/widgets/sw_components.dart';

void main() {
  late AppDatabase db;
  setUp(() {
    db = AppDatabase.openInMemory();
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
          onPressed: () async => results.add(
            await ConsentNoticeSheet.show(
              context,
              profileId: profileId,
              purpose: purpose,
            ),
          ),
          child: const Text('open'),
        ),
      );

  group('ConsentNoticeSheet', () {
    testWidgets('lists data sent, purpose, provider and how to turn off', (
      tester,
    ) async {
      final results = <bool>[];
      await tester.pumpWidget(wrap(opener(1, ConsentPurpose.explain, results)));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(find.text('Explain results with Google AI'), findsOneWidget);
      expect(find.textContaining('Test, value, unit, range'), findsOneWidget);
      expect(find.textContaining('Google (Gemini'), findsOneWidget);
      expect(find.textContaining('Turn off in Privacy Center'), findsOneWidget);
      expect(find.text('Each call is logged on this phone'), findsOneWidget);
      for (final n in ['names', 'phone numbers', 'exact dates']) {
        expect(find.text(n), findsOneWidget);
      }
      // The full long-form notice stays one tap away.
      await tester.tap(find.byTooltip('Full notice'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('test, value, unit, printed range'),
        findsOneWidget,
      );
      expect(find.textContaining('Turn this off any time'), findsOneWidget);
      expect(
        find.textContaining('Never sent: names, phone numbers'),
        findsOneWidget,
      );
      expect(find.textContaining('send log'), findsOneWidget);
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
        profileId: 1,
        purpose: ConsentPurpose.explain,
      )!;
      expect(latest.granted, isTrue);
      expect(latest.noticeVersion, 'v1');
    });

    testWidgets('Not now records a decline (notice not shown again)', (
      tester,
    ) async {
      final results = <bool>[];
      await tester.pumpWidget(
        wrap(opener(1, ConsentPurpose.visitBrief, results)),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('consent-decline')));
      await tester.tap(find.byKey(const ValueKey('consent-decline')));
      await tester.pumpAndSettle();
      expect(results, [false]);
      expect(
        db
            .getLatestConsent(profileId: 1, purpose: ConsentPurpose.visitBrief)!
            .granted,
        isFalse,
      );
    });
  });

  group('CloudPrivacySection', () {
    testWidgets('three switches, off by default, fictional-data banner', (
      tester,
    ) async {
      await tester.pumpWidget(wrap(const CloudPrivacySection()));
      await tester.pumpAndSettle();
      // share_alerts lives in Family, not with the Gemini switches.
      expect(
        find.byKey(const ValueKey('consent-switch-share_alerts')),
        findsNothing,
      );
      for (final p in ConsentPurpose.gemini) {
        final tile = tester.widget<SwToggle>(
          find.byKey(ValueKey('consent-switch-${p.value}')),
        );
        expect(tile.value, isFalse, reason: p.value);
      }
      expect(
        find.byKey(const ValueKey('fictional-data-banner')),
        findsOneWidget,
      );
      expect(find.text('Nothing sent yet'), findsOneWidget);
      expect(find.byKey(const ValueKey('send-log')), findsOneWidget);
      expect(find.textContaining('Only de-identified facts'), findsOneWidget);
    });

    testWidgets('switch on shows the notice; agreeing turns it on', (
      tester,
    ) async {
      await tester.pumpWidget(wrap(const CloudPrivacySection()));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('consent-switch-explain')));
      await tester.pumpAndSettle();
      expect(find.text('Explain results with Google AI'), findsOneWidget);
      await tester.ensureVisible(find.byKey(const ValueKey('consent-agree')));
      await tester.tap(find.byKey(const ValueKey('consent-agree')));
      await tester.pumpAndSettle();
      final tile = tester.widget<SwToggle>(
        find.byKey(const ValueKey('consent-switch-explain')),
      );
      expect(tile.value, isTrue);
    });

    testWidgets('switch off revokes at once and keeps history (new row)', (
      tester,
    ) async {
      db.insertConsent(
        profileId: 1,
        purpose: ConsentPurpose.explain,
        granted: true,
        noticeVersion: 'v1',
      );
      await tester.pumpWidget(wrap(const CloudPrivacySection()));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('consent-switch-explain')));
      await tester.pumpAndSettle();
      final tile = tester.widget<SwToggle>(
        find.byKey(const ValueKey('consent-switch-explain')),
      );
      expect(tile.value, isFalse);
      expect(db.getConsentHistory(profileId: 1).map((c) => c.granted), [
        false,
        true,
      ]);
    });

    testWidgets('send log lists each call with counts, never payload text', (
      tester,
    ) async {
      db.insertSendLog(
        profileId: 1,
        purpose: ConsentPurpose.explain,
        provider: 'google',
        model: 'gemini-2.5-flash',
        factCount: 3,
        charsSent: 512,
      );
      await tester.pumpWidget(wrap(const CloudPrivacySection()));
      await tester.pumpAndSettle();
      expect(find.text('1 call'), findsOneWidget);
      // The rows live in a sheet behind the Send log card.
      await tester.tap(find.byKey(const ValueKey('send-log')));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('3 facts · 512 characters · gemini-2.5-flash'),
        findsNWidgets(2), // card preview and the full list,
      );
    });

    testWidgets('shows when the cloud is not configured', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [databaseProvider.overrideWithValue(db)],
          child: const MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(child: CloudPrivacySection()),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('not set up'), findsOneWidget);
    });
  });
}
