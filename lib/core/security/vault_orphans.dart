import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../database/app_database.dart';
import '../database/migrations.dart';
import 'encrypted_vault.dart';

/// Deletes vault files whose rows a migration removed (v4: the former second
/// profile's reports). Runs once after start-up; paths that fail stay queued.
class VaultOrphans {
  VaultOrphans._();

  static Future<int> sweep(AppDatabase db, EncryptedVault vault) async {
    final raw = db.getSetting(Migrator.vaultOrphansKey);
    if (raw == null) return 0;
    final paths = (jsonDecode(raw) as List).cast<String>();
    final left = <String>[];
    var deleted = 0;
    for (final p in paths) {
      try {
        await vault.deleteFile(p);
        deleted++;
      } catch (e) {
        if (kDebugMode) debugPrint('[VaultOrphans] keep: ${e.runtimeType}');
        left.add(p);
      }
    }
    if (left.isEmpty) {
      db.deleteSetting(Migrator.vaultOrphansKey);
    } else {
      db.setSetting(Migrator.vaultOrphansKey, jsonEncode(left));
    }
    return deleted;
  }
}
