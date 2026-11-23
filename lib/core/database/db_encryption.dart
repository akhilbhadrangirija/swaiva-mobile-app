import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:sqlite3/sqlite3.dart';

/// Holds the database key (64 hex chars = 256 bits) outside the database.
abstract class DbKeyStore {
  /// Returns the stored key, or null if none was ever stored. Must THROW
  /// (not return null) when the store cannot be read, so a temporary
  /// keystore failure never leads to a new key replacing a real one.
  Future<String?> read();
  Future<void> write(String hexKey);
  Future<void> delete();
}

/// Production store: the prototype's existing `flutter_secure_storage`
/// (Android Keystore backed), under its own alias so the DB key and the
/// file-vault key are independent.
class SecureStorageDbKeyStore implements DbKeyStore {
  static const String alias = 'swaiva_db_key';
  final FlutterSecureStorage _storage;

  SecureStorageDbKeyStore({FlutterSecureStorage? storage})
    : _storage =
          storage ??
          const FlutterSecureStorage(
            aOptions: AndroidOptions(encryptedSharedPreferences: true),
          );

  @override
  Future<String?> read() => _storage.read(key: alias);

  @override
  Future<void> write(String hexKey) =>
      _storage.write(key: alias, value: hexKey);

  @override
  Future<void> delete() => _storage.delete(key: alias);
}

/// In-memory store for tests.
class MemoryDbKeyStore implements DbKeyStore {
  String? value;
  bool failReads;
  bool dropWrites;
  MemoryDbKeyStore({
    this.value,
    this.failReads = false,
    this.dropWrites = false,
  });

  @override
  Future<String?> read() async {
    if (failReads) throw StateError('keystore unavailable');
    return value;
  }

  @override
  Future<void> write(String hexKey) async {
    if (!dropWrites) value = hexKey;
  }

  @override
  Future<void> delete() async => value = null;
}

enum DbFileState { missing, plaintext, encrypted }

/// How the database ended up opened.
enum DbEncryptionStatus {
  /// Encrypted at rest with SQLite3MultipleCiphers.
  encrypted,

  /// Existing plaintext DB whose encryption failed this launch; data kept,
  /// retried on next launch.
  plaintextPendingEncryption,

  /// Test / fallback in-memory DB.
  inMemory,
}

class DbKeyMissingException implements Exception {
  @override
  String toString() =>
      'DbKeyMissingException: database is encrypted but no key is stored';
}

class OpenedDatabase {
  final Database db;
  final DbEncryptionStatus status;
  const OpenedDatabase(this.db, this.status);
}

/// Opens the app database encrypted, encrypting an existing plaintext file
/// in place after its schema migration.
class EncryptedDbOpener {
  EncryptedDbOpener._();

  static const List<int> _plainHeader = [
    // "SQLite format 3\0"
    0x53, 0x51, 0x4c, 0x69, 0x74, 0x65, 0x20, 0x66,
    0x6f, 0x72, 0x6d, 0x61, 0x74, 0x20, 0x33, 0x00,
  ];

  static final RegExp _hexKey = RegExp(r'^[0-9a-f]{64}$');

  static String backupPathFor(String path) => '$path.pre-encryption.bak';

  static DbFileState detect(String path) {
    final file = File(path);
    if (!file.existsSync() || file.lengthSync() == 0) {
      return DbFileState.missing;
    }
    final raf = file.openSync();
    try {
      final head = raf.readSync(16);
      if (head.length == 16 && listEquals(head, _plainHeader)) {
        return DbFileState.plaintext;
      }
      return DbFileState.encrypted;
    } finally {
      raf.closeSync();
    }
  }

  static String generateHexKey([Random? random]) {
    final rng = random ?? Random.secure();
    final sb = StringBuffer();
    for (var i = 0; i < 32; i++) {
      sb.write(rng.nextInt(256).toRadixString(16).padLeft(2, '0'));
    }
    return sb.toString();
  }

