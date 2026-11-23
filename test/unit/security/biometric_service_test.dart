import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_auth/local_auth.dart';
import 'package:swaiva_app/app/config/app_constants.dart';
import 'package:swaiva_app/core/security/app_lock_provider.dart';
import 'package:swaiva_app/core/security/biometric_service.dart';

class FakeLocalAuth extends Fake implements LocalAuthentication {
  bool shouldSucceed = true;
  bool canBiometrics = true;
  bool isSupported = true;
  bool throwException = false;

  @override
  Future<bool> get canCheckBiometrics async {
    if (throwException) throw PlatformException(code: 'ERROR');
    return canBiometrics;
  }

  @override
  Future<bool> isDeviceSupported() async {
    if (throwException) throw PlatformException(code: 'ERROR');
    return isSupported;
  }

  @override
  Future<bool> authenticate({
    required String localizedReason,
    Iterable<dynamic> authMessages = const [],
    AuthenticationOptions options = const AuthenticationOptions(),
  }) async {
    if (throwException) throw PlatformException(code: 'AUTH_FAILED');
    return shouldSucceed;
  }
}

class FakeSecureStorage extends Fake implements FlutterSecureStorage {
  final Map<String, String> storage = {};

  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    MacOsOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    return storage[key];
  }

  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    MacOsOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (value != null) {
      storage[key] = value;
    } else {
      storage.remove(key);
    }
  }

  @override
  Future<void> delete({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    MacOsOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    storage.remove(key);
  }
}

