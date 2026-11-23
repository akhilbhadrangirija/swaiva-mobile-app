import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/privacy_firewall/presentation/widgets/app_lock_guard.dart';
import 'config/app_constants.dart';
import 'router/app_router.dart';
import 'theme/app_theme.dart';

/// Root application widget for Swaiva
class SwaivaApp extends ConsumerStatefulWidget {
  final String? initialLocation;

  const SwaivaApp({super.key, this.initialLocation});

  @override
  ConsumerState<SwaivaApp> createState() => _SwaivaAppState();
}

class _SwaivaAppState extends ConsumerState<SwaivaApp> {
  late final GoRouter _router;

  @override
  void initState() {
    super.initState();
    _router = widget.initialLocation != null
        ? createAppRouter(initialLocation: widget.initialLocation!)
        : appRouter;
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: AppConstants.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: ThemeMode.system,
      routerConfig: _router,
      builder: (context, child) {
        return AppLockGuard(child: child ?? const SizedBox.shrink());
      },
    );
  }
}