  /// [prepareSchema] creates/migrates the schema on an open handle. It runs
  /// before encryption for a plaintext file, so the migration and the
  /// encryption are separate, verifiable steps.
  static Future<OpenedDatabase> open(
    String path, {
    required DbKeyStore keyStore,
    required void Function(Database db) prepareSchema,
  }) async {
    var key = await keyStore
        .read(); // throws on keystore failure: never regenerate
    _recoverInterruptedEncryption(path, key);
    final state = detect(path);

    if (state == DbFileState.encrypted && key == null) {
      throw DbKeyMissingException();
    }
    if (key == null) {
      key = generateHexKey();
      await keyStore.write(key);
      // Never encrypt with a key we could not persist.
      if (await keyStore.read() != key) {
        throw StateError('Database key could not be stored');
      }
    }
    if (!_hexKey.hasMatch(key)) {
      throw StateError('Stored database key has an invalid format');
    }

    switch (state) {
      case DbFileState.missing:
      case DbFileState.encrypted:
        final db = sqlite3.open(path);
        try {
          _applyKey(db, key);
          prepareSchema(db);
          return OpenedDatabase(db, DbEncryptionStatus.encrypted);
        } catch (_) {
          db.close();
          rethrow;
        }
      case DbFileState.plaintext:
        return _encryptExisting(path, key, prepareSchema);
    }
  }

  /// A leftover backup means a previous launch died between copying and
  /// verifying. Keep the encrypted file only if it fully verifies with the
  /// stored key; otherwise put the plaintext copy back.
  static void _recoverInterruptedEncryption(String path, String? key) {
    final backup = File(backupPathFor(path));
    if (!backup.existsSync()) return;
    var encryptedOk = false;
    if (key != null && detect(path) == DbFileState.encrypted) {
      Database? db;
      try {
        db = sqlite3.open(path);
        _applyKey(db, key);
        encryptedOk =
            db.select('PRAGMA quick_check;').first.values.first == 'ok';
      } catch (_) {
        encryptedOk = false;
      } finally {
        db?.close();
      }
    }
    if (!encryptedOk) backup.copySync(path);
    backup.deleteSync();
  }

  static void _applyKey(Database db, String hexKey) {
    db.execute("PRAGMA hexkey = '$hexKey';");
    // Throws "file is not a database" if the key is wrong.
    db.select('SELECT count(*) FROM sqlite_master;');
  }

  static Map<String, int> _rowCounts(Database db) {
    final tables = db
        .select(
          "SELECT name FROM sqlite_master WHERE type = 'table' "
          "AND name NOT LIKE 'sqlite_%' AND sql NOT LIKE 'CREATE VIRTUAL%' "
          "AND name NOT LIKE '%fts%'",
        )
        .map((r) => r['name'] as String);
    return {
      for (final t in tables)
        t: db.select('SELECT count(*) c FROM "$t"').first['c'] as int,
    };
  }

  static Future<OpenedDatabase> _encryptExisting(
    String path,
    String hexKey,
    void Function(Database db) prepareSchema,
  ) async {
    final backup = backupPathFor(path);

    // 1. Migrate the schema while still plaintext.
    var db = sqlite3.open(path);
    try {
      prepareSchema(db);
      db.execute('PRAGMA wal_checkpoint(TRUNCATE);');
    } catch (_) {
      db.close();
      rethrow; // schema migration rolled back; file unchanged
    }
    final before = _rowCounts(db);
    db.close();

    // 2. Keep a byte copy until the encrypted file is verified.
    File(path).copySync(backup);

    try {
      // 3. Encrypt in place.
      db = sqlite3.open(path);
      db.execute("PRAGMA hexrekey = '$hexKey';");
      db.close();

      // 4. Verify: header no longer plaintext, opens with key, same data.
      if (detect(path) != DbFileState.encrypted) {
        throw StateError('Database is still plaintext after rekey');
      }
      db = sqlite3.open(path);
      _applyKey(db, hexKey);
      final check = db.select('PRAGMA quick_check;').first.values.first;
      if (check != 'ok') throw StateError('quick_check failed: $check');
      final after = _rowCounts(db);
      if (!mapEquals(before, after)) {
        throw StateError('Row counts changed during encryption');
      }
      File(backup).deleteSync();
      return OpenedDatabase(db, DbEncryptionStatus.encrypted);
    } catch (e) {
      // Restore the plaintext copy and keep the user's data usable;
      // encryption is retried on the next launch.
      try {
        db.close();
      } catch (_) {}
      File(backup).copySync(path);
      File(backup).deleteSync();
      debugPrint('[DB] encryption deferred: ${e.runtimeType}');
      final plain = sqlite3.open(path);
      prepareSchema(plain);
      return OpenedDatabase(
        plain,
        DbEncryptionStatus.plaintextPendingEncryption,
      );
    }
  }
}
