import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:swaiva_app/core/database/app_database.dart';
import 'package:swaiva_app/core/database/migrations.dart';

/// Schema and rows exactly as the prototype (swaiva-app@43625ec) created
/// them: no user_version, no profiles, no profile_id.
void _createPrototypeV0(Database db) {
  db.execute('''
    CREATE TABLE documents (
      id TEXT PRIMARY KEY NOT NULL, title TEXT NOT NULL, doc_type TEXT NOT NULL,
      encrypted_file_path TEXT NOT NULL, mime_type TEXT NOT NULL,
      page_count INTEGER NOT NULL DEFAULT 1, provider_name TEXT, report_date INTEGER,
      imported_at INTEGER NOT NULL, processing_status TEXT NOT NULL, error_message TEXT);
    CREATE TABLE observations (
      id TEXT PRIMARY KEY NOT NULL, doc_id TEXT NOT NULL, canonical_code TEXT NOT NULL,
      raw_test_name TEXT NOT NULL, value_numeric REAL, value_text TEXT NOT NULL, unit TEXT,
      ref_range_low REAL, ref_range_high REAL, ref_range_raw TEXT, abnormal_flag TEXT NOT NULL,
      observed_at INTEGER NOT NULL, page_num INTEGER NOT NULL, bbox_json TEXT NOT NULL,
      confidence REAL NOT NULL, is_user_verified INTEGER NOT NULL DEFAULT 0,
      FOREIGN KEY (doc_id) REFERENCES documents (id) ON DELETE CASCADE);
    CREATE TABLE medications (
      id TEXT PRIMARY KEY NOT NULL, doc_id TEXT NOT NULL, drug_name_raw TEXT NOT NULL,
      generic_name TEXT, dosage TEXT, frequency TEXT, duration_days INTEGER,
      prescribed_at INTEGER NOT NULL, page_num INTEGER NOT NULL, bbox_json TEXT NOT NULL,
      confidence REAL NOT NULL, is_user_verified INTEGER NOT NULL DEFAULT 0,
      FOREIGN KEY (doc_id) REFERENCES documents (id) ON DELETE CASCADE);
    CREATE TABLE clinical_events (
      id TEXT PRIMARY KEY NOT NULL, doc_id TEXT NOT NULL, event_type TEXT NOT NULL,
      summary_text TEXT NOT NULL, event_date INTEGER NOT NULL, page_num INTEGER NOT NULL,
      bbox_json TEXT NOT NULL, confidence REAL NOT NULL,
      FOREIGN KEY (doc_id) REFERENCES documents (id) ON DELETE CASCADE);
    CREATE TABLE cloud_consent_logs (
      id TEXT PRIMARY KEY NOT NULL, timestamp INTEGER NOT NULL,
      destination_provider TEXT NOT NULL, query_intent TEXT NOT NULL,
      disclosed_fields_json TEXT NOT NULL, payload_sha256 TEXT NOT NULL,
      user_decision TEXT NOT NULL);
    CREATE VIRTUAL TABLE ocr_fts USING fts5(doc_id, page_num, raw_text);
    CREATE TABLE chat_messages (
      id TEXT PRIMARY KEY NOT NULL, session_id TEXT NOT NULL, role TEXT NOT NULL,
      content TEXT NOT NULL, engine_type TEXT, citations_json TEXT, trend_json TEXT,
      created_at INTEGER NOT NULL, latency_ms INTEGER, is_deflected INTEGER NOT NULL DEFAULT 0);
    CREATE TABLE app_settings (key TEXT PRIMARY KEY NOT NULL, value TEXT NOT NULL);

    INSERT INTO documents VALUES ('d1','Lipid panel','LAB_REPORT','vault/d1.enc','application/pdf',1,'Fictional Labs',1760000000000,1760000000000,'VERIFIED',NULL);
    INSERT INTO documents VALUES ('d2','Sugar panel','LAB_REPORT','vault/d2.enc','application/pdf',1,'Fictional Labs',1765000000000,1765000000000,'VERIFIED',NULL);
    INSERT INTO observations VALUES ('o1','d1','TOTAL_CHOLESTEROL','Total Cholesterol',195,'195','mg/dL',NULL,200,'< 200','NORMAL',1760000000000,1,'[0,0,1,1]',0.9,0);
    INSERT INTO observations VALUES ('o2','d2','GLUCOSE_FASTING','Fasting Glucose',110,'110','mg/dL',70,100,'70-100','HIGH',1765000000000,1,'[0,0,1,1]',0.9,1);
    INSERT INTO medications VALUES ('m1','d2','Metformin','Metformin','500mg','BD',30,1765000000000,1,'[0,0,1,1]',0.9,0);
    INSERT INTO clinical_events VALUES ('e1','d2','FINDING','Prediabetes noted',1765000000000,1,'[0,0,1,1]',0.8);
    INSERT INTO cloud_consent_logs VALUES ('c1',1765000000000,'gemini','trend','[]','abc','APPROVED_ONCE');
    INSERT INTO ocr_fts VALUES ('d2','1','Fasting Glucose 110 mg/dL. Call 9876543210');
    INSERT INTO chat_messages VALUES ('cm1','default_session','user','last glucose?',NULL,NULL,NULL,1765000000000,NULL,0);
    INSERT INTO app_settings VALUES ('has_completed_onboarding','true');
  ''');
}

