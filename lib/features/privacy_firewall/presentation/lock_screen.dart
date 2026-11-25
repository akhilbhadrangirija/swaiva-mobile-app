import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_typography.dart';
import '../../../app/theme/swaiva_colors.dart';
import '../../../core/security/app_lock_provider.dart';
import '../../../shared/widgets/sw_components.dart';
import '../../../shared/widgets/swaiva_logo.dart';

/// Full-screen biometric vault lock guard matching the Swaiva design specifications.
/// Shields all confidential medical records, trends, and clinical Q&A behind
/// hardware biometric verification (Fingerprint / Face ID / PIN fallback).
class LockScreen extends ConsumerStatefulWidget {
  final bool autoAuthenticateOnMount;

  const LockScreen({
    super.key,
    this.autoAuthenticateOnMount = false,
  });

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
    return Material(
      color: c.ground,
      child: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: const Alignment(0.0, -0.24),
            radius: 0.7,
            colors: [c.heroGlow, c.heroGlow.withValues(alpha: 0)],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 380),
                child: Container(
                  padding: const EdgeInsets.fromLTRB(22, 28, 22, 24),
                  decoration: BoxDecoration(
                    color: c.surface,
                    borderRadius: BorderRadius.circular(c.radiusHero),
                    border: c.isLight ? null : Border.all(color: c.heroBorder),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SwaivaLogo(size: 46, color: c.title),
                      const SizedBox(height: 18),
                      const Eyebrow('Private health memory'),
                      const SizedBox(height: 10),
                      RichText(
                        textAlign: TextAlign.center,
                        text: TextSpan(
                          style: AppTypography.h1.copyWith(color: c.title),
                          children: [
                            const TextSpan(text: 'Swaiva is '),
                            TextSpan(
                              text: 'locked.',
                              style: TextStyle(
                                fontStyle: FontStyle.italic,
                                fontWeight: FontWeight.w400,
                                color: c.heroEm,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 280),
                        child: Text(
                          'Your vault is encrypted on this phone. Unlock with your fingerprint or device PIN.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13.5,
                            height: 1.55,
                            color: c.textSoft,
                          ),
                        ),
                      ),
                      const SizedBox(height: 24),
                      Semantics(
                        button: true,
                        label: 'Unlock with fingerprint or PIN',
                        child: InkWell(
                          onTap: lockState.isAuthenticating
                              ? null
                              : _triggerUnlock,
                          borderRadius: BorderRadius.circular(24),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 24,
                              vertical: 8,
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                ScaleTransition(
                                  scale: lockState.isAuthenticating
                                      ? _scaleAnimation
                                      : const AlwaysStoppedAnimation(1.0),
                                  child: Container(
                                    width: 74,
                                    height: 74,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: c.isLight
                                          ? c.highlight
                                          : c.highlightSoft,
                                      border: c.isLight
                                          ? null
                                          : Border.all(
                                              color: c.heroBorder,
                                              width: 1.2,
                                            ),
                                    ),
                                    child: Center(
                                      child: lockState.isAuthenticating
                                          ? SizedBox(
                                              width: 28,
                                              height: 28,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                                color: c.isLight
                                                    ? c.onHighlight
                                                    : c.primary,
                                              ),
                                            )
                                          : Icon(
                                              Icons.fingerprint,
                                              size: 34,
                                              color: c.isLight
                                                  ? c.onHighlight
                                                  : c.primary,
                                            ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 12),
                                const Eyebrow('Touch to unlock'),
                              ],
                            ),
                          ),
                        ),
                      ),
                      if (lockState.errorMessage != null) ...[
                        const SizedBox(height: 14),
                        Text(
                          lockState.errorMessage!,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12.5,
                            height: 1.45,
                            color: c.dangerFg,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