void main() {
  group('BiometricService Unit Tests', () {
    late FakeLocalAuth fakeAuth;
    late FakeSecureStorage fakeStorage;
    late BiometricService bioService;

    setUp(() {
      fakeAuth = FakeLocalAuth();
      fakeStorage = FakeSecureStorage();
      bioService = BiometricService(
        localAuth: fakeAuth,
        secureStorage: fakeStorage,
      );
    });

    test('Initial state is locked by default', () {
      expect(bioService.isLocked, isTrue);
    });

    test('unlockForTesting and lock manage session state', () {
      bioService.unlockForTesting();
      expect(bioService.isLocked, isFalse);

      bioService.lock();
      expect(bioService.isLocked, isTrue);
    });

    test('isBiometricsAvailable verifies device capability', () async {
      fakeAuth.canBiometrics = true;
      fakeAuth.isSupported = true;
      expect(await bioService.isBiometricsAvailable(), isTrue);

      fakeAuth.canBiometrics = false;
      fakeAuth.isSupported = true;
      expect(await bioService.isBiometricsAvailable(), isTrue);

      fakeAuth.canBiometrics = false;
      fakeAuth.isSupported = false;
      expect(await bioService.isBiometricsAvailable(), isFalse);

      fakeAuth.throwException = true;
      expect(await bioService.isBiometricsAvailable(), isFalse);
    });

    test('authenticate success unlocks session', () async {
      fakeAuth.shouldSucceed = true;
      expect(bioService.isLocked, isTrue);

      final result = await bioService.authenticate();
      expect(result, isTrue);
      expect(bioService.isLocked, isFalse);
    });

    test('authenticate failure keeps session locked', () async {
      fakeAuth.shouldSucceed = false;
      expect(bioService.isLocked, isTrue);

      final result = await bioService.authenticate();
      expect(result, isFalse);
      expect(bioService.isLocked, isTrue);
    });

    test('authenticate PlatformException handled safely', () async {
      fakeAuth.throwException = true;
      expect(bioService.isLocked, isTrue);

      final result = await bioService.authenticate();
      expect(result, isFalse);
      expect(bioService.isLocked, isTrue);
    });

    test('isAppLockEnabled defaults to true when unset', () async {
      final enabled = await bioService.isAppLockEnabled();
      expect(enabled, isTrue);
    });

    test('setAppLockEnabled false persists and unlocks session', () async {
      await bioService.setAppLockEnabled(false);
      expect(fakeStorage.storage[AppConstants.biometricLockEnabledKey], 'false');
      expect(await bioService.isAppLockEnabled(), isFalse);
      expect(bioService.isLocked, isFalse);
    });

    test('setAppLockEnabled true persists', () async {
      await bioService.setAppLockEnabled(true);
      expect(fakeStorage.storage[AppConstants.biometricLockEnabledKey], 'true');
      expect(await bioService.isAppLockEnabled(), isTrue);
    });

    test('Lifecycle: resume < 60s does not re-lock', () {
      bioService.unlockForTesting();
      expect(bioService.isLocked, isFalse);

      bioService.onAppPaused();
      final relocked = bioService.onAppResumed();
      expect(relocked, isFalse);
      expect(bioService.isLocked, isFalse);
    });

    test('Lifecycle: resume >= 60s re-locks vault session', () {
      bioService.unlockForTesting();
      expect(bioService.isLocked, isFalse);

      // Simulate pausing 65 seconds ago
      final pastTime = DateTime.now().subtract(const Duration(seconds: 65));
      bioService.onAppPaused(timestamp: pastTime);

      final relocked = bioService.onAppResumed();
      expect(relocked, isTrue);
      expect(bioService.isLocked, isTrue);
    });

    test('Lifecycle: resume with no prior pause time does NOT re-lock', () {
      bioService.unlockForTesting();
      expect(bioService.isLocked, isFalse);

      final relocked = bioService.onAppResumed();
      expect(relocked, isFalse);
      expect(bioService.isLocked, isFalse);
    });
  });

  group('AppLockNotifier State Tests', () {
    late FakeLocalAuth fakeAuth;
    late FakeSecureStorage fakeStorage;
    late BiometricService bioService;
    late AppLockNotifier notifier;

    setUp(() {
      fakeAuth = FakeLocalAuth();
      fakeStorage = FakeSecureStorage();
      bioService = BiometricService(
        localAuth: fakeAuth,
        secureStorage: fakeStorage,
      );
      notifier = AppLockNotifier(
        bioService,
        initialLocked: true,
        initialEnabled: true,
      );
    });

    test('Initial state reflects constructor args', () {
      expect(notifier.state.isEnabled, isTrue);
      expect(notifier.state.isLocked, isTrue);
      expect(notifier.state.isAuthenticating, isFalse);
      expect(notifier.state.errorMessage, isNull);
    });

    test('authenticate success updates state to unlocked and prevents resume looping', () async {
      fakeAuth.shouldSucceed = true;
      final success = await notifier.authenticate();
      expect(success, isTrue);
      expect(notifier.state.isLocked, isFalse);
      expect(notifier.state.isAuthenticating, isFalse);
      expect(notifier.state.errorMessage, isNull);

      // Trailing resume event fired by OS when closing biometric prompt must NOT re-lock
      notifier.onAppResumed();
      expect(notifier.state.isLocked, isFalse);
    });

    test('authenticate failure retains locked and sets error message', () async {
      fakeAuth.shouldSucceed = false;
      final success = await notifier.authenticate();
      expect(success, isFalse);
      expect(notifier.state.isLocked, isTrue);
      expect(notifier.state.isAuthenticating, isFalse);
      expect(notifier.state.errorMessage, isNotNull);
    });

    test('lifecycle pause and resume during active authentication are ignored', () async {
      fakeAuth.shouldSucceed = true;

      // Start auth
      final authFuture = notifier.authenticate();
      expect(notifier.state.isAuthenticating, isTrue);

      // System biometric prompt causes pause and resume
      notifier.onAppPaused(timestamp: DateTime.now().subtract(const Duration(seconds: 70)));
      notifier.onAppResumed();

      await authFuture;

      expect(notifier.state.isLocked, isFalse);
      expect(notifier.state.isAuthenticating, isFalse);
    });

    test('setAppLockEnabled toggles enabled state and unlocks if false', () async {
      await notifier.setAppLockEnabled(false);
      expect(notifier.state.isEnabled, isFalse);
      expect(notifier.state.isLocked, isFalse);

      await notifier.setAppLockEnabled(true);
      expect(notifier.state.isEnabled, isTrue);
    });

    test('manual lock and unlockForTesting', () {
      notifier.unlockForTesting();
      expect(notifier.state.isLocked, isFalse);

      notifier.lock();
      expect(notifier.state.isLocked, isTrue);
    });

    test('Lifecycle resume locks when enabled and >=60s passed', () {
      notifier.unlockForTesting();
      expect(notifier.state.isLocked, isFalse);

      final pastTime = DateTime.now().subtract(const Duration(seconds: 65));
      notifier.onAppPaused(timestamp: pastTime);
      notifier.onAppResumed();

      expect(notifier.state.isLocked, isTrue);
    });

    test('Lifecycle resume does not lock when app lock is disabled', () async {
      await notifier.setAppLockEnabled(false);
      notifier.unlockForTesting();
      expect(notifier.state.isLocked, isFalse);

      final pastTime = DateTime.now().subtract(const Duration(seconds: 65));
      notifier.onAppPaused(timestamp: pastTime);
      notifier.onAppResumed();

      expect(notifier.state.isLocked, isFalse);
    });
  });
}
