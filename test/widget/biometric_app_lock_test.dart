import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_auth/local_auth.dart';
import 'package:swaiva_app/core/database/app_database.dart';
import 'package:swaiva_app/core/security/app_lock_provider.dart';
import 'package:swaiva_app/core/security/biometric_service.dart';
import 'package:swaiva_app/features/privacy_firewall/presentation/lock_screen.dart';
import 'package:swaiva_app/features/privacy_firewall/presentation/privacy_vault_center_screen.dart';
import 'package:swaiva_app/features/privacy_firewall/presentation/widgets/app_lock_guard.dart';
import 'package:swaiva_app/features/vault/presentation/vault_providers.dart';
import 'package:swaiva_app/shared/widgets/swaiva_logo.dart';

class MockLocalAuth extends Fake implements LocalAuthentication {
  bool shouldSucceed = true;

  @override
  Future<bool> get canCheckBiometrics async => true;

  @override
  Future<bool> isDeviceSupported() async => true;

  @override
  Future<bool> authenticate({
    required String localizedReason,
    Iterable<dynamic> authMessages = const [],
    AuthenticationOptions options = const AuthenticationOptions(),
  }) async {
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
  group('LockScreen Widget Tests', () {
    late MockLocalAuth mockAuth;
    late FakeSecureStorage fakeStorage;
    late BiometricService bioService;

    setUp(() {
      mockAuth = MockLocalAuth();
      fakeStorage = FakeSecureStorage();
      bioService = BiometricService(
        localAuth: mockAuth,
        secureStorage: fakeStorage,
      );
    });

    testWidgets('renders all lock screen visual components matching spec', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            biometricServiceProvider.overrideWithValue(bioService),
            appLockProvider.overrideWith(
              (ref) => AppLockNotifier(bioService, initialLocked: true),
            ),
          ],
          child: const MaterialApp(
            home: LockScreen(autoAuthenticateOnMount: false),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify Swaiva logo is present
      expect(find.byType(SwaivaLogo), findsOneWidget);

      // Verify "Swaiva is locked." title
      expect(
        find.textContaining('Swaiva is', findRichText: true),
        findsOneWidget,
      );
      expect(
        find.textContaining('locked.', findRichText: true),
        findsOneWidget,
      );

      // Verify encryption explanation
      expect(
        find.text(
          'Your vault is encrypted on this phone. Unlock with your fingerprint or device PIN.',
        ),
        findsOneWidget,
      );

      // Verify fingerprint icon button and touch to unlock label
      expect(find.byIcon(Icons.fingerprint), findsOneWidget);
      expect(find.text('TOUCH TO UNLOCK'), findsOneWidget);
    });

    testWidgets('tap on fingerprint unlocks when authentication succeeds', (
      WidgetTester tester,
    ) async {
      mockAuth.shouldSucceed = true;

      final notifier = AppLockNotifier(bioService, initialLocked: true);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            biometricServiceProvider.overrideWithValue(bioService),
            appLockProvider.overrideWith((ref) => notifier),
          ],
          child: const MaterialApp(
            home: LockScreen(autoAuthenticateOnMount: false),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(notifier.state.isLocked, isTrue);

      // Tap fingerprint button
      await tester.tap(find.byIcon(Icons.fingerprint));
      await tester.pumpAndSettle();

      expect(notifier.state.isLocked, isFalse);
    });

    testWidgets('shows error feedback when authentication fails', (
      WidgetTester tester,
    ) async {
      mockAuth.shouldSucceed = false;

      final notifier = AppLockNotifier(bioService, initialLocked: true);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            biometricServiceProvider.overrideWithValue(bioService),
            appLockProvider.overrideWith((ref) => notifier),
          ],
          child: const MaterialApp(
            home: LockScreen(autoAuthenticateOnMount: false),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Tap fingerprint button
      await tester.tap(find.byIcon(Icons.fingerprint));
      await tester.pumpAndSettle();

      expect(notifier.state.isLocked, isTrue);
      expect(
        find.text(
          'Authentication failed. Touch fingerprint icon to try again.',
        ),
        findsOneWidget,
      );
    });
  });

