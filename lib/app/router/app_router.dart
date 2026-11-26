import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/database/models/observation_entry.dart';
import '../../features/family/presentation/family_screen.dart';
import '../../features/extraction/presentation/review_screen.dart';
import '../../features/home/presentation/home_screen.dart';
import '../../features/onboarding/presentation/onboarding_screen.dart';
import '../../features/privacy_firewall/presentation/audit_history_screen.dart';
import '../../features/privacy_firewall/presentation/privacy_vault_center_screen.dart';
import '../../features/provenance_viewer/presentation/provenance_viewer_screen.dart';
import '../../features/qa/presentation/ask_prep_screen.dart';
import '../../features/records/presentation/records_screen.dart';
import '../../features/timeline/presentation/timeline_screen.dart';
import '../../features/trends/presentation/trends_screen.dart';
import 'app_shell.dart';

final GlobalKey<NavigatorState> _rootNavigatorKey = GlobalKey<NavigatorState>(
  debugLabel: 'root',
);
final GlobalKey<NavigatorState> _homeNavigatorKey = GlobalKey<NavigatorState>(
  debugLabel: 'home',
);
final GlobalKey<NavigatorState> _timelineNavigatorKey =
    GlobalKey<NavigatorState>(debugLabel: 'timeline');
final GlobalKey<NavigatorState> _recordsNavigatorKey =
    GlobalKey<NavigatorState>(debugLabel: 'records');
final GlobalKey<NavigatorState> _askPrepNavigatorKey =
    GlobalKey<NavigatorState>(debugLabel: 'askPrep');
final GlobalKey<NavigatorState> _youNavigatorKey = GlobalKey<NavigatorState>(
  debugLabel: 'you',
);

GoRouter createAppRouter({String initialLocation = '/timeline'}) => GoRouter(
  navigatorKey: _rootNavigatorKey,
  initialLocation: initialLocation,
  routes: [
    // Onboarding Screen (Outside bottom nav shell)
    GoRoute(
      path: '/onboarding',
      parentNavigatorKey: _rootNavigatorKey,
      builder: (context, state) => const OnboardingScreen(),
    ),

    StatefulShellRoute.indexedStack(
      builder: (context, state, navigationShell) {
        return AppShell(navigationShell: navigationShell);
      },
      branches: [
        // Branch 0: Home
        StatefulShellBranch(
          navigatorKey: _homeNavigatorKey,
          routes: [
            GoRoute(
              path: '/home',
              builder: (context, state) => const HomeScreen(),
            ),
          ],
        ),

        // Branch 1: Timeline, with Trends as its second view (the design's
        // "Timeline views" switch); both keep the Timeline tab selected.
        StatefulShellBranch(
          navigatorKey: _timelineNavigatorKey,
          routes: [
            GoRoute(
              path: '/timeline',
              builder: (context, state) => const TimelineScreen(),
            ),
            GoRoute(
              path: '/trends',
              builder: (context, state) => const TrendsScreen(),
            ),
          ],
        ),

        // Branch 2: Records
        StatefulShellBranch(
          navigatorKey: _recordsNavigatorKey,
          routes: [
            GoRoute(
              path: '/records',
              builder: (context, state) => const RecordsScreen(),
            ),
          ],
        ),

        // Branch 3: Ask & Prep
        StatefulShellBranch(
          navigatorKey: _askPrepNavigatorKey,
          routes: [
            GoRoute(
              path: '/ask-prep',
              builder: (context, state) => const AskPrepScreen(),
            ),
          ],
        ),

        // Branch 4: You / Privacy & Vault Center
        StatefulShellBranch(
          navigatorKey: _youNavigatorKey,
          routes: [
            GoRoute(
              path: '/you',
              builder: (context, state) => const PrivacyVaultCenterScreen(),
            ),
          ],
        ),
      ],
    ),

    // Pairing demo: QR pairing, Share alerts, family inbox
    GoRoute(
      path: '/family',
      parentNavigatorKey: _rootNavigatorKey,
      builder: (context, state) => const FamilyScreen(),
    ),

    // Top App Bar Action: Privacy & Vault Center
    GoRoute(
      path: '/privacy-vault',
      parentNavigatorKey: _rootNavigatorKey,
      builder: (context, state) => const PrivacyVaultCenterScreen(),
    ),

    // Privacy & Audit History
    GoRoute(
      path: '/audit-history',
      parentNavigatorKey: _rootNavigatorKey,
      builder: (context, state) => const AuditHistoryScreen(),
    ),

    // Document Provenance Sheet / Screen
    GoRoute(
      path: '/provenance-viewer',
      parentNavigatorKey: _rootNavigatorKey,
      builder: (context, state) {
        final extra = state.extra as Map<String, dynamic>? ?? {};
        return ProvenanceViewerScreen(
          documentId: extra['documentId'] as String? ?? '',
          initialPage: extra['initialPage'] as int? ?? 1,
          highlightBbox: extra['highlightBbox'] as List<double>?,
          testName: extra['testName'] as String?,
          testValue: extra['testValue'] as String?,
          observationId: extra['observationId'] as String?,
        );
      },
    ),

    // Human-in-the-Loop Review Screen
    GoRoute(
      path: '/review-screen',
      parentNavigatorKey: _rootNavigatorKey,
      builder: (context, state) {
        final obs = state.extra as ObservationEntry;
        return ReviewScreen(observation: obs);
      },
    ),
  ],
);

final GoRouter appRouter = createAppRouter();
