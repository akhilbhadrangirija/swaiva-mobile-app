import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/family/presentation/family_providers.dart';
import '../features/privacy_firewall/presentation/widgets/app_lock_guard.dart';
import 'config/app_constants.dart';
import 'router/app_router.dart';
import 'theme/app_theme.dart';
import 'theme/appearance.dart';

/// Root application widget for Swaiva
class SwaivaApp extends ConsumerStatefulWidget {
  final String? initialLocation;

  const SwaivaApp({super.key, this.initialLocation});

  @override
  ConsumerState<SwaivaApp> createState() => _SwaivaAppState();
}

class _SwaivaAppState extends ConsumerState<SwaivaApp>
    with WidgetsBindingObserver {
  late final GoRouter _router;

  @override
  void initState() {
    super.initState();
    _router = widget.initialLocation != null
        ? createAppRouter(initialLocation: widget.initialLocation!)
        : appRouter;
    WidgetsBinding.instance.addObserver(this);
    // Pairing demo: anonymous account, push token, waiting alerts.
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => unawaited(FamilyStartup.run(ref)),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(FamilyStartup.syncInbox(ref));
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: AppConstants.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: ref.watch(appearanceProvider).mode,
      routerConfig: _router,
      builder: (context, child) {
        return AppLockGuard(child: child ?? const SizedBox.shrink());
      },
    );
  }
}
