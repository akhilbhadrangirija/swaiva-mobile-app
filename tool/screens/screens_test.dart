// Screenshot harness: renders each screen in light and dark theme to PNGs.
//
//   flutter test tool/screens/screens_test.dart
//   flutter test tool/screens/screens_test.dart --plain-name trends
//
// Output: build/screens/<name>-<light|dark>.png (tall, 412 wide) and
// build/screens/<name>-fold-<light|dark>.png (412x892, the phone's first
// screen). Lives outside test/ so plain `flutter test` never runs it.
//
// Notes for callers:
//  * Fonts: Roboto from the Flutter SDK stands in for 'Manrope', 'DM Mono'
//    and 'Roboto'; MaterialIcons is loaded too (see _loadFonts).
//  * Data: in-memory DB seeded with DemoSeed (fictional), a fake keystore and
//    a temp vault dir, so no platform plugins are needed.
//  * Firebase is never initialised: cloudAvailabilityProvider is left unset
//    (not configured) except in `family` and `invite-sheet`, which use the
//    fake backend from test/helpers/family_fakes.dart.
//  * --plain-name matches by substring, so `home` also runs `shell-home`.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swaiva_app/app/router/app_router.dart';
import 'package:swaiva_app/app/theme/app_theme.dart';
import 'package:swaiva_app/core/cloud/cloud_config.dart';
import 'package:swaiva_app/core/database/app_database.dart';
import 'package:swaiva_app/core/database/models/consent_record.dart';
import 'package:swaiva_app/core/database/models/profile_entry.dart';
import 'package:swaiva_app/core/firebase/firebase_bootstrap.dart';
import 'package:swaiva_app/core/firebase/firebase_providers.dart';
import 'package:swaiva_app/core/security/encrypted_vault.dart';
import 'package:swaiva_app/core/security/keystore_provider.dart';
import 'package:swaiva_app/features/consent/presentation/consent_notice_sheet.dart';
import 'package:swaiva_app/features/demo/demo_seed.dart';
import 'package:swaiva_app/shared/widgets/sw_cards.dart';
import 'package:swaiva_app/shared/widgets/sw_components.dart';
import 'package:swaiva_app/features/extraction/domain/draft_result.dart';
import 'package:swaiva_app/features/extraction/presentation/draft_review_screen.dart';
import 'package:swaiva_app/features/extraction/presentation/review_screen.dart';
import 'package:swaiva_app/features/family/domain/pairing_service.dart';
import 'package:swaiva_app/features/family/presentation/family_providers.dart';
import 'package:swaiva_app/features/family/presentation/family_screen.dart';
import 'package:swaiva_app/features/family/presentation/invite_sheet.dart';
import 'package:swaiva_app/features/home/presentation/home_screen.dart';
import 'package:swaiva_app/features/onboarding/presentation/onboarding_screen.dart';
import 'package:swaiva_app/features/privacy_firewall/presentation/audit_history_screen.dart';
import 'package:swaiva_app/features/privacy_firewall/presentation/privacy_vault_center_screen.dart';
import 'package:swaiva_app/features/provenance_viewer/presentation/provenance_viewer_screen.dart';
import 'package:swaiva_app/features/qa/presentation/ask_prep_screen.dart';
import 'package:swaiva_app/features/timeline/presentation/timeline_screen.dart';
import 'package:swaiva_app/features/trends/presentation/trends_screen.dart';
import 'package:swaiva_app/features/trends/presentation/widgets/biomarker_trend_chart.dart';
import 'package:swaiva_app/features/vault/presentation/vault_providers.dart';

import '../../test/helpers/family_fakes.dart';

const double _w = 412, _foldH = 892, _tallH = 2400, _dpr = 1.5;
final _outDir = Directory('build/screens');
final _boundary = GlobalKey();

class _FakeKeystore extends KeystoreProvider {
  @override
  Future<List<int>> getMasterKey() async => List<int>.filled(32, 7);
}

