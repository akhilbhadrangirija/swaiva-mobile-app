import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_typography.dart';
import '../../../core/security/app_lock_provider.dart';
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

    return Material(
      color: Colors.transparent,
      child: Container(
        width: double.infinity,
        height: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 30),
        decoration: const BoxDecoration(
          color: AppColors.ink,
          gradient: RadialGradient(
            center: Alignment(0.0, -0.24), // Circle at 50% 38%
            radius: 0.65,
            colors: [
              Color(0x403479B9), // rgba(52, 121, 185, 0.25)
              AppColors.ink,
            ],
            stops: [0.0, 0.7],
          ),
        ),
        child: SafeArea(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Spacer(flex: 2),

              // Vector Swaiva atomic/orbital logo
              const SwaivaLogo(size: 46, color: AppColors.blue),
              const SizedBox(height: 18),

              // Title: "Swaiva is locked."
              RichText(
                textAlign: TextAlign.center,
                text: const TextSpan(
                  style: TextStyle(
                    fontFamily: AppTypography.fontSans,
                    fontSize: 28,
                    fontWeight: FontWeight.w500,
                    color: AppColors.bright,
                    letterSpacing: -1.2,
                  ),
                  children: [
                    TextSpan(text: 'Swaiva is '),
                    TextSpan(
                      text: 'locked.',
                      style: TextStyle(
                        fontStyle: FontStyle.italic,
                        fontWeight: FontWeight.w400,
                        color: Color(0xFF89C6FF),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),

              // Description
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 260),
                child: const Text(
                  'Your vault is encrypted on this phone. Unlock with your fingerprint or device PIN.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: AppTypography.fontSans,
                    fontSize: 14,
                    height: 1.5,
                    color: Color(0xFF8CA0B1),
                  ),
                ),
              ),

              const SizedBox(height: 28),

              // Biometric Fingerprint Action Button & Label
              Semantics(
                button: true,
                label: 'Unlock with fingerprint or PIN',
                child: InkWell(
                  onTap: lockState.isAuthenticating ? null : _triggerUnlock,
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
                              color: const Color(
                                0x146FB1FF,
                              ), // rgba(111, 177, 255, 0.08)
                              border: Border.all(
                                color: const Color(
                                  0x4D6FB1FF,
                                ), // rgba(111, 177, 255, 0.3)
                                width: 1.2,
                              ),
                              boxShadow: const [
                                BoxShadow(
                                  color: Color(
                                    0x336FB1FF,
                                  ), // rgba(111, 177, 255, 0.2)
                                  blurRadius: 36,
                                  spreadRadius: 2,
                                ),
                              ],
                            ),
                            child: Center(
                              child: lockState.isAuthenticating
                                  ? const SizedBox(
                                      width: 28,
                                      height: 28,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: AppColors.blue,
                                      ),
                                    )
                                  : const Icon(
                                      Icons.fingerprint,
                                      size: 34,
                                      color: AppColors.blue,
                                    ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'TOUCH TO UNLOCK',
                          style: AppTypography.eyebrow,
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              // Optional error feedback
              if (lockState.errorMessage != null) ...[
                const SizedBox(height: 16),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Text(
                    lockState.errorMessage!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontFamily: AppTypography.fontSans,
                      fontSize: 12,
                      color: Color(0xFFFFB0A0),
                    ),
                  ),
                ),
              ],

              const Spacer(flex: 3),
            ],
          ),
        ),
      ),
    );
  }
}
