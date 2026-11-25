import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_auth/local_auth.dart';
import 'package:swaiva_app/core/security/app_lock_provider.dart';
import 'package:swaiva_app/core/security/biometric_service.dart';

class _Auth extends Fake implements LocalAuthentication {
  String? errorCode;
  int prompts = 0;

  @override
  Future<bool> authenticate({
    required String localizedReason,
    Iterable<dynamic> authMessages = const [],
    AuthenticationOptions options = const AuthenticationOptions(),
  }) async {
    prompts++;
    if (errorCode != null) throw PlatformException(code: errorCode!);
    return true;
  }
}

class _Storage extends Fake implements FlutterSecureStorage {
  @override
  Future<String?> read({
    required String key,
    IOSOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    MacOsOptions? mOptions,
    WindowsOptions? wOptions,
  }) async => null; // app lock on (the default)
}

/// A phone without a screen lock has nothing to unlock the app with, so
/// the lock is skipped instead of trapping the user (D-037).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late bool deviceSecure;
  late _Auth auth;

  setUp(() {
    deviceSecure = false;
    auth = _Auth();
  });

  AppLockNotifier notifier() => AppLockNotifier(
    BiometricService(
      localAuth: auth,
      secureStorage: _Storage(),
      deviceSecure: () async => deviceSecure,
    ),
    initialLocked: true,
    initialEnabled: true,
  );

  test('no screen lock: opens unlocked and says why', () async {
    final n = notifier();
    await n.initialize();
    expect(n.state.isLocked, isFalse);
    expect(n.state.noScreenLock, isTrue);
    expect(n.state.isEnabled, isTrue, reason: 'the setting is kept');
  });

  test('no screen lock: unlocking never shows a prompt', () async {
    final n = notifier();
    expect(await n.authenticate(), isTrue);
    expect(auth.prompts, 0);
    expect(n.state.isLocked, isFalse);
  });

  test('no screen lock: Lock now and resume do not lock', () async {
    final n = notifier();
    await n.initialize();
    n.lock();
    expect(n.state.isLocked, isFalse);
    n.onAppPaused(timestamp: DateTime.now().subtract(const Duration(hours: 1)));
    n.onAppResumed();
    expect(n.state.isLocked, isFalse);
  });

  for (final code in BiometricService.noScreenLockErrors) {
    test('prompt error $code counts as no screen lock', () async {
      deviceSecure = true;
      auth.errorCode = code;
      final n = notifier();
      expect(await n.authenticate(), isTrue);
      expect(n.state.noScreenLock, isTrue);
      expect(n.state.isLocked, isFalse);
    });
  }

  test('with a screen lock the app still locks and prompts', () async {
    deviceSecure = true;
    final n = notifier();
    await n.initialize();
    expect(n.state.isLocked, isTrue);
    expect(n.state.noScreenLock, isFalse);
    expect(await n.authenticate(), isTrue);
    expect(auth.prompts, 1);
  });

  test('a screen lock set up later is noticed on resume', () async {
    final n = notifier();
    await n.initialize();
    deviceSecure = true;
    n.onAppResumed();
    await Future<void>.delayed(Duration.zero);
    expect(n.state.noScreenLock, isFalse);
  });
}
