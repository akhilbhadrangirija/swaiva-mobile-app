import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/security/app_lock_provider.dart';
import '../lock_screen.dart';

/// App-wide biometric lifecycle guard.
/// Monitors application lifecycle events (pause, resume) and enforces
/// biometric vault locking on cold start and after 60 seconds in the background.
class AppLockGuard extends ConsumerStatefulWidget {
  final Widget child;

  const AppLockGuard({
    super.key,
    required this.child,
  });

  @override
  ConsumerState<AppLockGuard> createState() => _AppLockGuardState();
}

class _AppLockGuardState extends ConsumerState<AppLockGuard>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final notifier = ref.read(appLockProvider.notifier);
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      notifier.onAppPaused();
    } else if (state == AppLifecycleState.resumed) {
      notifier.onAppResumed();
    }
  }

  @override
  Widget build(BuildContext context) {
    final lockState = ref.watch(appLockProvider);
    final shouldShowLock = lockState.isEnabled && lockState.isLocked;

    return Stack(
      children: [
        // Underlying application UI
        FocusScope(
          canRequestFocus: !shouldShowLock,
          child: IgnorePointer(
            ignoring: shouldShowLock,
            child: widget.child,
          ),
        ),

        // Biometric Lock Screen Overlay
        if (shouldShowLock)
          const Positioned.fill(
            child: LockScreen(autoAuthenticateOnMount: false),
          ),
      ],
    );
  }
}
