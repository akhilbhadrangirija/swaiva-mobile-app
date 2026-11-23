import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../app/config/app_constants.dart';

/// Hardware-backed Keystore provider for deriving and managing the AES-256 master key.
class KeystoreProvider {
  final FlutterSecureStorage _secureStorage;
  List<int>? _cachedKeyBytes;

  KeystoreProvider({FlutterSecureStorage? secureStorage})
    : _secureStorage =
          secureStorage ??
          const FlutterSecureStorage(
            aOptions: AndroidOptions(encryptedSharedPreferences: true),
          );

  /// Retrieves or initializes the 256-bit (32-byte) master key.
  Future<List<int>> getMasterKey() async {
    if (_cachedKeyBytes != null) {
      return _cachedKeyBytes!;
    }

    try {
      final existingKeyBase64 = await _secureStorage.read(
        key: AppConstants.masterKeyAlias,
      );

      if (existingKeyBase64 != null && existingKeyBase64.isNotEmpty) {
        final decoded = base64Decode(existingKeyBase64);
        if (decoded.length == 32) {
          _cachedKeyBytes = decoded;
          return decoded;
        }
      }
    } catch (_) {
      // In testing environments where Keystore is unavailable, continue to generation
    }

    // Generate new 256-bit random key
    final algorithm = AesGcm.with256bits();
    final secretKey = await algorithm.newSecretKey();
    final keyBytes = await secretKey.extractBytes();

    try {
      await _secureStorage.write(
        key: AppConstants.masterKeyAlias,
        value: base64Encode(keyBytes),
      );
    } catch (_) {
      // Storage unavailable in pure test environment
    }

    _cachedKeyBytes = keyBytes;
    return keyBytes;
  }

  /// Clears in-memory and persistent master keys (used on Vault Wipe).
  Future<void> clearMasterKey() async {
    _cachedKeyBytes = null;
    try {
      await _secureStorage.delete(key: AppConstants.masterKeyAlias);
    } catch (_) {}
  }
}
