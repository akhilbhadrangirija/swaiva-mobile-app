import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:swaiva_app/core/database/app_database.dart';
import 'package:swaiva_app/core/database/migrations.dart';
import 'package:swaiva_app/core/database/models/consent_record.dart';
import 'package:swaiva_app/core/database/models/profile_entry.dart';

void main() {
  late AppDatabase db;
  setUp(() => db = AppDatabase.openInMemory());
  tearDown(() => db.dispose());

  group('migration v4: one owner per phone', () {
    // A v3 database with a second profile, its records, consents, send log
    // and a queued vault file, then migrated to v4.
    void seedV3SecondProfile(Database raw) {
      raw.execute("INSERT INTO profiles (id, display_name, relation, created_at) "
          "VALUES (2, 'Amma', 'parent', 0)");
      raw.execute("INSERT INTO documents (id, title, doc_type, encrypted_file_path, "
          "mime_type, imported_at, processing_status, profile_id) VALUES "
          "('d2', 'Sugar panel', 'LAB_REPORT', 'documents/d2.enc', "
          "'application/pdf', 0, 'VERIFIED', 2), "
          "('d1', 'Mine', 'LAB_REPORT', 'documents/d1.enc', "
          "'application/pdf', 0, 'VERIFIED', 1)");
      raw.execute("INSERT INTO report_text (report_id, profile_id, body) VALUES "
          "('d2', 2, 'fasting glucose 110'), ('d1', 1, 'vitamin d 34')");
      raw.execute("INSERT INTO consents (profile_id, purpose, granted, "
          "notice_version, changed_at) VALUES (2, 'explain', 1, 'v1', 0), "
          "(1, 'explain', 1, 'v1', 0)");
      raw.execute("INSERT INTO send_log (profile_id, purpose, provider, model, "
          "fact_count, chars_sent, sent_at) VALUES "
          "(2, 'explain', 'google', 'm', 1, 1, 0)");
      raw.execute("INSERT OR REPLACE INTO app_settings (key, value) "
          "VALUES ('active_profile_id', '2')");
      raw.execute('PRAGMA user_version = 3;');
    }

    test("deletes the second profile's rows and queues its vault files", () {
      final raw = db.rawDatabase;
      seedV3SecondProfile(raw);
      expect(Migrator.migrate(raw), [4, 5, 6]);

      expect(db.getProfiles().map((p) => p.id), [ProfileIds.self]);
      int count(String t) => raw
          .select('SELECT count(*) c FROM $t WHERE profile_id = 2')
          .first['c'] as int;
      for (final t in ['documents', 'report_text', 'consents', 'send_log']) {
        expect(count(t), 0, reason: t);
      }
      expect(db.getAllDocuments(profileId: 1).map((d) => d.id), ['d1']);
      expect(db.getConsentHistory(profileId: 1), hasLength(1));
      expect(db.getSetting(Migrator.vaultOrphansKey), '["documents/d2.enc"]');
      expect(db.getSetting('active_profile_id'), isNull);
      // consents is append-only again afterwards.
      expect(() => raw.execute('DELETE FROM consents'),
          throwsA(isA<SqliteException>()));
    });

    test('a fresh install reaches the latest version with one profile', () {
      expect(Migrator.currentVersion(db.rawDatabase), Migrator.latestVersion);
      expect(db.getProfiles(), hasLength(1));
    });
  });

  group('migration v5: family alerts', () {
    test('share_alerts is a consent and send_log purpose; history is kept',
        () {
      final raw = db.rawDatabase;
      // Rows written before v5 survive the table rebuild.
      db.insertConsent(
          profileId: 1,
          purpose: ConsentPurpose.explain,
          granted: true,
          noticeVersion: 'v1');
      raw.execute('PRAGMA user_version = 4;');
      expect(Migrator.migrate(raw), [5, 6]);
      expect(db.getConsentHistory(profileId: 1).single.purpose,
          ConsentPurpose.explain);

      db.insertConsent(
          profileId: 1,
          purpose: ConsentPurpose.shareAlerts,
          granted: true,
          noticeVersion: 'v1');
      db.insertSendLog(
          profileId: 1,
          purpose: ConsentPurpose.shareAlerts,
          provider: 'firebase',
          model: 'firestore',
          factCount: 1,
          charsSent: 120);
      expect(db.getSendLog(profileId: 1).single.purpose,
          ConsentPurpose.shareAlerts);
      // Still append-only, and send_log still has no payload column.
      expect(() => raw.execute('DELETE FROM consents'),
          throwsA(isA<SqliteException>()));
      expect(
        raw.select('PRAGMA table_info(send_log)').map((r) => r['name']),
        isNot(contains('payload')),
      );
    });

    test('local pair holds at most one row; the inbox has no value column',
        () {
      final raw = db.rawDatabase;
      db.saveFamilyPair(
          pairId: 'p', peerUid: 'u', role: 'inviter', pairedAt: 0);
      db.saveFamilyPair(
          pairId: 'q', peerUid: 'v', role: 'joiner', pairedAt: 1);
      expect(raw.select('SELECT pair_id FROM family_pair').single['pair_id'],
          'q');
      expect(
        raw.select('PRAGMA table_info(family_inbox)').map((r) => r['name']),
        ['id', 'pair_id', 'report_label', 'relative_date', 'items_json',
         'received_at', 'is_read'],
      );
    });
  });

  group('consents (append-only, invariant 3)', () {
    test('each change inserts a new row; latest wins; history kept', () {
      expect(
        db.getLatestConsent(profileId: 1, purpose: ConsentPurpose.explain),
        isNull,
      );
      db.insertConsent(
          profileId: 1,
          purpose: ConsentPurpose.explain,
          granted: true,
          noticeVersion: 'v1');
      db.insertConsent(
          profileId: 1,
          purpose: ConsentPurpose.explain,
          granted: false,
          noticeVersion: 'v1');
      final latest =
          db.getLatestConsent(profileId: 1, purpose: ConsentPurpose.explain)!;
      expect(latest.granted, isFalse);
      final history = db.getConsentHistory(profileId: 1);
      expect(history.map((c) => c.granted), [false, true]);
    });

    test('UPDATE and DELETE are blocked by triggers', () {
      db.insertConsent(
          profileId: 1,
          purpose: ConsentPurpose.readReport,
          granted: true,
          noticeVersion: 'v1');
      final raw = db.rawDatabase;
      expect(() => raw.execute('UPDATE consents SET granted = 0'),
          throwsA(isA<SqliteException>()));
      expect(() => raw.execute('DELETE FROM consents'),
          throwsA(isA<SqliteException>()));
      expect(db.getConsentHistory(profileId: 1).single.granted, isTrue);
    });

    test('consents are per purpose', () {
      db.insertConsent(
          profileId: 1,
          purpose: ConsentPurpose.explain,
          granted: true,
          noticeVersion: 'v1');
      expect(
        db.getLatestConsent(profileId: 1, purpose: ConsentPurpose.visitBrief),
        isNull,
      );
    });

    test('unknown purposes and profiles are rejected by the schema', () {
      final raw = db.rawDatabase;
      expect(
        () => raw.execute(
          "INSERT INTO consents (profile_id, purpose, granted, notice_version, changed_at) "
          "VALUES (1, 'marketing', 1, 'v1', 0)",
        ),
        throwsA(isA<SqliteException>()),
      );
      expect(
        () => db.insertConsent(
            profileId: 2,
            purpose: ConsentPurpose.explain,
            granted: true,
            noticeVersion: 'v1'),
        throwsA(isA<SqliteException>()),
        reason: 'profile 2 does not exist (foreign key)',
      );
    });
  });

  group('send_log (invariant 4)', () {
    test('has exactly the spec columns: no payload text column', () {
      final cols = db.rawDatabase
          .select('PRAGMA table_info(send_log)')
          .map((r) => r['name'])
          .toList();
      expect(cols, [
        'id',
        'profile_id',
        'purpose',
        'provider',
        'model',
        'fact_count',
        'chars_sent',
        'sent_at',
      ]);
    });

    test('rows are stored and read newest first', () {
      db.insertSendLog(
          profileId: 1,
          purpose: ConsentPurpose.explain,
          provider: 'google',
          model: 'gemini-2.5-flash',
          factCount: 3,
          charsSent: 420,
          sentAt: DateTime(2026, 11, 1));
      db.insertSendLog(
          profileId: 1,
          purpose: ConsentPurpose.visitBrief,
          provider: 'google',
          model: 'gemini-2.5-flash',
          factCount: 5,
          charsSent: 900,
          sentAt: DateTime(2026, 11, 2));
      final mine = db.getSendLog(profileId: 1);
      expect(mine.map((e) => e.purpose),
          [ConsentPurpose.visitBrief, ConsentPurpose.explain]);
    });
  });

  group('vault wipe', () {
    test('clears consents and send log; keeps profile 1', () {
      db.insertConsent(
          profileId: 1,
          purpose: ConsentPurpose.explain,
          granted: true,
          noticeVersion: 'v1');
      db.insertSendLog(
          profileId: 1,
          purpose: ConsentPurpose.explain,
          provider: 'google',
          model: 'm',
          factCount: 1,
          charsSent: 1);
      db.wipeAllData();
      expect(db.getProfiles().map((p) => p.id), [1]);
      expect(db.getConsentHistory(profileId: 1), isEmpty);
      expect(db.getSendLog(profileId: 1), isEmpty);
      // Append-only protection is back after the wipe.
      db.insertConsent(
          profileId: 1,
          purpose: ConsentPurpose.explain,
          granted: true,
          noticeVersion: 'v1');
      expect(() => db.rawDatabase.execute('DELETE FROM consents'),
          throwsA(isA<SqliteException>()));
    });
  });
}
