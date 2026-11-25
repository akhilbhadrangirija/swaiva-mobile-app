import 'dart:io';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'keystore_provider.dart';

/// AES-256-GCM Encrypted File Vault for medical documents.
/// Never stores plaintext files or readable tokens on disk.
class EncryptedVault {
  final KeystoreProvider keystoreProvider;
  final AesGcm _aesGcm;
  String? customVaultDir;

  EncryptedVault({required this.keystoreProvider, this.customVaultDir})
    : _aesGcm = AesGcm.with256bits();

  Future<Directory> _getVaultDirectory() async {
    if (customVaultDir != null) {
      final dir = Directory(customVaultDir!);
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      return dir;
    }
    Directory appDir;
    try {
      appDir = await getApplicationDocumentsDirectory()
          .timeout(const Duration(milliseconds: 500));
    } catch (_) {
      appDir = Directory.systemTemp;
    }
    final vaultDir = Directory(p.join(appDir.path, 'swaiva_vault'));
    if (!await vaultDir.exists()) {
      await vaultDir.create(recursive: true);
    }
    return vaultDir;
  }

  /// Encrypts raw bytes with AES-256-GCM and writes binary payload to vault.
  /// Format: [12-byte nonce] + [16-byte MAC tag] + [ciphertext]
  Future<String> encryptAndSaveBytes({
    required List<int> plainBytes,
    required String relativePath,
  }) async {
    final masterKeyBytes = await keystoreProvider.getMasterKey();
    final secretKey = SecretKey(masterKeyBytes);

    final secretBox = await _aesGcm.encrypt(plainBytes, secretKey: secretKey);

    final vaultDir = await _getVaultDirectory();
    final targetFile = File(p.join(vaultDir.path, relativePath));

    if (!await targetFile.parent.exists()) {
      await targetFile.parent.create(recursive: true);
    }

    final builder = BytesBuilder(copy: false)
      ..add(secretBox.nonce) // 12 bytes
      ..add(secretBox.mac.bytes) // 16 bytes
      ..add(secretBox.cipherText);

    await targetFile.writeAsBytes(builder.toBytes(), flush: true);
    return relativePath;
  }

  /// Encrypts an input file and securely deletes the unencrypted source if [deleteSource] is true.
  Future<String> encryptAndSaveFile({
    required File inputFile,
    required String relativePath,
    bool deleteSource = true,
  }) async {
    final bytes = await inputFile.readAsBytes();
    final savedPath = await encryptAndSaveBytes(
      plainBytes: bytes,
      relativePath: relativePath,
    );

    if (deleteSource && await inputFile.exists()) {
      // Securely overwrite before deletion
      await inputFile.writeAsBytes(List.filled(bytes.length, 0));
      await inputFile.delete();
    }

    return savedPath;
  }

  /// Reads encrypted binary from vault, decrypts with AES-256-GCM, and returns plain bytes in memory.
  Future<Uint8List> readAndDecrypt({required String relativePath}) async {
    final vaultDir = await _getVaultDirectory();
    final file = File(p.join(vaultDir.path, relativePath));

    if (!await file.exists()) {
      throw FileSystemException(
        'Encrypted file not found in vault',
        relativePath,
      );
    }

    final encryptedBytes = await file.readAsBytes();
    if (encryptedBytes.length < 28) {
      throw const FormatException(
        'Corrupted encrypted vault file: payload too short',
      );
    }

    // Parse binary format: 12-byte nonce + 16-byte MAC tag + ciphertext
    final nonce = encryptedBytes.sublist(0, 12);
    final macBytes = encryptedBytes.sublist(12, 28);
    final cipherText = encryptedBytes.sublist(28);

    final masterKeyBytes = await keystoreProvider.getMasterKey();
    final secretKey = SecretKey(masterKeyBytes);

    final secretBox = SecretBox(cipherText, nonce: nonce, mac: Mac(macBytes));

    final decrypted = await _aesGcm.decrypt(secretBox, secretKey: secretKey);

    return Uint8List.fromList(decrypted);
  }

  /// Deletes a single encrypted file from the vault.
  Future<void> deleteFile(String relativePath) async {
    final vaultDir = await _getVaultDirectory();
    final file = File(p.join(vaultDir.path, relativePath));
    if (await file.exists()) {
      // Overwrite with zeroes before deleting
      final length = await file.length();
      if (length > 0) {
        await file.writeAsBytes(List.filled(length, 0));
      }
      await file.delete();
    }
  }

  /// Cryptographic Vault Wipe: deletes all files in the vault, then the
  /// master key. The next file gets a fresh key.
  Future<void> wipeVault() async {
    final vaultDir = await _getVaultDirectory();
    if (await vaultDir.exists()) {
      final entities = vaultDir.listSync(recursive: true);
      for (final entity in entities) {
        if (entity is File) {
          final length = await entity.length();
          if (length > 0) {
            await entity.writeAsBytes(List.filled(length, 0));
          }
          await entity.delete();
        }
      }
    }
    // Every file under the old key is gone; drop the key with them.
    await keystoreProvider.clearMasterKey();
  }

  /// Checks if a file exists in the vault.
  Future<bool> fileExists(String relativePath) async {
    final vaultDir = await _getVaultDirectory();
    final file = File(p.join(vaultDir.path, relativePath));
    return file.exists();
  }
}