Future<void> _loadFonts() async {
  final root = Platform.environment['FLUTTER_ROOT'] ?? '/home/niksmac/flutter';
  final dir = '$root/bin/cache/artifacts/material_fonts';
  Future<ByteData> bytes(String f) async =>
      ByteData.sublistView(await File('$dir/$f').readAsBytes());
  for (final family in ['Manrope', 'DM Mono', 'Roboto']) {
    final loader = FontLoader(family);
    for (final f in [
      'Roboto-Regular.ttf',
      'Roboto-Medium.ttf',
      'Roboto-Bold.ttf',
    ]) {
      loader.addFont(bytes(f));
    }
    await loader.load();
  }
  final icons = FontLoader('MaterialIcons')
    ..addFont(bytes('MaterialIcons-Regular.otf'));
  await icons.load();
}

class _Env {
  final AppDatabase db;
  final EncryptedVault vault;
  _Env(this.db, this.vault);
}

Future<_Env> _env(WidgetTester tester) async {
  final db = AppDatabase.openInMemory();
  final tmp = Directory.systemTemp.createTempSync('swaiva_shots');
  final vault = EncryptedVault(
    keystoreProvider: _FakeKeystore(),
    customVaultDir: tmp.path,
  );
  await tester.runAsync(() => DemoSeed.seedOwner(db: db, vault: vault));
  addTearDown(() {
    db.dispose();
    tmp.deleteSync(recursive: true);
  });
  return _Env(db, vault);
}

List<Override> _overrides(_Env e, {bool family = false}) {
  final cloud = FakeFamilyCloud();
  return [
    databaseProvider.overrideWithValue(e.db),
    keystoreProvider.overrideWithValue(_FakeKeystore()),
    encryptedVaultProvider.overrideWithValue(e.vault),
    familyPushProvider.overrideWithValue(null),
    if (family) ...[
      cloudAvailabilityProvider.overrideWithValue(
        const FirebaseBootstrapResult(CloudAvailability.ready),
      ),
      cloudConfigSourceProvider.overrideWithValue(
        const StaticCloudConfigSource(
          CloudConfig(pairingEnabled: true, alertsEnabled: true),
        ),
      ),
      familyBackendProvider.overrideWithValue(
        FakeFamilyBackend(cloud, 'uid-B'),
      ),
    ],
  ];
}

/// Lets timers, futures and real file IO finish without waiting on
/// infinite animations.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 40)),
    );
    await tester.pump(const Duration(milliseconds: 120));
  }
}

Future<void> _capture(WidgetTester tester, String file) async {
  await tester.runAsync(() async {
    final ro =
        _boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await ro.toImage(pixelRatio: 1.0);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    _outDir.createSync(recursive: true);
    File('${_outDir.path}/$file.png')
        .writeAsBytesSync(data!.buffer.asUint8List());
  });
}

Widget _host(Widget app, _Env e, {bool family = false}) => ProviderScope(
  key: UniqueKey(),
  overrides: _overrides(e, family: family),
  child: RepaintBoundary(key: _boundary, child: app),
);

MaterialApp _materialApp(Widget home, ThemeMode mode) => MaterialApp(
  debugShowCheckedModeBanner: false,
  theme: AppTheme.lightTheme,
  darkTheme: AppTheme.darkTheme,
  themeMode: mode,
  home: home,
);

typedef _Builder = Widget Function(_Env env, ThemeMode mode);
typedef _Interact = Future<void> Function(WidgetTester tester);

