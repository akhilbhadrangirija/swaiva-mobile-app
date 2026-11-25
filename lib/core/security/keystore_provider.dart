import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../app/config/app_constants.dart';

/// Thrown when a master key is stored but cannot be read or decoded. The
/// stored key is left untouched: making a new one would orphan every file
/// already encrypted with it.
class MasterKeyUnavailable implements Exception {
  final String reason;
  const MasterKeyUnavailable(this.reason);
  @override
  String toString() => 'MasterKeyUnavailable: $reason';
}

/// Hardware-backed Keystore provider for deriving and managing the AES-256 master key.
class KeystoreProvider {
  final FlutterSecureStorage _secureStorage;
  List<int>? _cachedKeyBytes;

  /// The first-use load in flight, so concurrent callers share one key.
  Future<List<int>>? _pending;

  KeystoreProvider({FlutterSecureStorage? secureStorage})
    : _secureStorage =
          secureStorage ??
          const FlutterSecureStorage(
            aOptions: AndroidOptions(encryptedSharedPreferences: true),
          );

  /// Retrieves or initializes the 256-bit (32-byte) master key.
  ///
  /// A new key is made only when storage says there is no key. A failed
  /// read or a malformed stored key throws [MasterKeyUnavailable] instead of
  /// overwriting it. Concurrent first calls share one load.
  Future<List<int>> getMasterKey() {
    final cached = _cachedKeyBytes;
    if (cached != null) return Future.value(cached);
    return _pending ??= _load().whenComplete(() => _pending = null);
  }

  Future<List<int>> _load() async {
    String? existingKeyBase64;
    var storageAvailable = true;
    try {
      existingKeyBase64 = await _secureStorage.read(
        key: AppConstants.masterKeyAlias,
      );
    } on MissingPluginException {
      // Pure test environment: no secure storage plugin at all.
      storageAvailable = false;
    } on FlutterError {
      // Pure test environment: no Flutter binding, so no platform channels.
      // The app always initialises the binding before this runs.
      storageAvailable = false;
    } catch (e) {
      throw MasterKeyUnavailable('could not read the stored key ($e)');
    }

    if (existingKeyBase64 != null && existingKeyBase64.isNotEmpty) {
      final List<int> decoded;
      try {
        decoded = base64Decode(existingKeyBase64);
      } on FormatException {
        throw const MasterKeyUnavailable('stored key is not valid base64');
      }
      if (decoded.length != 32) {
        throw const MasterKeyUnavailable('stored key has the wrong length');
      }
      _cachedKeyBytes = decoded;
      return decoded;
    }

    // No key stored yet: generate a new 256-bit random key.
    final algorithm = AesGcm.with256bits();
    final secretKey = await algorithm.newSecretKey();
    final keyBytes = await secretKey.extractBytes();

    if (storageAvailable) {
      await _secureStorage.write(
        key: AppConstants.masterKeyAlias,
        value: base64Encode(keyBytes),
      );
    }

    _cachedKeyBytes = keyBytes;
    return keyBytes;
  }

  /// Clears in-memory and persistent master keys (used on Vault Wipe).
  Future<void> clearMasterKey() async {
    _cachedKeyBytes = null;
    _pending = null;
    try {
      await _secureStorage.delete(key: AppConstants.masterKeyAlias);
    } catch (_) {}
  }
}
