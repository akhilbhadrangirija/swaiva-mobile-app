import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swaiva_app/core/firebase/firebase_bootstrap.dart';

void main() {
  group('FirebaseBootstrap', () {
    test('ready when init and App Check succeed', () async {
      AndroidAppCheckProvider? used;
      final result = await FirebaseBootstrap(
        initializeApp: () async {},
        activateAppCheck: (p) async => used = p,
        isDebug: true,
      ).run();

      expect(result.availability, CloudAvailability.ready);
      expect(result.isReady, isTrue);
      expect(used, isA<AndroidDebugProvider>());
    });

    test('missing Firebase config -> notConfigured, App Check never called',
        () async {
      var appCheckCalled = false;
      final result = await FirebaseBootstrap(
        initializeApp: () async =>
            throw FirebaseException(plugin: 'core', code: 'not-initialized'),
        activateAppCheck: (_) async => appCheckCalled = true,
      ).run();

      expect(result.availability, CloudAvailability.notConfigured);
      expect(result.reason, contains('not-initialized'));
      expect(appCheckCalled, isFalse);
    });

    test('non-Firebase init error also -> notConfigured', () async {
      final result = await FirebaseBootstrap(
        initializeApp: () async => throw StateError('no channel'),
        activateAppCheck: (_) async {},
      ).run();
      expect(result.availability, CloudAvailability.notConfigured);
    });

    test('App Check failure -> failed (cloud path disabled)', () async {
      final result = await FirebaseBootstrap(
        initializeApp: () async {},
        activateAppCheck: (_) async => throw Exception('app check'),
      ).run();
      expect(result.availability, CloudAvailability.failed);
      expect(result.isReady, isFalse);
    });

    test('debug build uses debug provider with dart-define token', () {
      final provider = FirebaseBootstrap(isDebug: true, debugToken: 'tok')
          .androidProvider;
      expect(provider, isA<AndroidDebugProvider>());
      expect((provider as AndroidDebugProvider).debugToken, 'tok');
    });

    test('debug build without token lets the SDK generate one', () {
      final provider =
          FirebaseBootstrap(isDebug: true, debugToken: '').androidProvider;
      expect((provider as AndroidDebugProvider).debugToken, isNull);
    });

    test('release build uses Play Integrity, never the debug provider', () {
      final provider = FirebaseBootstrap(isDebug: false, debugToken: 'tok')
          .androidProvider;
      expect(provider, isA<AndroidPlayIntegrityProvider>());
    });

    test('result reason never echoes exception messages', () async {
      final result = await FirebaseBootstrap(
        initializeApp: () async =>
            throw Exception('fasting glucose 110 for Ravi'),
        activateAppCheck: (_) async {},
      ).run();
      expect(result.reason, isNot(contains('Ravi')));
      expect(result.reason, isNot(contains('110')));
    });
  });
}