/// Renders [build] in both themes at tall and fold size.
void _screen(
  String name,
  _Builder build, {
  _Interact? after,
  bool family = false,
  bool fold = true,
}) {
  testWidgets(name, (tester) async {
    addTearDown(tester.view.reset);
    final e = await _env(tester);
    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      final tag = mode == ThemeMode.light ? 'light' : 'dark';
      for (final h in [_tallH, if (fold) _foldH]) {
        tester.view
          ..devicePixelRatio = _dpr
          ..physicalSize = Size(_w * _dpr, h * _dpr);
        // Rebuild fully so each size/theme starts from a fresh tree.
        await tester.pumpWidget(const SizedBox());
        await tester.pumpWidget(_host(build(e, mode), e, family: family));
        await _settle(tester);
        if (after != null) {
          await after(tester);
          await _settle(tester);
        }
        await _capture(tester, h == _tallH ? '$name-$tag' : '$name-fold-$tag');
      }
    }
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_loadFonts);

  // The shared card kit (lib/shared/widgets/sw_cards.dart) on one page.
  _screen(
    'kit',
    (e, m) => _materialApp(
      Scaffold(
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const GroupTitle('Action cards'),
            SwCardGrid(
              children: [
                SwActionCard(
                  icon: Icons.add,
                  label: 'Add a report',
                  highlight: true,
                  onTap: () {},
                ),
                SwActionCard(
                  icon: Icons.auto_awesome,
                  label: 'Ask',
                  onTap: () {},
                ),
                SwActionCard(
                  icon: Icons.description_outlined,
                  label: 'Visit brief',
                  tone: IconChipTone.violet,
                  onTap: () {},
                ),
                SwActionCard(
                  icon: Icons.family_restroom,
                  label: 'Family',
                  badgeCount: 2,
                  tone: IconChipTone.green,
                  onTap: () {},
                ),
              ],
            ),
            const GroupTitle('Stats'),
            const SwCardGrid(
              columns: 3,
              children: [
                SwStatCard(
                  value: '12',
                  label: 'Reports',
                  icon: Icons.folder_outlined,
                ),
                SwStatCard(value: '3', label: 'High', tone: SwTone.high),
                SwStatCard(value: '24', label: 'In range', tone: SwTone.ok),
              ],
            ),
            const GroupTitle('List cards'),
            SwListCard(
              icon: Icons.science_outlined,
              title: 'Lipid profile',
              meta: '12 Mar 2026',
              trailing: const SwStatusChip('2 high', tone: SwTone.high),
              onTap: () {},
            ),
            const SizedBox(height: 8),
            SwListCard(
              icon: Icons.notifications_none_rounded,
              title: 'New alert',
              meta: '2 days ago',
              unread: true,
              showChevron: true,
              onTap: () {},
            ),
            const GroupTitle('Toggles'),
            SwToggleCard(
              icon: Icons.cloud_outlined,
              title: 'Explain results',
              meta: 'Google AI',
              value: true,
              onChanged: (_) {},
              onInfo: () {},
            ),
            const SizedBox(height: 8),
            SwToggleCard(
              icon: Icons.fingerprint,
              title: 'App lock',
              value: false,
              onChanged: (_) {},
            ),
            const GroupTitle('Chips'),
            const Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                SwStatusChip(
                  'On this phone',
                  icon: Icons.lock_outline,
                  tone: SwTone.ok,
                ),
                SwStatusChip('Check', tone: SwTone.review),
                SwStatusChip('Low', tone: SwTone.low),
                SwStatusChip('Info', tone: SwTone.info),
                SwStatusChip('Neutral'),
              ],
            ),
            const GroupTitle('Empty'),
            const EmptyState(
              icon: Icons.inbox_outlined,
              title: 'No alerts yet',
            ),
            const SizedBox(height: 120),
          ],
        ),
      ),
      m,
    ),
    fold: false,
  );

  _screen(
    'shell-home',
    (e, m) => MaterialApp.router(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: m,
      routerConfig: createAppRouter(initialLocation: '/home'),
    ),
  );
  _screen(
    'home',
    (e, m) => _materialApp(const Scaffold(body: HomeScreen()), m),
  );
  _screen(
    'timeline',
    (e, m) => _materialApp(const Scaffold(body: TimelineScreen()), m),
  );
  _screen(
    'trends',
    (e, m) => _materialApp(const Scaffold(body: TrendsScreen()), m),
  );
  _screen(
    'trends-detail',
    (e, m) => _materialApp(const Scaffold(body: TrendsScreen()), m),
    after: (t) async {
      await t.tap(find.byType(BiomarkerTrendChart).first);
    },
  );
  _screen(
    'ask',
    (e, m) => _materialApp(const Scaffold(body: AskPrepScreen()), m),
  );
  _screen(
    'ask-ai-sheet',
    (e, m) => _materialApp(const Scaffold(body: AskPrepScreen()), m),
    after: (t) async {
      await t.tap(find.byKey(const ValueKey('ask-path-chip')));
    },
  );
  _screen(
    'ask-brief',
    (e, m) => _materialApp(const Scaffold(body: AskPrepScreen()), m),
    after: (t) async {
      await t.tap(find.byTooltip('Visit brief'));
    },
  );
  _screen(
    'you',
    (e, m) => _materialApp(const Scaffold(body: PrivacyVaultCenterScreen()), m),
  );
  _screen(
    'family',
    (e, m) => _materialApp(const FamilyScreen(), m),
    family: true,
  );
  _screen(
    'audit-history',
    (e, m) => _materialApp(const AuditHistoryScreen(), m),
  );

  Widget onboarding(ThemeMode m) =>
      _materialApp(OnboardingScreen(onComplete: () {}), m);
  _screen('onboarding', (e, m) => onboarding(m));
  for (var page = 2; page <= 4; page++) {
    _screen(
      'onboarding-$page',
      (e, m) => onboarding(m),
      after: (t) async {
        for (var i = 1; i < page; i++) {
          await t.tap(find.text('Next'));
          await _settle(t);
        }
      },
    );
  }

  _screen('provenance-viewer', (e, m) {
    final doc = e.db.getAllDocuments(profileId: ProfileIds.self).first;
    return _materialApp(ProvenanceViewerScreen(documentId: doc.id), m);
  });

  _screen('review-screen', (e, m) {
    final doc = e.db.getAllDocuments(profileId: ProfileIds.self).first;
    final obs = e.db
        .getObservationsForDocument(doc.id, profileId: ProfileIds.self)
        .first;
    return _materialApp(ReviewScreen(observation: obs), m);
  });

  _screen(
    'draft-review',
    (e, m) => _materialApp(
      DraftReviewScreen(
        initialRows: [
          DraftResult(
            testName: 'Fasting Glucose',
            valueText: '110',
            unit: 'mg/dL',
            refText: '70-100',
          ),
          DraftResult(
            testName: 'HbA1c',
            valueText: '6.1',
            unit: '%',
            refText: '4.0-5.6',
          ),
          DraftResult(
            testName: 'Serum Creatinine',
            valueText: '9.2',
            unit: 'mg/dL',
            refText: '0.6-1.1',
            check: 'Looks misread: check against the report.',
          ),
        ],
        initialReportDate: DateTime(2026, 11, 20),
        reportTitle: 'Riverside Clinical Lab',
        banner: 'Check each row against your report before saving.',
      ),
      m,
    ),
  );

  _screen(
    'add-record-sheet',
    (e, m) => _materialApp(const Scaffold(body: HomeScreen()), m),
    after: (t) async {
      final tile = find.byKey(const ValueKey('home-add-report'));
      await t.ensureVisible(tile);
      await t.tap(tile);
    },
  );

  _screen(
    'consent-sheet',
    (e, m) => _materialApp(
      Builder(
        builder: (context) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            ConsentNoticeSheet.show(
              context,
              profileId: ProfileIds.self,
              purpose: ConsentPurpose.readReport,
            );
          });
          return const Scaffold();
        },
      ),
      m,
    ),
  );

  _screen(
    'invite-sheet',
    (e, m) => _materialApp(
      Builder(
        builder: (context) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            InviteSheet.show(
              context,
              PendingInvite(
                'DEMO-CODE-1234',
                'hash-demo',
                DateTime.now().add(const Duration(minutes: 14)),
              ),
            );
          });
          return const Scaffold();
        },
      ),
      m,
    ),
    family: true,
  );
}