  group('AppLockGuard Widget Tests', () {
    late MockLocalAuth mockAuth;
    late FakeSecureStorage fakeStorage;
    late BiometricService bioService;

    setUp(() {
      mockAuth = MockLocalAuth();
      fakeStorage = FakeSecureStorage();
      bioService = BiometricService(
        localAuth: mockAuth,
        secureStorage: fakeStorage,
      );
    });

    testWidgets('shields underlying content when vault is locked', (
      WidgetTester tester,
    ) async {
      bool buttonClicked = false;
      final notifier = AppLockNotifier(bioService, initialLocked: true);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            biometricServiceProvider.overrideWithValue(bioService),
            appLockProvider.overrideWith((ref) => notifier),
          ],
          child: MaterialApp(
            home: AppLockGuard(
              child: Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () => buttonClicked = true,
                    child: const Text('Confidential Health Records'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify Lock Screen is displayed on top
      expect(find.byType(LockScreen), findsOneWidget);
      expect(find.text('TOUCH TO UNLOCK'), findsOneWidget);

      // Tapping the underlying button area should be blocked by lock screen
      await tester.tap(find.text('TOUCH TO UNLOCK'));
      expect(buttonClicked, isFalse);
    });

    testWidgets('reveals underlying content when vault is unlocked', (
      WidgetTester tester,
    ) async {
      final notifier = AppLockNotifier(bioService, initialLocked: false);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            biometricServiceProvider.overrideWithValue(bioService),
            appLockProvider.overrideWith((ref) => notifier),
          ],
          child: MaterialApp(
            home: AppLockGuard(
              child: Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () {},
                    child: const Text('Confidential Health Records'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Lock Screen is not visible
      expect(find.byType(LockScreen), findsNothing);
      expect(find.text('Confidential Health Records'), findsOneWidget);
    });
  });

  group('PrivacyVaultCenterScreen App Lock Settings Tests', () {
    late AppDatabase testDb;
    late MockLocalAuth mockAuth;
    late FakeSecureStorage fakeStorage;
    late BiometricService bioService;

    setUp(() {
      testDb = AppDatabase.openInMemory();
      mockAuth = MockLocalAuth();
      fakeStorage = FakeSecureStorage();
      bioService = BiometricService(
        localAuth: mockAuth,
        secureStorage: fakeStorage,
      );
    });

    tearDown(() {
      testDb.dispose();
    });

    testWidgets(
      'Biometric App Lock row displays, toggles, and provides lock now option',
      (WidgetTester tester) async {
        final notifier = AppLockNotifier(
          bioService,
          initialLocked: false,
          initialEnabled: true,
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              databaseProvider.overrideWithValue(testDb),
              biometricServiceProvider.overrideWithValue(bioService),
              appLockProvider.overrideWith((ref) => notifier),
            ],
            child: const MaterialApp(home: PrivacyVaultCenterScreen()),
          ),
        );
        await tester.pumpAndSettle();

        // Verify Biometric App Lock row exists
        expect(find.text('Biometric App Lock'), findsOneWidget);
        expect(find.text('Fingerprint or PIN'), findsOneWidget);

        // Verify "Lock vault now" exists when enabled
        await tester.ensureVisible(find.text('Lock vault now'));
        expect(find.text('Lock vault now'), findsOneWidget);

        // Tap "Lock vault now"
        await tester.tap(find.text('Lock vault now'));
        await tester.pump();
        expect(notifier.state.isLocked, isTrue);

        // Unlock for rest of test
        notifier.unlockForTesting();
        await tester.pump();

        // Toggle off Biometric App Lock
        await tester.ensureVisible(find.text('Biometric App Lock'));
        await tester.tap(find.text('Biometric App Lock'));
        await tester.pumpAndSettle();

        expect(notifier.state.isEnabled, isFalse);
        expect(find.text('Biometric App Lock disabled'), findsOneWidget);
        // "Lock vault now" should be hidden when app lock is disabled
        expect(find.text('Lock vault now'), findsNothing);

        // Toggle back on
        await tester.ensureVisible(find.text('Biometric App Lock'));
        await tester.tap(find.text('Biometric App Lock'));
        await tester.pumpAndSettle();

        expect(notifier.state.isEnabled, isTrue);
        expect(find.text('Biometric App Lock enabled'), findsOneWidget);
        expect(find.text('Lock vault now'), findsOneWidget);
      },
    );
  });
}
