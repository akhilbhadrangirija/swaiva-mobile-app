import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swaiva_app/app/config/app_constants.dart';
import 'package:swaiva_app/core/security/keystore_provider.dart';

const _channel = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  late Map<String, String> store;
  late int writes;
  late bool failReads;

  setUp(() {
    store = {};
    writes = 0;
    failReads = false;
    messenger.setMockMethodCallHandler(_channel, (call) async {
      final args = (call.arguments as Map).cast<String, Object?>();
      final key = args['key'] as String?;
      switch (call.method) {
        case 'read':
          // Let concurrent callers interleave.
          await Future<void>.delayed(const Duration(milliseconds: 5));
          if (failReads) {
            throw PlatformException(code: 'keystore', message: 'locked');
          }
          return store[key];
        case 'write':
          writes++;
          store[key!] = args['value'] as String;
          return null;
        case 'delete':
          store.remove(key);
          return null;
      }
      return null;
    });
  });

  tearDown(() => messenger.setMockMethodCallHandler(_channel, null));

  test('a failed read throws and never overwrites the stored key', () async {
    final original = base64Encode(List<int>.filled(32, 7));
    store[AppConstants.masterKeyAlias] = original;
    failReads = true;

    await expectLater(
      KeystoreProvider().getMasterKey(),
      throwsA(isA<MasterKeyUnavailable>()),
    );
    expect(writes, 0);
    expect(store.values.single, original);
  });

  test('a malformed stored key throws instead of being replaced', () async {
    const alias = AppConstants.masterKeyAlias;
    store[alias] = 'not base64!!';

    await expectLater(
      KeystoreProvider().getMasterKey(),
      throwsA(isA<MasterKeyUnavailable>()),
    );
    expect(writes, 0);
    expect(store[alias], 'not base64!!');
  });

  test('an existing key is read back, not regenerated', () async {
    final first = await KeystoreProvider().getMasterKey();
    writes = 0;
    final second = await KeystoreProvider().getMasterKey();
    expect(second, first);
    expect(writes, 0);
  });

  test('concurrent first calls share one key and one write', () async {
    final provider = KeystoreProvider();
    final keys = await Future.wait([
      provider.getMasterKey(),
      provider.getMasterKey(),
      provider.getMasterKey(),
    ]);
    expect(keys[1], keys[0]);
    expect(keys[2], keys[0]);
    expect(writes, 1);
    expect(base64Decode(store.values.single), keys[0]);
  });
}
