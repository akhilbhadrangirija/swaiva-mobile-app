import 'dart:convert';

import 'package:sqlite3/sqlite3.dart';

import '../security/pii_scrubber.dart';
import '../normalizer/legacy_codes.dart';

/// Versioned schema migrations on `PRAGMA user_version`.
///
/// Version 0 is the prototype schema (created with `CREATE TABLE IF NOT
/// EXISTS` by `AppDatabase`). Fresh installs and upgraded installs run the
/// same steps, so there is one code path.
///
/// Each step runs in its own transaction and bumps `user_version` inside it;
/// any error rolls the step back and is rethrown, leaving the DB at the last
/// good version. Nothing is ever wiped.
class Migrator {
  Migrator._();

  /// Tables that carry a `profile_id` column (privacy invariant 5).
  /// `app_settings` is app-wide (onboarding flag, preferences) and has none.
  static const List<String> profileScopedTables = [
    'documents',
    'observations',
    'medications',
    'clinical_events',
    'chat_messages',
    'cloud_consent_logs',
  ];

  static final List<void Function(Database db, int now)> _steps = [
    _v1ProfilesConsentsSendLog,
    _v2ProfileIdColumns,
    _v3ReportTextFts,
    _v4SingleOwner,
    _v5FamilyAlerts,
    _v6DictionaryCodes,
  ];

  /// `app_settings` key holding vault paths whose rows v4 deleted. The files
  /// are removed after the vault opens (`VaultOrphans.sweep`), since a
  /// migration only touches SQLite.
  static const String vaultOrphansKey = 'vault_orphans';

  static int get latestVersion => _steps.length;

  static int currentVersion(Database db) =>
      db.select('PRAGMA user_version').first.values.first as int;

  /// Runs every pending step. Returns the versions that were applied.
  static List<int> migrate(Database db, {DateTime? now}) {
    final ts = (now ?? DateTime.now()).millisecondsSinceEpoch;
    final applied = <int>[];
    var version = currentVersion(db);
    if (version > latestVersion) {
      throw StateError(
        'Database schema v$version is newer than this app (v$latestVersion)',
      );
    }
    if (version == latestVersion) return applied;

    // SQLite refuses `ADD COLUMN ... DEFAULT 1 REFERENCES ...` on non-empty
    // tables while foreign keys are enforced, and the pragma cannot change
    // inside a transaction. So enforcement is lifted around the steps and
    // integrity is checked explicitly before each commit instead.
    final fkWasOn =
        db.select('PRAGMA foreign_keys').first.values.first as int == 1;
    db.execute('PRAGMA foreign_keys = OFF;');
    try {
      while (version < latestVersion) {
        final target = version + 1;
        db.execute('BEGIN IMMEDIATE;');
        try {
          _steps[version](db, ts);
          final violations = db.select('PRAGMA foreign_key_check;');
          if (violations.isNotEmpty) {
            throw StateError(
              'Migration v$target left ${violations.length} foreign key violations',
            );
          }
          db.execute('PRAGMA user_version = $target;');
          db.execute('COMMIT;');
        } catch (_) {
          db.execute('ROLLBACK;');
          rethrow;
        }
        applied.add(target);
        version = target;
      }
    } finally {
      if (fkWasOn) db.execute('PRAGMA foreign_keys = ON;');
    }
    return applied;
  }

  // ---------------------------------------------------------------------------
  // v1: profiles, consents (append-only), send_log (no payload column)
  // ---------------------------------------------------------------------------
  static void _v1ProfilesConsentsSendLog(Database db, int now) {
    db.execute('''
      CREATE TABLE IF NOT EXISTS profiles (
        id INTEGER PRIMARY KEY,
        display_name TEXT NOT NULL,
        relation TEXT NOT NULL CHECK (relation IN ('self', 'parent')),
        created_at INTEGER NOT NULL
      );
    ''');
    // At most one self and one parent in this build.
    db.execute(
      'CREATE UNIQUE INDEX IF NOT EXISTS idx_profiles_relation ON profiles(relation);',
    );
    db.execute(
      "INSERT OR IGNORE INTO profiles (id, display_name, relation, created_at) "
      "VALUES (1, 'You', 'self', ?);",
      [now],
    );

    db.execute('''
      CREATE TABLE IF NOT EXISTS consents (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        profile_id INTEGER NOT NULL REFERENCES profiles(id),
        purpose TEXT NOT NULL
          CHECK (purpose IN ('read_report', 'explain', 'visit_brief')),
        granted INTEGER NOT NULL CHECK (granted IN (0, 1)),
        notice_version TEXT NOT NULL,
        changed_at INTEGER NOT NULL
      );
    ''');
    db.execute(
      'CREATE INDEX IF NOT EXISTS idx_consents_latest '
      'ON consents(profile_id, purpose, id DESC);',
    );
    createConsentTriggers(db);

    db.execute('''
      CREATE TABLE IF NOT EXISTS send_log (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        profile_id INTEGER NOT NULL REFERENCES profiles(id),
        purpose TEXT NOT NULL
          CHECK (purpose IN ('read_report', 'explain', 'visit_brief')),
        provider TEXT NOT NULL,
        model TEXT NOT NULL,
        fact_count INTEGER NOT NULL,
        chars_sent INTEGER NOT NULL,
        sent_at INTEGER NOT NULL
      );
    ''');
    db.execute(
      'CREATE INDEX IF NOT EXISTS idx_send_log_profile '
      'ON send_log(profile_id, sent_at DESC);',
    );
  }

