import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:swaiva_app/core/database/app_database.dart';
import 'package:swaiva_app/core/database/db_encryption.dart';
import 'package:swaiva_app/core/database/migrations.dart';

/// Runs against the real SQLite3MultipleCiphers build (sqlite3 hook,
/// `source: sqlite3mc`), so these tests prove the file on disk is encrypted.
void main() {
  late Directory dir;
  late String path;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('swaiva_db_');
    path = '${dir.path}/swaiva_vault.db';
  });
  tearDown(() => dir.deleteSync(recursive: true));

  bool fileContains(String needle) =>
      String.fromCharCodes(File(path).readAsBytesSync()).contains(needle);

  /// A plaintext DB with the prototype's v0 schema and one fictional row.
  void createPlaintextPrototypeDb() {
    final raw = sqlite3.open(path);
    raw.execute('''
      CREATE TABLE documents (id TEXT PRIMARY KEY NOT NULL, title TEXT NOT NULL,
        doc_type TEXT NOT NULL, encrypted_file_path TEXT NOT NULL, mime_type TEXT NOT NULL,
        page_count INTEGER NOT NULL DEFAULT 1, provider_name TEXT, report_date INTEGER,
        imported_at INTEGER NOT NULL, processing_status TEXT NOT NULL, error_message TEXT);
      INSERT INTO documents VALUES ('d1','Glucose report ZEBRAMARKER','LAB_REPORT',
        'vault/d1.enc','application/pdf',1,'Fictional Labs',1765000000000,1765000000000,'VERIFIED',NULL);
    ''');
    raw.close();
  }

  test('sqlite3mc build is active and has FTS5', () {
    final db = sqlite3.openInMemory();
    expect(db.select('PRAGMA cipher').first.values.first, isNotEmpty);
    expect(
      db.select("SELECT sqlite_compileoption_used('ENABLE_FTS5') v").first['v'],
      1,
    );
    db.close();
  });

  test('fresh install: creates an encrypted file and stores a new key',
      () async {
    final keys = MemoryDbKeyStore();
    final db = await AppDatabase.open(customPath: path, keyStore: keys);
    expect(db.encryptionStatus, DbEncryptionStatus.encrypted);
    expect(keys.value, matches(RegExp(r'^[0-9a-f]{64}$')));
    db.setSetting('marker', 'ZEBRAMARKER');
    db.dispose();

    expect(EncryptedDbOpener.detect(path), DbFileState.encrypted);
    expect(fileContains('SQLite format 3'), isFalse);
    expect(fileContains('ZEBRAMARKER'), isFalse);

    final again = await AppDatabase.open(customPath: path, keyStore: keys);
    expect(again.encryptionStatus, DbEncryptionStatus.encrypted);
    expect(again.getSetting('marker'), 'ZEBRAMARKER');
    again.dispose();
  });

  test('existing plaintext DB is migrated, then encrypted in place, data kept',
      () async {
    createPlaintextPrototypeDb();
    expect(EncryptedDbOpener.detect(path), DbFileState.plaintext);
    expect(fileContains('ZEBRAMARKER'), isTrue);

    final keys = MemoryDbKeyStore();
    final db = await AppDatabase.open(customPath: path, keyStore: keys);
    expect(db.encryptionStatus, DbEncryptionStatus.encrypted);
    final docs = db.getAllDocuments(profileId: 1);
    expect(docs.single.title, 'Glucose report ZEBRAMARKER');
    expect(Migrator.currentVersion(db.rawDatabase), Migrator.latestVersion);
    db.dispose();

    expect(EncryptedDbOpener.detect(path), DbFileState.encrypted);
    expect(fileContains('ZEBRAMARKER'), isFalse);
    expect(File(EncryptedDbOpener.backupPathFor(path)).existsSync(), isFalse,
        reason: 'plaintext backup removed after verification');
  });

  test('encrypted file cannot be read without the key', () async {
    final keys = MemoryDbKeyStore();
    (await AppDatabase.open(customPath: path, keyStore: keys)).dispose();
    final raw = sqlite3.open(path);
    expect(
      () => raw.select('SELECT * FROM documents'),
      throwsA(isA<SqliteException>()),
    );
    raw.close();
  });

  test('wrong key fails to open (falls back to memory, file untouched)',
      () async {
    final keys = MemoryDbKeyStore();
    (await AppDatabase.open(customPath: path, keyStore: keys)).dispose();
    final bytesBefore = File(path).readAsBytesSync();

    final wrong = MemoryDbKeyStore(value: 'ab' * 32);
    final db = await AppDatabase.open(customPath: path, keyStore: wrong);
    expect(db.encryptionStatus, DbEncryptionStatus.inMemory);
    db.dispose();
    expect(File(path).readAsBytesSync(), bytesBefore);
  });

  test('encrypted DB with no stored key throws, never makes a new key',
      () async {
    final keys = MemoryDbKeyStore();
    (await AppDatabase.open(customPath: path, keyStore: keys)).dispose();
    final empty = MemoryDbKeyStore();
    await expectLater(
      EncryptedDbOpener.open(path,
          keyStore: empty, prepareSchema: AppDatabase.prepareSchema),
      throwsA(isA<DbKeyMissingException>()),
    );
    expect(empty.value, isNull);
  });

  test('keystore read failure propagates and never overwrites the key',
      () async {
    final keys = MemoryDbKeyStore();
    (await AppDatabase.open(customPath: path, keyStore: keys)).dispose();
    final original = keys.value;
    keys.failReads = true;
    await expectLater(
      EncryptedDbOpener.open(path,
          keyStore: keys, prepareSchema: AppDatabase.prepareSchema),
      throwsStateError,
    );
    expect(keys.value, original);
  });

  test('plaintext DB is not encrypted when the key cannot be persisted',
      () async {
    createPlaintextPrototypeDb();
    final keys = MemoryDbKeyStore(dropWrites: true);
    await expectLater(
      EncryptedDbOpener.open(path,
          keyStore: keys, prepareSchema: AppDatabase.prepareSchema),
      throwsStateError,
    );
    expect(EncryptedDbOpener.detect(path), DbFileState.plaintext);
    expect(fileContains('ZEBRAMARKER'), isTrue);
  });

  test('interrupted encryption: leftover backup is restored if file is bad',
      () async {
    createPlaintextPrototypeDb();
    File(path).copySync(EncryptedDbOpener.backupPathFor(path));
    // Simulate a torn write: garbage where the DB was.
    File(path).writeAsBytesSync(List.filled(4096, 7));

    final keys = MemoryDbKeyStore(value: 'cd' * 32);
    final db = await AppDatabase.open(customPath: path, keyStore: keys);
    expect(db.encryptionStatus, DbEncryptionStatus.encrypted);
    expect(db.getAllDocuments(profileId: 1).single.title,
        'Glucose report ZEBRAMARKER');
    db.dispose();
    expect(File(EncryptedDbOpener.backupPathFor(path)).existsSync(), isFalse);
  });

  test('interrupted encryption: verified encrypted file wins over backup',
      () async {
    final keys = MemoryDbKeyStore();
    final db = await AppDatabase.open(customPath: path, keyStore: keys);
    db.setSetting('state', 'encrypted-newer');
    db.dispose();
    // Stale plaintext backup left behind.
    final stale = '${dir.path}/stale.db';
    final raw = sqlite3.open(stale);
    raw.execute('CREATE TABLE t(x);');
    raw.close();
    File(stale).copySync(EncryptedDbOpener.backupPathFor(path));

    final reopened = await AppDatabase.open(customPath: path, keyStore: keys);
    expect(reopened.getSetting('state'), 'encrypted-newer');
    reopened.dispose();
    expect(File(EncryptedDbOpener.backupPathFor(path)).existsSync(), isFalse);
  });

  test('generated keys are 256-bit hex and differ', () {
    final a = EncryptedDbOpener.generateHexKey();
    final b = EncryptedDbOpener.generateHexKey();
    expect(a, matches(RegExp(r'^[0-9a-f]{64}$')));
    expect(a, isNot(b));
  });
}
