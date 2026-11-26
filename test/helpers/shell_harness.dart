import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:swaiva_app/app/router/app_shell.dart';
import 'package:swaiva_app/app/theme/app_theme.dart';

/// The real [AppShell] (floating nav and add button drawn over the tab
/// navigators) around one tab whose body is [tab]. Anything the tab pushes
/// with its own context lands on the tab navigator, as in the app.
Widget shellHarness({
  required List<Override> overrides,
  required WidgetBuilder tab,
}) {
  final rootKey = GlobalKey<NavigatorState>(debugLabel: 'root');
  final router = GoRouter(
    navigatorKey: rootKey,
    initialLocation: '/tab',
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => AppShell(navigationShell: shell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/tab',
                builder: (context, state) =>
                    Scaffold(body: Builder(builder: tab)),
              ),
            ],
          ),
        ],
      ),
    ],
  );
  return ProviderScope(
    overrides: overrides,
    child: MaterialApp.router(theme: AppTheme.lightTheme, routerConfig: router),
  );
}

/// True when a tap at the centre of [finder] reaches it, i.e. nothing (such
/// as the shell's nav or add button) is drawn over it.
bool isHittable(WidgetTester tester, Finder finder) {
  final target = tester.renderObject(finder);
  final result = HitTestResult();
  tester.binding.hitTestInView(
    result,
    tester.getCenter(finder),
    tester.view.viewId,
  );
  return result.path.any((entry) => entry.target == target);
}
