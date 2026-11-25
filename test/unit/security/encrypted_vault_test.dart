import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:swaiva_app/core/security/encrypted_vault.dart';
import 'package:swaiva_app/core/security/keystore_provider.dart';

void main() {
  late Directory tempDir;
  late KeystoreProvider keystoreProvider;
  late EncryptedVault encryptedVault;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('swaiva_vault_test_');
    keystoreProvider = KeystoreProvider();
    encryptedVault = EncryptedVault(
      keystoreProvider: keystoreProvider,
      customVaultDir: tempDir.path,
    );
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('KeystoreProvider derives 32-byte AES-256 master key', () async {
    final key = await keystoreProvider.getMasterKey();
    expect(key.length, 32);
  });

  test(
    'EncryptedVault encrypts and decrypts data cleanly (AES-256-GCM)',
    () async {
      const originalText =
          'Patient Lab Report: HbA1c 6.8%, Fasting Blood Sugar 110 mg/dL';
      final plainBytes = utf8.encode(originalText);
      const relativePath = 'docs/report_1.enc';

      // Encrypt and save
      final savedPath = await encryptedVault.encryptAndSaveBytes(
        plainBytes: plainBytes,
        relativePath: relativePath,
      );
      expect(savedPath, relativePath);

      // Verify raw file on disk is encrypted (zero plaintext strings)
      final file = File('${tempDir.path}/$relativePath');
      expect(await file.exists(), isTrue);
      final rawDiskBytes = await file.readAsBytes();
      expect(rawDiskBytes.length, greaterThan(28));
      final rawDiskString = String.fromCharCodes(rawDiskBytes);
      expect(rawDiskString.contains('HbA1c'), isFalse);
      expect(rawDiskString.contains('Patient Lab Report'), isFalse);

      // Decrypt and assert match
      final decryptedBytes = await encryptedVault.readAndDecrypt(
        relativePath: relativePath,
      );
      final decryptedText = utf8.decode(decryptedBytes);
      expect(decryptedText, originalText);
    },
  );

  test('EncryptedVault wipeVault removes all encrypted artifacts', () async {
    final data1 = utf8.encode('Doc 1');
    final data2 = utf8.encode('Doc 2');

    await encryptedVault.encryptAndSaveBytes(
      plainBytes: data1,
      relativePath: 'f1.enc',
    );
    await encryptedVault.encryptAndSaveBytes(
      plainBytes: data2,
      relativePath: 'f2.enc',
    );

    expect(await encryptedVault.fileExists('f1.enc'), isTrue);
    expect(await encryptedVault.fileExists('f2.enc'), isTrue);

    await encryptedVault.wipeVault();

    expect(await encryptedVault.fileExists('f1.enc'), isFalse);
    expect(await encryptedVault.fileExists('f2.enc'), isFalse);
  });

  test('wipeVault drops the master key with the files', () async {
    final before = await keystoreProvider.getMasterKey();
    await encryptedVault.wipeVault();
    final after = await keystoreProvider.getMasterKey();
    expect(after, isNot(equals(before)));
  });
}
