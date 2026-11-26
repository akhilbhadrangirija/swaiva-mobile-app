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
//  * Fonts: the app's Swaiva Sans / Swaiva Display from assets/fonts, Roboto
//    from the Flutter SDK, and MaterialIcons (see _loadFonts).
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
import 'package:swaiva_app/app/theme/swaiva_colors.dart';
import 'package:swaiva_app/core/cloud/cloud_config.dart';
import 'package:swaiva_app/core/database/app_database.dart';
import 'package:swaiva_app/core/database/models/consent_record.dart';
import 'package:swaiva_app/core/database/models/profile_entry.dart';
import 'package:swaiva_app/core/firebase/firebase_bootstrap.dart';
import 'package:swaiva_app/core/firebase/firebase_providers.dart';
import 'package:swaiva_app/core/security/encrypted_vault.dart';
import 'package:swaiva_app/core/security/keystore_provider.dart';
import 'package:swaiva_app/core/security/app_lock_provider.dart';
import 'package:swaiva_app/core/security/biometric_service.dart';
import 'package:swaiva_app/features/consent/presentation/consent_notice_sheet.dart';
import 'package:swaiva_app/features/demo/demo_seed.dart';
import 'package:swaiva_app/shared/widgets/sw_cards.dart';
import 'package:swaiva_app/shared/widgets/sw_components.dart';
import 'package:swaiva_app/features/extraction/domain/draft_result.dart';
import 'package:swaiva_app/features/extraction/presentation/draft_review_screen.dart';
import 'package:swaiva_app/features/extraction/presentation/review_screen.dart';
import 'package:swaiva_app/features/family/data/family_backend.dart';
import 'package:swaiva_app/features/family/data/family_local_store.dart';
import 'package:swaiva_app/features/family/domain/family_alert.dart';
import 'package:swaiva_app/features/family/domain/pairing_service.dart';
import 'package:swaiva_app/features/family/presentation/family_providers.dart';
import 'package:swaiva_app/features/family/presentation/family_screen.dart';
import 'package:swaiva_app/features/family/presentation/invite_sheet.dart';
import 'package:swaiva_app/features/home/presentation/home_screen.dart';
import 'package:swaiva_app/features/records/presentation/records_screen.dart';
import 'package:swaiva_app/features/onboarding/presentation/onboarding_screen.dart';
import 'package:swaiva_app/core/security/pii_scrubber.dart';
import 'package:swaiva_app/features/privacy_firewall/presentation/audit_history_screen.dart';
import 'package:swaiva_app/features/privacy_firewall/presentation/lock_screen.dart';
import 'package:swaiva_app/features/privacy_firewall/presentation/widgets/disclosure_modal.dart';
import 'package:swaiva_app/features/privacy_firewall/presentation/privacy_vault_center_screen.dart';
import 'package:swaiva_app/features/provenance_viewer/presentation/provenance_viewer_screen.dart';
import 'package:swaiva_app/core/ai/ai_engine_types.dart';
import 'package:swaiva_app/core/database/models/chat_message_entry.dart';
import 'package:swaiva_app/features/qa/domain/grounded_qa_service.dart';
import 'package:swaiva_app/features/qa/presentation/ask_prep_screen.dart';
import 'package:swaiva_app/features/qa/presentation/widgets/health_chat_message.dart';
import 'package:swaiva_app/features/timeline/presentation/timeline_screen.dart';
import 'package:swaiva_app/features/trends/presentation/trends_screen.dart';
import 'package:swaiva_app/features/vault/presentation/vault_providers.dart';

import '../../test/helpers/family_fakes.dart';