  /// `consents` keeps history: rows can only be inserted.
  static void createConsentTriggers(Database db) {
    db.execute('''
      CREATE TRIGGER IF NOT EXISTS consents_no_update BEFORE UPDATE ON consents
      BEGIN SELECT RAISE(ABORT, 'consents is append-only'); END;
    ''');
    db.execute('''
      CREATE TRIGGER IF NOT EXISTS consents_no_delete BEFORE DELETE ON consents
      BEGIN SELECT RAISE(ABORT, 'consents is append-only'); END;
    ''');
  }

  // ---------------------------------------------------------------------------
  // v2: profile_id on every existing record table; existing rows -> profile 1
  // ---------------------------------------------------------------------------
  static void _v2ProfileIdColumns(Database db, int now) {
    for (final table in profileScopedTables) {
      if (!_hasColumn(db, table, 'profile_id')) {
        // ADD COLUMN with a constant default is metadata-only: every existing
        // row reads as profile 1 (self) without rewriting the table.
        db.execute(
          'ALTER TABLE $table ADD COLUMN profile_id INTEGER NOT NULL '
          'DEFAULT 1 REFERENCES profiles(id);',
        );
      }
    }
    db.execute(
      'CREATE INDEX IF NOT EXISTS idx_docs_profile '
      'ON documents(profile_id, report_date DESC);',
    );
    db.execute(
      'CREATE INDEX IF NOT EXISTS idx_obs_profile_code_date '
      'ON observations(profile_id, canonical_code, observed_at DESC);',
    );
    db.execute(
      'CREATE INDEX IF NOT EXISTS idx_obs_profile_doc '
      'ON observations(profile_id, doc_id);',
    );
    db.execute(
      'CREATE INDEX IF NOT EXISTS idx_chat_profile_session '
      'ON chat_messages(profile_id, session_id, created_at ASC);',
    );
  }

  // ---------------------------------------------------------------------------
  // v3: report_text (FTS5) with scrubbed text, replacing unscrubbed ocr_fts
  // ---------------------------------------------------------------------------
  static void _v3ReportTextFts(Database db, int now) {
    db.execute('''
      CREATE VIRTUAL TABLE IF NOT EXISTS report_text USING fts5(
        report_id UNINDEXED,
        profile_id UNINDEXED,
        body
      );
    ''');
    final hasOld = db
        .select("SELECT 1 FROM sqlite_master WHERE name = 'ocr_fts'")
        .isNotEmpty;
    if (!hasOld) return;
    // The prototype indexed raw OCR text. Each row is scrubbed in Dart and
    // takes the profile of its document; rows without a document are dropped.
    final rows = db.select('''
      SELECT f.doc_id AS doc_id, f.raw_text AS raw_text, d.profile_id AS profile_id
      FROM ocr_fts f JOIN documents d ON d.id = f.doc_id
    ''');
    final insert = db.prepare(
      'INSERT INTO report_text (report_id, profile_id, body) VALUES (?, ?, ?)',
    );
    try {
      for (final r in rows) {
        final body = PiiScrubber.scrubRawText((r['raw_text'] as String?) ?? '');
        if (body.trim().isEmpty) continue;
        insert.execute([r['doc_id'], r['profile_id'], body]);
      }
    } finally {
      insert.close();
    }
    db.execute('DROP TABLE ocr_fts;');
  }

