import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:swaiva_app/core/database/app_database.dart';
import 'package:swaiva_app/core/database/models/consent_record.dart';
import 'package:swaiva_app/core/database/models/profile_entry.dart';

void main() {
  late AppDatabase db;
  setUp(() => db = AppDatabase.openInMemory());
  tearDown(() => db.dispose());

  group('profiles', () {
    test('only one parent can be added; ids are fixed', () {
      final parent = db.insertParentProfile('  Amma ');
      expect(parent.id, ProfileIds.parent);
      expect(parent.displayName, 'Amma');
      expect(parent.isParent, isTrue);
      expect(() => db.insertParentProfile('Appa'), throwsStateError);
      expect(db.getProfiles(), hasLength(2));
    });

    test('blank names are rejected', () {
      expect(() => db.insertParentProfile('  '), throwsArgumentError);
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

    test('consents are per profile and per purpose', () {
      db.insertParentProfile('Amma');
      db.insertConsent(
          profileId: 1,
          purpose: ConsentPurpose.explain,
          granted: true,
          noticeVersion: 'v1');
      expect(
        db.getLatestConsent(profileId: 2, purpose: ConsentPurpose.explain),
        isNull,
        reason: "the user's consent never stands in for the parent's",
      );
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
        reason: 'profile 2 does not exist yet (foreign key)',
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

    test('rows are stored and read per profile, newest first', () {
      db.insertParentProfile('Amma');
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
      db.insertSendLog(
          profileId: 2,
          purpose: ConsentPurpose.explain,
          provider: 'google',
          model: 'gemini-2.5-flash',
          factCount: 1,
          charsSent: 100);
      final mine = db.getSendLog(profileId: 1);
      expect(mine.map((e) => e.purpose),
          [ConsentPurpose.visitBrief, ConsentPurpose.explain]);
      expect(db.getSendLog(profileId: 2), hasLength(1));
    });
  });

  group('vault wipe', () {
    test('clears consents, send log and the parent; keeps profile 1', () {
      db.insertParentProfile('Amma');
      db.insertConsent(
          profileId: 2,
          purpose: ConsentPurpose.explain,
          granted: true,
          noticeVersion: 'v1');
      db.insertSendLog(
          profileId: 2,
          purpose: ConsentPurpose.explain,
          provider: 'google',
          model: 'm',
          factCount: 1,
          charsSent: 1);
      db.wipeAllData();
      expect(db.getProfiles().map((p) => p.id), [1]);
      expect(db.getConsentHistory(profileId: 2), isEmpty);
      expect(db.getSendLog(profileId: 2), isEmpty);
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