import 'package:swaiva_app/features/consent/data/consent_repository.dart';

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
  final roboto = FontLoader('Roboto');
  for (final f in [
    'Roboto-Regular.ttf',
    'Roboto-Medium.ttf',
    'Roboto-Bold.ttf',
  ]) {
    roboto.addFont(bytes(f));
  }
  await roboto.load();
  // The app's own fonts (D-052), from assets/fonts.
  Future<ByteData> asset(String f) async =>
      ByteData.sublistView(await File('assets/fonts/$f').readAsBytes());
  for (final (family, files) in [
    (
      'Swaiva Sans',
      ['Regular', 'Medium', 'SemiBold', 'Bold'].map((w) => 'SwaivaSans-$w.ttf'),
    ),
    (
      'Swaiva Display',
      ['Medium', 'SemiBold', 'Bold'].map((w) => 'SwaivaDisplay-$w.ttf'),
    ),
  ]) {
    final loader = FontLoader(family);
    for (final f in files) {
      loader.addFont(asset(f));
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
  if (family && FamilyLocalStore(e.db).pair() != null) {
    cloud.pairs['p1'] = const RemotePair(
      id: 'p1',
      inviter: 'uid-A',
      joiner: 'uid-B',
    );
  }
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
    // Tests paint shadows unblurred by default; phones blur them.
    debugDisableShadows = false;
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
    debugDisableShadows = true;
  });
}

