import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_typography.dart';
import '../../../app/theme/swaiva_colors.dart';
import '../../../core/security/app_lock_provider.dart';
import '../../../shared/widgets/sw_components.dart';

/// Full-screen lock guard. Shields all records behind the phone's
/// fingerprint / PIN (D-037: no screen lock on the phone means no lock).
class LockScreen extends ConsumerStatefulWidget {
  final bool autoAuthenticateOnMount;

  const LockScreen({super.key, this.autoAuthenticateOnMount = false});

  @override
  ConsumerState<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends ConsumerState<LockScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseController;
  late final Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    );

    _scaleAnimation = Tween<double>(begin: 1.0, end: 1.06).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );

    if (widget.autoAuthenticateOnMount) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _triggerUnlock();
        }
      });
    }
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  Future<void> _triggerUnlock() async {
    await ref.read(appLockProvider.notifier).authenticate();
  }

  @override
  Widget build(BuildContext context) {
    final lockState = ref.watch(appLockProvider);

    if (lockState.isAuthenticating) {
      if (!_pulseController.isAnimating) {
        _pulseController.repeat(reverse: true);
      }
    } else {
      if (_pulseController.isAnimating) {
        _pulseController.stop();
        _pulseController.reset();
      }
    }

    final c = context.sw;
    final busy = lockState.isAuthenticating;
    return Material(
      color: c.ground,
      child: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: const Alignment(0.0, -0.9),
            radius: 0.8,
            colors: [c.heroGlow, c.heroGlow.withValues(alpha: 0)],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(28, 24, 28, 24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 380),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'SWAIVA',
                      style: AppTypography.wordmark.copyWith(color: c.title),
                    ),
                    const SizedBox(height: 48),
                    Semantics(
                      button: true,
                      label: 'Unlock with fingerprint or PIN',
                      child: InkWell(
                        onTap: busy ? null : _triggerUnlock,
                        customBorder: const CircleBorder(),
                        child: ScaleTransition(
                          scale: busy
                              ? _scaleAnimation
                              : const AlwaysStoppedAnimation(1.0),
                          child: Container(
                            width: 88,
                            height: 88,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: c.highlightSoft,
                            ),
                            child: Center(
                              child: busy
                                  ? SizedBox(
                                      width: 32,
                                      height: 32,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: c.primary,
                                      ),
                                    )
                                  : Icon(
                                      Icons.fingerprint,
                                      size: 44,
                                      color: c.primary,
                                    ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                    Text(
                      'Unlock your Health Memory',
                      style: AppTypography.h1.copyWith(
                        color: c.title,
                        fontSize: 26,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Use your fingerprint or device PIN. Records stay '
                      'encrypted until you do.',
                      style: AppTypography.cardSub.copyWith(
                        fontSize: 14,
                        height: 1.5,
                        color: c.textMuted,
                      ),
                    ),
                    if (lockState.noScreenLock) ...[
                      const SizedBox(height: 24),
                      Container(
                        key: const Key('lock_no_screen_lock_notice'),
                        width: double.infinity,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: c.warnBg,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: c.warnBorder),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'This phone has no screen lock',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: c.warnFg,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'App lock needs a fingerprint, PIN or pattern '
                              'set in Android Settings → Security. Until '
                              'then, anyone holding the phone can open '
                              'Swaiva.',
                              style: TextStyle(
                                fontSize: 13,
                                height: 1.45,
                                color: c.warnFg,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    if (lockState.errorMessage != null) ...[
                      const SizedBox(height: 14),
                      Text(
                        lockState.errorMessage!,
                        style: TextStyle(
                          fontSize: 12.5,
                          height: 1.45,
                          color: c.dangerFg,
                        ),
                      ),
                    ],
                    const SizedBox(height: 28),
                    // With no screen lock, authenticate() opens the vault
                    // without a prompt (D-037), so the same call serves
                    // "Continue without lock". Opening Android settings has
                    // no channel in the app, so that button is not shown.
                    if (lockState.noScreenLock)
                      SwButton.ghost(
                        'Continue without lock',
                        onPressed: busy ? null : _triggerUnlock,
                      )
                    else
                      SwButton(
                        'Unlock',
                        icon: Icons.fingerprint,
                        onPressed: busy ? null : _triggerUnlock,
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
