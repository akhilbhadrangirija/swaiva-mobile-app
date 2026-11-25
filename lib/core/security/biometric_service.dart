import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';

import '../../app/config/app_constants.dart';

/// Biometric authentication and session guard service.
/// Provides hardware biometric verification (Fingerprint / Face ID / PIN fallback)
/// and session auto-lock after 60 seconds in background.
class BiometricService {
  final LocalAuthentication _localAuth;
  final FlutterSecureStorage _secureStorage;
  bool _isLocked = true;
  DateTime? _lastPausedTime;
  bool? _cachedIsEnabled;

  final Future<bool> Function()? _deviceSecureCheck;

  BiometricService({
    LocalAuthentication? localAuth,
    FlutterSecureStorage? secureStorage,
    Future<bool> Function()? deviceSecure,
  })  : _deviceSecureCheck = deviceSecure,
        _localAuth = localAuth ?? LocalAuthentication(),
        _secureStorage = secureStorage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(encryptedSharedPreferences: true),
            );

  bool get isLocked => _isLocked;

  /// Checks whether biometric app lock is enabled by user preference (defaults to true)
  Future<bool> isAppLockEnabled() async {
    if (_cachedIsEnabled != null) {
      return _cachedIsEnabled!;
    }
    try {
      final val = await _secureStorage.read(
        key: AppConstants.biometricLockEnabledKey,
      );
      if (val == null) {
        _cachedIsEnabled = true;
        return true;
      }
      _cachedIsEnabled = val == 'true';
      return _cachedIsEnabled!;
    } catch (_) {
      _cachedIsEnabled ??= true;
      return _cachedIsEnabled!;
    }
  }

  /// Sets whether biometric app lock is enabled
  Future<void> setAppLockEnabled(bool enabled) async {
    _cachedIsEnabled = enabled;
    if (!enabled) {
      _isLocked = false;
    }
    try {
      await _secureStorage.write(
        key: AppConstants.biometricLockEnabledKey,
        value: enabled.toString(),
      );
    } catch (_) {}
  }

  /// Checks if device supports hardware biometrics
  Future<bool> isBiometricsAvailable() async {
    try {
      final canAuthenticateWithBiometrics = await _localAuth.canCheckBiometrics;
      final isDeviceSupported = await _localAuth.isDeviceSupported();
      return canAuthenticateWithBiometrics || isDeviceSupported;
    } on PlatformException {
      return false;
    }
  }

  static const _deviceSecurity = MethodChannel('swaiva/device_security');

  /// Whether the phone has a screen lock (PIN, pattern, password, or a
  /// biometric backed by one). Without one there is nothing to unlock the
  /// app with, so the app lock is skipped. True when it cannot be checked
  /// (tests, other platforms), which keeps the lock as before.
  Future<bool> isDeviceSecure() async {
    if (_deviceSecureCheck != null) return _deviceSecureCheck();
    if (!Platform.isAndroid) return true;
    try {
      return await _deviceSecurity
              .invokeMethod<bool>('isDeviceSecure')
              .timeout(const Duration(seconds: 2), onTimeout: () => true) ??
          true;
    } catch (_) {
      // No channel (tests without a binding, other platforms): keep the lock.
      return true;
    }
  }

  /// local_auth errors that mean the phone has no way to unlock.
  static const noScreenLockErrors = {
    'NotAvailable',
    'PasscodeNotSet',
    'NotEnrolled',
  };

  /// Authenticates using biometrics (Fingerprint / Face) or device PIN/pattern
  Future<bool> authenticate({
    String reason = 'Unlock Swaiva Encrypted Vault',
  }) async {
    try {
      final authenticated = await _localAuth.authenticate(
        localizedReason: reason,
        options: const AuthenticationOptions(
          stickyAuth: true,
          biometricOnly: false, // fallback to device pin/pattern allowed
        ),
      );
      if (authenticated) {
        _isLocked = false;
        _lastPausedTime = null;
      }
      return authenticated;
    } on PlatformException catch (e) {
      if (noScreenLockErrors.contains(e.code)) throw NoScreenLock();
      // In testing environments or when biometrics fail
      return false;
    }
  }

  /// App lifecycle hook: record when app goes to background
  void onAppPaused({DateTime? timestamp}) {
    _lastPausedTime = timestamp ?? DateTime.now();
  }

  /// App lifecycle hook: determine if re-authentication is required on resume
  bool onAppResumed() {
    if (_lastPausedTime == null) {
      // App was not backgrounded; do not lock.
      return false;
    }

    final pausedTime = _lastPausedTime!;
    _lastPausedTime = null; // Reset paused timestamp now that app has resumed

    final elapsedSeconds = DateTime.now()
        .difference(pausedTime)
        .inSeconds;
    if (elapsedSeconds >= AppConstants.biometricLockTimeoutSeconds) {
      _isLocked = true;
      return true;
    }

    return false;
  }

  /// Manually locks the app session
  void lock() {
    _isLocked = true;
  }

  /// Manually unlocks (for tests)
  void unlockForTesting() {
    _isLocked = false;
    _lastPausedTime = null;
  }
}

/// The phone has no screen lock, so authentication cannot happen.
class NoScreenLock implements Exception {
  @override
  String toString() => 'NoScreenLock';
}