void _seedPaired(_Env e) {
  final store = FamilyLocalStore(e.db);
  if (store.pair() == null) {
    store
      ..savePair(pairId: 'p1', peerUid: 'uid-A', role: PairRole.joiner)
      ..setPeerName('Amma');
    for (final (id, items) in [
      ('a1', [const AlertItem('Fasting Glucose', AlertDirection.above)]),
      (
        'a2',
        [
          const AlertItem('HbA1c', AlertDirection.above),
          const AlertItem('Hemoglobin', AlertDirection.below),
        ],
      ),
    ]) {
      store.saveToInbox(
        RemoteAlert(
          id: id,
          from: 'uid-A',
          pairId: 'p1',
          content: FamilyAlertContent(
            reportLabel: 'lab report',
            relativeDate: id == 'a1' ? 'today' : '3 days ago',
            items: items,
          ),
        ),
      );
    }
  }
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
    'shell-records',
    (e, m) => MaterialApp.router(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: m,
      routerConfig: createAppRouter(initialLocation: '/records'),
    ),
  );
  _screen(
    'shell-menu',
    (e, m) => MaterialApp.router(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: m,
      routerConfig: createAppRouter(initialLocation: '/home'),
    ),
    after: (t) async {
      await t.tap(find.byKey(const Key('shell-menu')));
    },
  );
  _screen(
    'home',
    (e, m) => _materialApp(const Scaffold(body: HomeScreen()), m),
  );
  _screen(
    'records',
    (e, m) => _materialApp(const Scaffold(body: RecordsScreen()), m),
  );
  _screen('home-paired', (e, m) {
    _seedPaired(e);
    return _materialApp(const Scaffold(body: HomeScreen()), m);
  }, family: true);
  _screen('records-paired', (e, m) {
    _seedPaired(e);
    return _materialApp(const Scaffold(body: RecordsScreen()), m);
  }, family: true);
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
      await t.tap(
        find
            .byWidgetPredicate(
              (w) =>
                  w.key is ValueKey<String> &&
                  (w.key! as ValueKey<String>).value.startsWith('trend-card-'),
            )
            .first,
      );
    },
  );
  _screen(
    'ask',
    (e, m) => _materialApp(const Scaffold(body: AskPrepScreen()), m),
  );
  // Ask answers: a user bubble plus a value answer (readings, trend,
  // calculation, 3 sources), a general answer and a safety deflection.
  _screen('ask-answers', (e, m) {
    CitedFact fact(int i, String v, String date, String lab) => CitedFact(
      statement: 'Fasting Blood Sugar: $v mg/dL [Ref: 70 - 99] on $date ($lab)',
      observationId: 'obs-$i',
      documentId: 'doc-$i',
      pageNum: 1,
      boundingBox: const [0.1, 0.2, 0.8, 0.25],
    );
    final value = ChatMessageEntry(
      id: 'a1',
      role: 'assistant',
      content:
          'Your fasting blood sugar rose from 95 to 110 mg/dL over three reports [1][2][3].\n\n'
          '• Fasting Blood Sugar: 95 mg/dL [Ref: 70 - 99] on 2025-02-20 (SRL Diagnostics)\n'
          '• Fasting Blood Sugar: 104 mg/dL [Ref: 70 - 99] on 2025-08-10 (Apollo Diagnostics)\n'
          '• Fasting Blood Sugar: 110 mg/dL [Ref: 70 - 99] on 2026-01-15 (Dr. Lal PathLabs)\n\n'
          'Trend Summary: Overall, your levels increased by +15.0 mg/dL.',
      createdAt: 1770000000000,
      engine: AiInferenceEngine.gemma4LiteRt,
      latencyMs: 2300,
      citations: [
        fact(1, '95', '2025-02-20', 'SRL Diagnostics'),
        fact(2, '104', '2025-08-10', 'Apollo Diagnostics'),
        fact(3, '110', '2026-01-15', 'Dr. Lal PathLabs'),
      ],
      trend: ChatTrendSummary(
        canonicalCode: 'GLUCOSE_FASTING',
        testName: 'Fasting Blood Sugar',
        unit: 'mg/dL',
        deltaFromPrevious: 6.0,
        percentChangeFromPrevious: 5.769,
      ),
    );
    final general = ChatMessageEntry(
      id: 'a2',
      role: 'assistant',
      content:
          '**General information, not from your reports.**\n\n'
          'HbA1c reflects your average blood sugar over about three months. '
          'Many labs treat below 5.7% as typical.',
      createdAt: 1770000100000,
      engine: AiInferenceEngine.cloudRelayGeminiFlash,
    );
    final deflected = ChatMessageEntry(
      id: 'a3',
      role: 'assistant',
      content:
          'I can describe what your reports show, but I cannot advise on '
          'medicines or doses. Please ask your doctor.',
      createdAt: 1770000200000,
      engine: AiInferenceEngine.deterministicEngine,
      isDeflected: true,
    );
    final c = m == ThemeMode.dark ? SwaivaColors.dark : SwaivaColors.light;
    Widget user(String t) => Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 4),
      child: Align(
        alignment: Alignment.centerRight,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          decoration: BoxDecoration(
            color: c.userBubble,
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(18),
              topRight: Radius.circular(18),
              bottomLeft: Radius.circular(18),
              bottomRight: Radius.circular(4),
            ),
          ),
          child: Text(t, style: TextStyle(fontSize: 14, color: c.onUserBubble)),
        ),
      ),
    );
    return _materialApp(
      Scaffold(
        body: ListView(
          padding: const EdgeInsets.fromLTRB(14, 40, 14, 14),
          children: [
            user('How has my sugar changed?'),
            HealthChatMessage(message: value),
            user('What does HbA1c mean?'),
            HealthChatMessage(message: general),
            user('Should I stop my tablets?'),
            HealthChatMessage(message: deflected),
          ],
        ),
      ),
      m,
    );
  });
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
  _screen('family-paired', (e, m) {
    _seedPaired(e);
    return _materialApp(const FamilyScreen(), m);
  }, family: true);
  _screen(
    'audit-history',
    (e, m) => _materialApp(const AuditHistoryScreen(), m),
  );
  _screen('lock', (e, m) => _materialApp(const LockScreen(), m));
  _screen(
    'disclosure',
    (e, m) => _materialApp(
      Scaffold(
        body: Align(
          alignment: Alignment.bottomCenter,
          child: DisclosureModal(
            intent: 'VISIT_BRIEF',
            payload: SanitizedPayload(
              rawMap: const {'intent': 'VISIT_BRIEF'},
              formattedJson: '{\n  "intent": "VISIT_BRIEF"\n}',
              payloadSha256: 'demo',
              removedIdentifiers: const ['Name', 'Phone', 'UHID'],
            ),
            outboundPayload: const {
              'intent': 'VISIT_BRIEF',
              'minimized_context': {
                'observations': [
                  {'code': 'HBA1C', 'val': 6.8},
                ],
              },
            },
            redactedFields: const ['Name', 'Phone', 'UHID'],
          ),
        ),
      ),
      m,
    ),
    fold: false,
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
        banner: const DraftBanner(
          label: 'Google AI · names removed',
          tone: PathTone.cloud,
          detail: 'Check each row against your report before saving.',
        ),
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

  // page 7 captures
  _screen(
    'lock-nolock',
    (e, m) => _materialApp(
      ProviderScope(
        overrides: [
          appLockProvider.overrideWith(
            (ref) => AppLockNotifier(
              BiometricService(deviceSecure: () async => false),
              initialLocked: true,
            ),
          ),
        ],
        child: const LockScreen(),
      ),
      m,
    ),
  );

  // page 3 captures
  _screen('ask-states', (e, m) {
    final template = ChatMessageEntry(
      id: 's1',
      role: 'assistant',
      content: '\u2022 HbA1c: 6.1 % [Ref: 4.0 - 5.6] on 2026-05-30 (Lab)',
      createdAt: 1770000300000,
      engine: AiInferenceEngine.deterministicEngine,
    );
    final cloud = ChatMessageEntry(
      id: 's2',
      role: 'assistant',
      content: 'Your HbA1c was 6.1 %, above the printed range.',
      createdAt: 1770000400000,
      engine: AiInferenceEngine.cloudRelayGeminiFlash,
    );
    final c = m == ThemeMode.dark ? SwaivaColors.dark : SwaivaColors.light;
    Widget user(String t) => Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 4),
      child: Align(
        alignment: Alignment.centerRight,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          decoration: BoxDecoration(
            color: c.userBubble,
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(12),
              topRight: Radius.circular(12),
              bottomLeft: Radius.circular(12),
              bottomRight: Radius.circular(4),
            ),
          ),
          child: Text(t, style: TextStyle(fontSize: 14, color: c.onUserBubble)),
        ),
      ),
    );
    return _materialApp(
      Scaffold(
        body: ListView(
          padding: const EdgeInsets.fromLTRB(20, 40, 20, 14),
          children: [
            user('What was my last HbA1c?'),
            HealthChatMessage(message: template),
            user('How is my HbA1c?'),
            HealthChatMessage(message: cloud),
          ],
        ),
      ),
      m,
    );
  });

  // page 2 captures
  _screen(
    'timeline-no-match',
    (e, m) => _materialApp(const Scaffold(body: TimelineScreen()), m),
    after: (t) async {
      await t.enterText(find.byType(TextField), 'zzzz');
    },
  );

  // page 5 captures
  _screen('p5-audit-log', (e, m) {
    if (e.db.getSendLog(profileId: ProfileIds.self).isEmpty) {
      for (final (p, f, ch) in [
        (ConsentPurpose.readReport, 0, 412),
        (ConsentPurpose.explain, 3, 312),
        (ConsentPurpose.explain, 4, 388),
      ]) {
        e.db.insertSendLog(
          profileId: ProfileIds.self,
          purpose: p,
          provider: 'google',
          model: 'gemini-2.5-flash',
          factCount: f,
          charsSent: ch,
        );
      }
    }
    return _materialApp(const AuditHistoryScreen(), m);
  });
  _screen('p5-you-consented', (e, m) {
    final repo = ConsentRepository(e.db);
    repo.grant(ProfileIds.self, ConsentPurpose.readReport);
    repo.grant(ProfileIds.self, ConsentPurpose.explain);
    return _materialApp(const Scaffold(body: PrivacyVaultCenterScreen()), m);
  });
  _screen(
    'p5-consent-share-alerts',
    (e, m) => _materialApp(
      Builder(
        builder: (context) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            ConsentNoticeSheet.show(
              context,
              profileId: ProfileIds.self,
              purpose: ConsentPurpose.shareAlerts,
            );
          });
          return const Scaffold();
        },
      ),
      m,
    ),
  );

  // page 4 captures
  _screen(
    'draft-review-manual',
    (e, m) => _materialApp(
      DraftReviewScreen(
        initialRows: const [],
        initialReportDate: DateTime(2026, 11, 20),
        reportTitle: 'Riverside Clinical Lab',
        banner: const DraftBanner(
          label: 'Nothing sent',
          tone: PathTone.local,
          detail:
              'Reading reports with AI is off for this profile, so nothing '
              'was sent. Enter the results from the report.',
        ),
      ),
      m,
    ),
  );
}