void main() {
  group('Migrator on a prototype (v0) database', () {
    late Database raw;
    late AppDatabase db;

    setUp(() {
      raw = sqlite3.openInMemory();
      _createPrototypeV0(raw);
      expect(Migrator.currentVersion(raw), 0);
      db = AppDatabase(raw);
    });

    tearDown(() => db.dispose());

    test('reaches the latest version', () {
      expect(Migrator.currentVersion(raw), Migrator.latestVersion);
      expect(Migrator.latestVersion, 6);
    });

    test('creates profile 1 (self) and the new tables', () {
      final profiles = db.getProfiles();
      expect(profiles, hasLength(1));
      expect(profiles.single.id, 1);
      expect(profiles.single.relation.value, 'self');
      final tables = raw
          .select("SELECT name FROM sqlite_master WHERE type='table'")
          .map((r) => r['name'])
          .toSet();
      expect(tables, containsAll(['profiles', 'consents', 'send_log']));
    });

    test('keeps every existing row and moves it to profile 1', () {
      const expected = {
        'documents': 2,
        'observations': 2,
        'medications': 1,
        'clinical_events': 1,
        'cloud_consent_logs': 1,
        'chat_messages': 1,
      };
      for (final entry in expected.entries) {
        final total =
            raw.select('SELECT count(*) c FROM ${entry.key}').first['c'];
        final self = raw
            .select('SELECT count(*) c FROM ${entry.key} WHERE profile_id = 1')
            .first['c'];
        expect(total, entry.value, reason: entry.key);
        expect(self, entry.value, reason: '${entry.key} -> profile 1');
      }
    });

    test('migrated rows are readable through profile-scoped DAOs', () {
      expect(db.getAllDocuments(profileId: 1), hasLength(2));
      expect(db.getAllDocuments(profileId: 2), isEmpty);
      // v6 renamed the prototype's code to the dictionary code (D-032).
      expect(
          db.getObservationsByCanonicalCode('GLUCOSE_FASTING', profileId: 1),
          isEmpty);
      final glucose =
          db.getObservationsByCanonicalCode('GLU_FASTING', profileId: 1);
      expect(glucose.single.valueNumeric, 110);
      expect(glucose.single.isUserVerified, isTrue);
      expect(db.searchReportText('Glucose', profileId: 1), hasLength(1));
      expect(db.searchReportText('Glucose', profileId: 2), isEmpty);
      expect(db.getChatMessages(profileId: 1), hasLength(1));
      expect(db.getSetting('has_completed_onboarding'), 'true');
    });

    test('is idempotent: running again changes nothing', () {
      final before = raw.select('SELECT count(*) c FROM documents').first['c'];
      expect(Migrator.migrate(raw), isEmpty);
      AppDatabase.prepareSchema(raw);
      expect(raw.select('SELECT count(*) c FROM documents').first['c'], before);
      expect(db.getProfiles(), hasLength(1));
    });

    test('v3 moves ocr_fts into scrubbed report_text and drops ocr_fts', () {
      final tables = raw
          .select("SELECT name FROM sqlite_master")
          .map((r) => r['name'])
          .toSet();
      expect(tables.contains('ocr_fts'), isFalse);
      expect(tables.contains('report_text'), isTrue);
      final row = raw.select('SELECT * FROM report_text').single;
      expect(row['report_id'], 'd2');
      expect(row['profile_id'], 1);
      expect(row['body'], contains('Fasting Glucose 110'));
      expect(row['body'], isNot(contains('9876543210')),
          reason: 'prototype text is scrubbed during migration');
    });

    test('profile_id column has NOT NULL default 1 on every scoped table', () {
      for (final t in Migrator.profileScopedTables) {
        final col = raw
            .select('PRAGMA table_info($t)')
            .firstWhere((r) => r['name'] == 'profile_id');
        expect(col['notnull'], 1, reason: t);
        expect(col['dflt_value'], '1', reason: t);
      }
    });
  });

  group('Migrator safety', () {
    test('a failing step rolls back and leaves user_version unchanged', () {
      final raw = sqlite3.openInMemory();
      _createPrototypeV0(raw);
      // A conflicting object makes v1 fail part-way through.
      raw.execute('CREATE VIEW send_log AS SELECT 1;');
      expect(() => Migrator.migrate(raw), throwsA(isA<SqliteException>()));
      expect(Migrator.currentVersion(raw), 0);
      final tables = raw
          .select("SELECT name FROM sqlite_master WHERE type='table'")
          .map((r) => r['name'])
          .toSet();
      expect(tables.contains('profiles'), isFalse, reason: 'rolled back');
      expect(raw.select('SELECT count(*) c FROM documents').first['c'], 2);
      raw.close();
    });

    test('refuses a database from a newer app version', () {
      final raw = sqlite3.openInMemory();
      raw.execute('PRAGMA user_version = 99;');
      expect(() => Migrator.migrate(raw), throwsStateError);
      raw.close();
    });

    test('fresh install runs the same steps', () {
      final db = AppDatabase.openInMemory();
      expect(Migrator.currentVersion(db.rawDatabase), Migrator.latestVersion);
      expect(db.getProfiles().single.displayName, 'You');
      db.dispose();
    });
  });
}
