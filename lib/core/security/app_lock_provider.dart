import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'biometric_service.dart';

/// Provider for the singleton instance of BiometricService
final biometricServiceProvider = Provider<BiometricService>((ref) {
  return BiometricService();
});

/// Immutable state representing biometric lock security status
class AppLockState {
  /// Whether biometric app lock is enabled by the user in settings
  final bool isEnabled;

  /// Whether the session is currently locked (shielding patient records)
  final bool isLocked;

  /// Whether an active biometric prompt is currently presented
  final bool isAuthenticating;

  /// User-friendly error message if authentication failed
  final String? errorMessage;

  /// The phone has no screen lock, so the app cannot lock (there would be no
  /// way to unlock). Privacy Center says so and how to set one up.
  final bool noScreenLock;

  const AppLockState({
    required this.isEnabled,
    required this.isLocked,
    this.isAuthenticating = false,
    this.errorMessage,
    this.noScreenLock = false,
  });

  AppLockState copyWith({
    bool? isEnabled,
    bool? isLocked,
    bool? isAuthenticating,
    String? errorMessage,
    bool? noScreenLock,
  }) {
    return AppLockState(
      isEnabled: isEnabled ?? this.isEnabled,
      isLocked: isLocked ?? this.isLocked,
      isAuthenticating: isAuthenticating ?? this.isAuthenticating,
      errorMessage: errorMessage,
      noScreenLock: noScreenLock ?? this.noScreenLock,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AppLockState &&
          runtimeType == other.runtimeType &&
          isEnabled == other.isEnabled &&
          isLocked == other.isLocked &&
          isAuthenticating == other.isAuthenticating &&
          errorMessage == other.errorMessage &&
          noScreenLock == other.noScreenLock;

  @override
  int get hashCode => Object.hash(
        isEnabled,
        isLocked,
        isAuthenticating,
        errorMessage,
        noScreenLock,
      );
}

/// State notifier managing session lock lifecycle and biometric verification
class AppLockNotifier extends StateNotifier<AppLockState> {
  final BiometricService _biometricService;
  DateTime? _lastAuthCompletedTime;

  AppLockNotifier(
    this._biometricService, {
    bool? initialLocked,
    bool? initialEnabled,
  }) : super(
          AppLockState(
            isEnabled: initialEnabled ?? true,
            isLocked: initialLocked ?? true,
          ),
        ) {
    initialize();
  }

  /// Asynchronously loads persistent setting from secure storage
  Future<void> initialize() async {
    final enabled = await _biometricService.isAppLockEnabled();
    final secure = await _biometricService.isDeviceSecure();
    if (!mounted) return;
    state = state.copyWith(
      isEnabled: enabled,
      isLocked: enabled && secure ? state.isLocked : false,
      noScreenLock: !secure,
    );
  }

  /// No screen lock: open the vault instead of showing a prompt that
  /// cannot succeed.
  void _noScreenLock() {
    _biometricService.unlockForTesting();
    state = state.copyWith(
      isLocked: false,
      isAuthenticating: false,
      noScreenLock: true,
      errorMessage: null,
    );
  }

  /// Triggers biometric authentication (fingerprint / face / PIN fallback)
  Future<bool> authenticate({
    String reason = 'Unlock Swaiva Encrypted Vault',
  }) async {
    if (state.isAuthenticating) return false;

    state = state.copyWith(isAuthenticating: true, errorMessage: null);

    if (!await _biometricService.isDeviceSecure()) {
      _noScreenLock();
      return true;
    }

    try {
      final success = await _biometricService.authenticate(reason: reason);
      _lastAuthCompletedTime = DateTime.now();

      if (success) {
        state = state.copyWith(
          isLocked: false,
          isAuthenticating: false,
          errorMessage: null,
        );
        return true;
      } else {
        state = state.copyWith(
          isLocked: true,
          isAuthenticating: false,
          errorMessage: 'Authentication failed. Touch fingerprint icon to try again.',
        );
        return false;
      }
    } on NoScreenLock {
      _lastAuthCompletedTime = DateTime.now();
      _noScreenLock();
      return true;
    } catch (_) {
      _lastAuthCompletedTime = DateTime.now();
      state = state.copyWith(
        isLocked: true,
        isAuthenticating: false,
        errorMessage: 'Authentication error. Touch fingerprint icon to try again.',
      );
      return false;
    }
  }

  /// Updates whether biometric app lock is enabled in settings
  Future<void> setAppLockEnabled(bool enabled) async {
    await _biometricService.setAppLockEnabled(enabled);
    state = state.copyWith(
      isEnabled: enabled,
      isLocked: enabled ? state.isLocked : false,
      errorMessage: null,
    );
  }

  /// App lifecycle hook when app enters background
  void onAppPaused({DateTime? timestamp}) {
    if (state.isAuthenticating) return;
    _biometricService.onAppPaused(timestamp: timestamp);
  }

  /// App lifecycle hook when app returns to foreground
  void onAppResumed() {
    if (!state.isEnabled) return;
    if (state.isAuthenticating) return;
    if (state.noScreenLock) {
      // A screen lock may have been set up meanwhile; lock from then on.
      _biometricService.isDeviceSecure().then((secure) {
        if (mounted && secure) state = state.copyWith(noScreenLock: false);
      });
      return;
    }

    // Ignore resume event immediately following biometric dialog dismissal
    if (_lastAuthCompletedTime != null &&
        DateTime.now().difference(_lastAuthCompletedTime!).inMilliseconds < 2500) {
      return;
    }

    final shouldLock = _biometricService.onAppResumed();
    if (shouldLock) {
      state = state.copyWith(isLocked: true, errorMessage: null);
    }
  }

  /// Manually locks the app session
  void lock() {
    if (state.noScreenLock) return;
    _biometricService.lock();
    state = state.copyWith(isLocked: true, errorMessage: null);
  }

  /// Unlocks session (primarily for testing and programmatic overrides)
  void unlockForTesting() {
    _biometricService.unlockForTesting();
    _lastAuthCompletedTime = null;
    state = state.copyWith(isLocked: false, errorMessage: null);
  }
}

/// Provider managing app lock status across Swaiva
final appLockProvider =
    StateNotifierProvider<AppLockNotifier, AppLockState>((ref) {
  final service = ref.watch(biometricServiceProvider);
  final isTestEnv = Platform.environment.containsKey('FLUTTER_TEST');
  return AppLockNotifier(
    service,
    initialLocked: !isTestEnv,
  );
});