  // v4: one owner per phone (pairing demo plan, phase 1). The second
  // profile's rows, consents, send log and profile row are deleted; its
  // vault files are queued for deletion. profile_id stays, fixed to 1.
  static void _v4SingleOwner(Database db, int now) {
    const removed = 2; // the former parent profile id
    final paths = db
        .select(
          'SELECT encrypted_file_path FROM documents WHERE profile_id = ?',
          [removed],
        )
        .map((r) => r['encrypted_file_path'] as String?)
        .whereType<String>()
        .where((p) => p.isNotEmpty)
        .toList();
    if (paths.isNotEmpty) {
      final old = db.select(
        'SELECT value FROM app_settings WHERE key = ?',
        [vaultOrphansKey],
      );
      final queued = <String>{
        if (old.isNotEmpty)
          ...(jsonDecode(old.first['value'] as String) as List).cast<String>(),
        ...paths,
      };
      db.execute(
        'INSERT OR REPLACE INTO app_settings (key, value) VALUES (?, ?)',
        [vaultOrphansKey, jsonEncode(queued.toList())],
      );
    }
    for (final table in [
      'observations',
      'medications',
      'clinical_events',
      'chat_messages',
      'cloud_consent_logs',
      'send_log',
      'report_text',
      'documents',
    ]) {
      db.execute('DELETE FROM $table WHERE profile_id = ?', [removed]);
    }
    // consents is append-only; this one-off removal lifts the triggers inside
    // the migration's transaction and puts them back.
    db.execute('DROP TRIGGER IF EXISTS consents_no_update;');
    db.execute('DROP TRIGGER IF EXISTS consents_no_delete;');
    db.execute('DELETE FROM consents WHERE profile_id = ?', [removed]);
    createConsentTriggers(db);
    db.execute('DELETE FROM profiles WHERE id = ?', [removed]);
    db.execute("DELETE FROM app_settings WHERE key = 'active_profile_id';");
  }

  // v5: family alerts (pairing demo plan, phase 4). `share_alerts` joins the
  // consent and send_log purposes (SQLite cannot alter a CHECK, so both
  // tables are rebuilt with their rows), plus two local tables: the pair
  // (one per phone; the other person's name stays here) and the inbox.
  static void _v5FamilyAlerts(Database db, int now) {
    const purposes =
        "('read_report', 'explain', 'visit_brief', 'share_alerts')";
    db.execute('DROP TRIGGER IF EXISTS consents_no_update;');
    db.execute('DROP TRIGGER IF EXISTS consents_no_delete;');
    db.execute('''
      CREATE TABLE consents_v5 (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        profile_id INTEGER NOT NULL REFERENCES profiles(id),
        purpose TEXT NOT NULL CHECK (purpose IN $purposes),
        granted INTEGER NOT NULL CHECK (granted IN (0, 1)),
        notice_version TEXT NOT NULL,
        changed_at INTEGER NOT NULL
      );
    ''');
    db.execute('INSERT INTO consents_v5 SELECT id, profile_id, purpose, '
        'granted, notice_version, changed_at FROM consents;');
    db.execute('DROP TABLE consents;');
    db.execute('ALTER TABLE consents_v5 RENAME TO consents;');
    db.execute(
      'CREATE INDEX IF NOT EXISTS idx_consents_latest '
      'ON consents(profile_id, purpose, id DESC);',
    );
    createConsentTriggers(db);

    db.execute('''
      CREATE TABLE send_log_v5 (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        profile_id INTEGER NOT NULL REFERENCES profiles(id),
        purpose TEXT NOT NULL CHECK (purpose IN $purposes),
        provider TEXT NOT NULL,
        model TEXT NOT NULL,
        fact_count INTEGER NOT NULL,
        chars_sent INTEGER NOT NULL,
        sent_at INTEGER NOT NULL
      );
    ''');
    db.execute('INSERT INTO send_log_v5 SELECT id, profile_id, purpose, '
        'provider, model, fact_count, chars_sent, sent_at FROM send_log;');
    db.execute('DROP TABLE send_log;');
    db.execute('ALTER TABLE send_log_v5 RENAME TO send_log;');
    db.execute(
      'CREATE INDEX IF NOT EXISTS idx_send_log_profile '
      'ON send_log(profile_id, sent_at DESC);',
    );

    db.execute('''
      CREATE TABLE IF NOT EXISTS family_pair (
        id INTEGER PRIMARY KEY CHECK (id = 1),
        pair_id TEXT NOT NULL,
        peer_uid TEXT NOT NULL,
        role TEXT NOT NULL CHECK (role IN ('inviter', 'joiner')),
        peer_name TEXT NOT NULL DEFAULT '',
        paired_at INTEGER NOT NULL
      );
    ''');
    db.execute('''
      CREATE TABLE IF NOT EXISTS family_inbox (
        id TEXT PRIMARY KEY,
        pair_id TEXT NOT NULL,
        report_label TEXT NOT NULL,
        relative_date TEXT NOT NULL,
        items_json TEXT NOT NULL,
        received_at INTEGER NOT NULL,
        is_read INTEGER NOT NULL DEFAULT 0 CHECK (is_read IN (0, 1))
      );
    ''');
  }

  static bool _hasColumn(Database db, String table, String column) => db
      .select('PRAGMA table_info($table)')
      .any((row) => row['name'] == column);

  // v6: test codes from the prototype's demo data that are not in the
  // biomarker dictionary are renamed to the dictionary code, so demo rows
  // and imported rows form one series and Ask finds them (D-032).
  static void _v6DictionaryCodes(Database db, int now) {
    for (final e in LegacyCodes.toDictionary.entries) {
      db.execute(
        'UPDATE observations SET canonical_code = ? WHERE canonical_code = ?',
        [e.value, e.key],
      );
    }
  }
}
