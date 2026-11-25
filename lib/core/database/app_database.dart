import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart';

import '../../app/config/app_constants.dart';
import '../security/pii_scrubber.dart';
import 'db_encryption.dart';
import 'migrations.dart';
import 'models/chat_message_entry.dart';
import 'models/clinical_event_entry.dart';
import 'models/cloud_consent_entry.dart';
import 'models/consent_record.dart';
import 'models/document_entry.dart';
import 'models/medication_entry.dart';
import 'models/observation_entry.dart';
import 'models/profile_entry.dart';
import 'models/send_log_entry.dart';

/// Thrown when a write would attach a row to a document of another profile.
class ProfileMismatchException implements Exception {
  final String message;
  ProfileMismatchException(this.message);
  @override
  String toString() => 'ProfileMismatchException: $message';
}

/// Local relational database (one encrypted SQLite file).
///
/// Every method that reads or writes records takes a required `profileId`
/// and filters by it. Since the pairing demo there is one owner per phone,
/// so the id is always `ProfileIds.self` (1); the column and the filter stay.
class AppDatabase {
  final Database _db;
  final DbEncryptionStatus encryptionStatus;

  AppDatabase(this._db, {this.encryptionStatus = DbEncryptionStatus.inMemory}) {
    prepareSchema(_db);
  }

  int _savepoints = 0;

  /// Runs [body] all-or-nothing. Uses a SAVEPOINT, so calls nest: a write
  /// that runs its own [transaction] inside a caller's joins the outer one,
  /// and a throw anywhere rolls back everything since the outermost start.
  T transaction<T>(T Function() body) {
    final name = 'sp_${_savepoints++}';
    _db.execute('SAVEPOINT $name;');
    try {
      final result = body();
      _db.execute('RELEASE $name;');
      return result;
    } catch (_) {
      _db.execute('ROLLBACK TO $name;');
      _db.execute('RELEASE $name;');
      rethrow;
    } finally {
      _savepoints--;
    }
  }

  /// Creates the prototype (v0) schema if missing, then runs migrations.
  /// Idempotent.
  static void prepareSchema(Database db) {
    _initBaseSchema(db);
    Migrator.migrate(db);
  }

  /// Opens the persistent, encrypted application database.
  static Future<AppDatabase> open({
    String? customPath,
    DbKeyStore? keyStore,
  }) async {
    try {
      String dbPath;
      if (customPath != null) {
        dbPath = customPath;
      } else {
        final docsDir = await getApplicationDocumentsDirectory();
        dbPath = p.join(docsDir.path, AppConstants.dbName);
      }

      final parentDir = Directory(p.dirname(dbPath));
      if (!parentDir.existsSync()) {
        parentDir.createSync(recursive: true);
      }

      final opened = await EncryptedDbOpener.open(
        dbPath,
        keyStore: keyStore ?? SecureStorageDbKeyStore(),
        prepareSchema: prepareSchema,
      );
      return AppDatabase(opened.db, encryptionStatus: opened.status);
    } catch (e) {
      // Never delete or overwrite the file here. The in-memory fallback keeps
      // the app usable (e.g. tests, desktop) and the file is retried next
      // launch.
      debugPrint('[DB] persistent open failed: ${e.runtimeType}');
      return openInMemory();
    }
  }

  /// In-memory database used in tests.
  static AppDatabase openInMemory() {
    final db = sqlite3.openInMemory();
    return AppDatabase(db);
  }

  static void _initBaseSchema(Database db) {
    db.execute('PRAGMA foreign_keys = ON;');

    // 3.1 documents table
    db.execute('''
      CREATE TABLE IF NOT EXISTS documents (
        id TEXT PRIMARY KEY NOT NULL,
        title TEXT NOT NULL,
        doc_type TEXT NOT NULL,
        encrypted_file_path TEXT NOT NULL,
        mime_type TEXT NOT NULL,
        page_count INTEGER NOT NULL DEFAULT 1,
        provider_name TEXT,
        report_date INTEGER,
        imported_at INTEGER NOT NULL,
        processing_status TEXT NOT NULL,
        error_message TEXT
      );
    ''');

    // 3.2 observations table
    db.execute('''
      CREATE TABLE IF NOT EXISTS observations (
        id TEXT PRIMARY KEY NOT NULL,
        doc_id TEXT NOT NULL,
        canonical_code TEXT NOT NULL,
        raw_test_name TEXT NOT NULL,
        value_numeric REAL,
        value_text TEXT NOT NULL,
        unit TEXT,
        ref_range_low REAL,
        ref_range_high REAL,
        ref_range_raw TEXT,
        abnormal_flag TEXT NOT NULL,
        observed_at INTEGER NOT NULL,
        page_num INTEGER NOT NULL,
        bbox_json TEXT NOT NULL,
        confidence REAL NOT NULL,
        is_user_verified INTEGER NOT NULL DEFAULT 0,
        FOREIGN KEY (doc_id) REFERENCES documents (id) ON DELETE CASCADE
      );
    ''');
    db.execute('''
      CREATE INDEX IF NOT EXISTS idx_obs_canonical_date ON observations(canonical_code, observed_at DESC);
    ''');

    // 3.3 medications table
    db.execute('''
      CREATE TABLE IF NOT EXISTS medications (
        id TEXT PRIMARY KEY NOT NULL,
        doc_id TEXT NOT NULL,
        drug_name_raw TEXT NOT NULL,
        generic_name TEXT,
        dosage TEXT,
        frequency TEXT,
        duration_days INTEGER,
        prescribed_at INTEGER NOT NULL,
        page_num INTEGER NOT NULL,
        bbox_json TEXT NOT NULL,
        confidence REAL NOT NULL,
        is_user_verified INTEGER NOT NULL DEFAULT 0,
        FOREIGN KEY (doc_id) REFERENCES documents (id) ON DELETE CASCADE
      );
    ''');

    // 3.4 clinical_events table
    db.execute('''
      CREATE TABLE IF NOT EXISTS clinical_events (
        id TEXT PRIMARY KEY NOT NULL,
        doc_id TEXT NOT NULL,
        event_type TEXT NOT NULL,
        summary_text TEXT NOT NULL,
        event_date INTEGER NOT NULL,
        page_num INTEGER NOT NULL,
        bbox_json TEXT NOT NULL,
        confidence REAL NOT NULL,
        FOREIGN KEY (doc_id) REFERENCES documents (id) ON DELETE CASCADE
      );
    ''');

    // 3.5 cloud_consent_logs table (prototype disclosure audit)
    db.execute('''
      CREATE TABLE IF NOT EXISTS cloud_consent_logs (
        id TEXT PRIMARY KEY NOT NULL,
        timestamp INTEGER NOT NULL,
        destination_provider TEXT NOT NULL,
        query_intent TEXT NOT NULL,
        disclosed_fields_json TEXT NOT NULL,
        payload_sha256 TEXT NOT NULL,
        user_decision TEXT NOT NULL
      );
    ''');

    // 3.6 The prototype's ocr_fts (unscrubbed) is replaced by report_text in
    // migration v3; it is no longer created here.

    // 3.7 chat_messages table (Multi-turn conversational Q&A)
    db.execute('''
      CREATE TABLE IF NOT EXISTS chat_messages (
        id TEXT PRIMARY KEY NOT NULL,
        session_id TEXT NOT NULL,
        role TEXT NOT NULL,
        content TEXT NOT NULL,
        engine_type TEXT,
        citations_json TEXT,
        trend_json TEXT,
        created_at INTEGER NOT NULL,
        latency_ms INTEGER,
        is_deflected INTEGER NOT NULL DEFAULT 0
      );
    ''');
    db.execute('''
      CREATE INDEX IF NOT EXISTS idx_chat_messages_session ON chat_messages(session_id, created_at ASC);
    ''');

    // 3.8 app_settings table (app-wide key-value; not profile data)
    db.execute('''
      CREATE TABLE IF NOT EXISTS app_settings (
        key TEXT PRIMARY KEY NOT NULL,
        value TEXT NOT NULL
      );
    ''');
  }

  /// Exposed for migration and schema tests only.
  @visibleForTesting
  Database get rawDatabase => _db;

  /// Throws unless every [docIds] belongs to [profileId].
  void _assertDocsOwned(Iterable<String> docIds, int profileId) {
    final ids = docIds.toSet();
    if (ids.isEmpty) return;
    final placeholders = List.filled(ids.length, '?').join(',');
    final rows = _db.select(
      'SELECT count(*) c FROM documents WHERE profile_id = ? AND id IN ($placeholders)',
      [profileId, ...ids],
    );
    if (rows.first['c'] != ids.length) {
      throw ProfileMismatchException(
        'Row references a document outside profile $profileId',
      );
    }
  }

  // ---------------------------------------------------------------------------
  // Profiles DAO
  // ---------------------------------------------------------------------------

  List<ProfileEntry> getProfiles() => _db
      .select('SELECT * FROM profiles ORDER BY id ASC')
      .map((r) => ProfileEntry.fromMap(r))
      .toList();

  ProfileEntry? getProfile(int id) {
    final rows = _db.select('SELECT * FROM profiles WHERE id = ?', [id]);
    return rows.isEmpty ? null : ProfileEntry.fromMap(rows.first);
  }

  void renameProfile(int id, String displayName) {
    final name = displayName.trim();
    if (name.isEmpty) throw ArgumentError('Display name is required');
    _db.execute('UPDATE profiles SET display_name = ? WHERE id = ?', [
      name,
      id,
    ]);
  }

  // ---------------------------------------------------------------------------
  // Consents DAO (append-only)
  // ---------------------------------------------------------------------------

  /// Records a consent change as a NEW row; history is never updated.
  ConsentRecord insertConsent({
    required int profileId,
    required ConsentPurpose purpose,
    required bool granted,
    required String noticeVersion,
    DateTime? now,
  }) {
    final ts = (now ?? DateTime.now()).millisecondsSinceEpoch;
    _db.execute(
      'INSERT INTO consents (profile_id, purpose, granted, notice_version, changed_at) '
      'VALUES (?, ?, ?, ?, ?)',
      [profileId, purpose.value, granted ? 1 : 0, noticeVersion, ts],
    );
    final id = _db.lastInsertRowId;
    return ConsentRecord.fromMap(
      _db.select('SELECT * FROM consents WHERE id = ?', [id]).first,
    );
  }

  /// Latest consent row for (profile, purpose), or null if never asked.
  ConsentRecord? getLatestConsent({
    required int profileId,
    required ConsentPurpose purpose,
  }) {
    final rows = _db.select(
      'SELECT * FROM consents WHERE profile_id = ? AND purpose = ? '
      'ORDER BY id DESC LIMIT 1',
      [profileId, purpose.value],
    );
    return rows.isEmpty ? null : ConsentRecord.fromMap(rows.first);
  }

  List<ConsentRecord> getConsentHistory({required int profileId}) => _db
      .select('SELECT * FROM consents WHERE profile_id = ? ORDER BY id DESC', [
        profileId,
      ])
      .map((r) => ConsentRecord.fromMap(r))
      .toList();

  // ---------------------------------------------------------------------------
  // Send log DAO (one row per cloud call; never payload text)
  // ---------------------------------------------------------------------------

  SendLogEntry insertSendLog({
    required int profileId,
    required ConsentPurpose purpose,
    required String provider,
    required String model,
    required int factCount,
    required int charsSent,
    DateTime? sentAt,
  }) {
    final ts = (sentAt ?? DateTime.now()).millisecondsSinceEpoch;
    _db.execute(
      'INSERT INTO send_log (profile_id, purpose, provider, model, fact_count, chars_sent, sent_at) '
      'VALUES (?, ?, ?, ?, ?, ?, ?)',
      [profileId, purpose.value, provider, model, factCount, charsSent, ts],
    );
    final id = _db.lastInsertRowId;
    return SendLogEntry.fromMap(
      _db.select('SELECT * FROM send_log WHERE id = ?', [id]).first,
    );
  }

  List<SendLogEntry> getSendLog({required int profileId}) => _db
      .select(
        'SELECT * FROM send_log WHERE profile_id = ? ORDER BY sent_at DESC, id DESC',
        [profileId],
      )
      .map((r) => SendLogEntry.fromMap(r))
      .toList();

  // ---------------------------------------------------------------------------
  // Documents DAO
  // ---------------------------------------------------------------------------

  void insertDocument(DocumentEntry doc, {required int profileId}) {
    final stmt = _db.prepare('''
      INSERT INTO documents (
        id, title, doc_type, encrypted_file_path, mime_type,
        page_count, provider_name, report_date, imported_at,
        processing_status, error_message, profile_id
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
    ''');
    stmt.execute([
      doc.id,
      doc.title,
      doc.docType.value,
      doc.encryptedFilePath,
      doc.mimeType,
      doc.pageCount,
      doc.providerName,
      doc.reportDate,
      doc.importedAt,
      doc.processingStatus.value,
      doc.errorMessage,
      profileId,
    ]);
    stmt.close();
  }

  void updateDocument(DocumentEntry doc, {required int profileId}) {
    final stmt = _db.prepare('''
      UPDATE documents SET
        title = ?, doc_type = ?, encrypted_file_path = ?, mime_type = ?,
        page_count = ?, provider_name = ?, report_date = ?, imported_at = ?,
        processing_status = ?, error_message = ?
      WHERE id = ? AND profile_id = ?
    ''');
    stmt.execute([
      doc.title,
      doc.docType.value,
      doc.encryptedFilePath,
      doc.mimeType,
      doc.pageCount,
      doc.providerName,
      doc.reportDate,
      doc.importedAt,
      doc.processingStatus.value,
      doc.errorMessage,
      doc.id,
      profileId,
    ]);
    stmt.close();
  }

  DocumentEntry? getDocumentById(String id, {required int profileId}) {
    final stmt = _db.prepare(
      'SELECT * FROM documents WHERE id = ? AND profile_id = ?',
    );
    final rows = stmt.select([id, profileId]);
    stmt.close();
    if (rows.isEmpty) return null;
    return DocumentEntry.fromMap(rows.first);
  }

  List<DocumentEntry> getAllDocuments({
    required int profileId,
    String? filterType,
    bool abnormalOnly = false,
  }) {
    String sql = 'SELECT d.* FROM documents d';
    final params = <dynamic>[];

    if (abnormalOnly) {
      sql += '''
        INNER JOIN observations o ON d.id = o.doc_id AND o.profile_id = d.profile_id
        WHERE d.profile_id = ?
          AND o.abnormal_flag IN ('HIGH', 'LOW', 'ABNORMAL')
      ''';
      params.add(profileId);
      if (filterType != null && filterType != 'All') {
        sql += ' AND d.doc_type = ?';
        params.add(filterType);
      }
      sql += ' GROUP BY d.id';
    } else {
      sql += ' WHERE d.profile_id = ?';
      params.add(profileId);
      if (filterType != null && filterType != 'All') {
        sql += ' AND d.doc_type = ?';
        params.add(filterType);
      }
    }

    // Sort by report_date descending, falling back to imported_at
    sql += ' ORDER BY COALESCE(d.report_date, d.imported_at) DESC';

    final stmt = _db.prepare(sql);
    final rows = stmt.select(params);
    stmt.close();

    return rows.map((r) => DocumentEntry.fromMap(r)).toList();
  }

  List<DocumentEntry> searchDocuments(String query, {required int profileId}) {
    final pattern = '%$query%';
    final stmt = _db.prepare('''
      SELECT DISTINCT d.* FROM documents d
      LEFT JOIN observations o ON d.id = o.doc_id AND o.profile_id = d.profile_id
      LEFT JOIN medications m ON d.id = m.doc_id AND m.profile_id = d.profile_id
      WHERE d.profile_id = ?
        AND (d.title LIKE ?
         OR d.provider_name LIKE ?
         OR o.raw_test_name LIKE ?
         OR o.canonical_code LIKE ?
         OR m.drug_name_raw LIKE ?
         OR m.generic_name LIKE ?)
      ORDER BY COALESCE(d.report_date, d.imported_at) DESC
    ''');
    final rows = stmt.select([
      profileId,
      pattern,
      pattern,
      pattern,
      pattern,
      pattern,
      pattern,
    ]);
    stmt.close();
    return rows.map((r) => DocumentEntry.fromMap(r)).toList();
  }

  void deleteDocument(String id, {required int profileId}) {
    if (getDocumentById(id, profileId: profileId) == null) return;
    final stmt = _db.prepare(
      'DELETE FROM documents WHERE id = ? AND profile_id = ?',
    );
    stmt.execute([id, profileId]);
    stmt.close();
    _db.execute(
      'DELETE FROM report_text WHERE report_id = ? AND profile_id = ?',
      [id, profileId],
    );
  }

  // ---------------------------------------------------------------------------
  // report_text (FTS5) DAO: scrubbed report text for open questions
  // ---------------------------------------------------------------------------

  static const Set<String> _stopWords = {
    'the', 'and', 'for', 'are', 'was', 'were', 'what', 'when', 'where',
    'which', 'who', 'why', 'how', 'did', 'does', 'have', 'has', 'had',
    'my', 'me', 'about', 'any', 'can', 'you', 'your', 'tell', 'show',
    'from', 'with', 'this', 'that', 'there', 'their', 'they', 'say',
    'said', 'all', 'is', 'in', 'of', 'to', 'it', 'on', 'a', 'an',
  };

  /// Indexes a report's text. The body is scrubbed here on every write, so
  /// no caller can index names or IDs by mistake.
  void insertReportText({
    required String reportId,
    required String body,
    required int profileId,
  }) {
    final scrubbed = PiiScrubber.scrubRawText(body);
    if (scrubbed.trim().isEmpty) return;
    _assertDocsOwned([reportId], profileId);
    _db.execute(
      'INSERT INTO report_text (report_id, profile_id, body) VALUES (?, ?, ?)',
      [reportId, profileId, scrubbed],
    );
  }

  /// Full-text search over one profile's reports, best match first. Free
  /// text is turned into an OR of keyword prefixes.
  List<({String reportId, String body})> searchReportText(
    String query, {
    required int profileId,
    int limit = 5,
  }) {
    final words = RegExp(r'[A-Za-z0-9]+')
        .allMatches(query.toLowerCase())
        .map((m) => m.group(0)!)
        .where((w) => w.length >= 2 && !_stopWords.contains(w))
        .toSet();
    if (words.isEmpty) return const [];
    final match = words.map((w) => '"$w"*').join(' OR ');
    try {
      final rows = _db.select(
        'SELECT report_id, body FROM report_text '
        'WHERE report_text MATCH ? AND profile_id = ? '
        'ORDER BY rank LIMIT ?',
        [match, profileId, limit],
      );
      return rows
          .map((r) => (
                reportId: r['report_id'] as String,
                body: r['body'] as String,
              ))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  /// Prototype name kept for existing callers; writes to `report_text`.
  void insertOcrFts({
    required String docId,
    required int pageNum,
    required String rawText,
    required int profileId,
  }) => insertReportText(reportId: docId, body: rawText, profileId: profileId);

  /// Prototype name kept for existing callers; reads `report_text` in the
  /// prototype's row shape.
  List<Map<String, dynamic>> searchOcrFts(
    String query, {
    required int profileId,
  }) => searchReportText(query, profileId: profileId, limit: 20)
      .map((r) => <String, dynamic>{
            'doc_id': r.reportId,
            'page_num': 1,
            'raw_text': r.body,
          })
      .toList();

  // ---------------------------------------------------------------------------
  // Observations DAO
  // ---------------------------------------------------------------------------

  void insertObservations(
    List<ObservationEntry> observations, {
    required int profileId,
  }) {
    if (observations.isEmpty) return;
    _assertDocsOwned(observations.map((o) => o.docId), profileId);
    transaction(() {
      final stmt = _db.prepare('''
        INSERT INTO observations (
          id, doc_id, canonical_code, raw_test_name, value_numeric,
          value_text, unit, ref_range_low, ref_range_high, ref_range_raw,
          abnormal_flag, observed_at, page_num, bbox_json, confidence,
          is_user_verified, profile_id
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
      ''');
      try {
        for (final obs in observations) {
          stmt.execute([
            obs.id,
            obs.docId,
            obs.canonicalCode,
            obs.rawTestName,
            obs.valueNumeric,
            obs.valueText,
            obs.unit,
            obs.refRangeLow,
            obs.refRangeHigh,
            obs.refRangeRaw,
            obs.abnormalFlag.value,
            obs.observedAt,
            obs.pageNum,
            obs.bboxJson,
            obs.confidence,
            obs.isUserVerified ? 1 : 0,
            profileId,
          ]);
        }
      } finally {
        stmt.close();
      }
    });
  }

  void updateObservation(ObservationEntry obs, {required int profileId}) {
    final stmt = _db.prepare('''
      UPDATE observations SET
        canonical_code = ?, raw_test_name = ?, value_numeric = ?,
        value_text = ?, unit = ?, ref_range_low = ?, ref_range_high = ?,
        ref_range_raw = ?, abnormal_flag = ?, observed_at = ?, page_num = ?,
        bbox_json = ?, confidence = ?, is_user_verified = ?
      WHERE id = ? AND profile_id = ?
    ''');
    stmt.execute([
      obs.canonicalCode,
      obs.rawTestName,
      obs.valueNumeric,
      obs.valueText,
      obs.unit,
      obs.refRangeLow,
      obs.refRangeHigh,
      obs.refRangeRaw,
      obs.abnormalFlag.value,
      obs.observedAt,
      obs.pageNum,
      obs.bboxJson,
      obs.confidence,
      obs.isUserVerified ? 1 : 0,
      obs.id,
      profileId,
    ]);
    stmt.close();
  }

  List<ObservationEntry> getObservationsForDocument(
    String docId, {
    required int profileId,
  }) {
    final stmt = _db.prepare(
      'SELECT * FROM observations WHERE doc_id = ? AND profile_id = ? '
      'ORDER BY page_num ASC',
    );
    final rows = stmt.select([docId, profileId]);
    stmt.close();
    return rows.map((r) => ObservationEntry.fromMap(r)).toList();
  }

  ObservationEntry? getObservationById(String id, {required int profileId}) {
    final stmt = _db.prepare(
      'SELECT * FROM observations WHERE id = ? AND profile_id = ? LIMIT 1',
    );
    final rows = stmt.select([id, profileId]);
    stmt.close();
    if (rows.isEmpty) return null;
    return ObservationEntry.fromMap(rows.first);
  }

  List<ObservationEntry> getObservationsByCanonicalCode(
    String canonicalCode, {
    required int profileId,
  }) {
    final stmt = _db.prepare('''
      SELECT * FROM observations
      WHERE canonical_code = ? AND profile_id = ?
      ORDER BY observed_at ASC
    ''');
    final rows = stmt.select([canonicalCode, profileId]);
    stmt.close();
    return rows.map((r) => ObservationEntry.fromMap(r)).toList();
  }

  List<ObservationEntry> getDistinctBiomarkersWithCount({
    required int profileId,
    int minCount = 2,
  }) {
    final stmt = _db.prepare('''
      SELECT canonical_code, COUNT(*) as cnt
      FROM observations
      WHERE profile_id = ?
      GROUP BY canonical_code
      HAVING cnt >= ?
    ''');
    final rows = stmt.select([profileId, minCount]);
    stmt.close();

    final biomarkers = <ObservationEntry>[];
    for (final row in rows) {
      final code = row['canonical_code'] as String;
      final obsList = getObservationsByCanonicalCode(
        code,
        profileId: profileId,
      );
      if (obsList.isNotEmpty) {
        biomarkers.add(obsList.last); // latest observation
      }
    }
    return biomarkers;
  }

  List<ObservationEntry> getAbnormalObservations({
    required int profileId,
    int? limit,
  }) {
    String sql = '''
      SELECT * FROM observations
      WHERE profile_id = ? AND abnormal_flag IN ('HIGH', 'LOW', 'ABNORMAL')
      ORDER BY observed_at DESC
    ''';
    final params = <Object?>[profileId];
    if (limit != null) {
      sql += ' LIMIT ?';
      params.add(limit);
    }
    final stmt = _db.prepare(sql);
    final rows = stmt.select(params);
    stmt.close();
    return rows.map((r) => ObservationEntry.fromMap(r)).toList();
  }

  // ---------------------------------------------------------------------------
  // Medications DAO
  // ---------------------------------------------------------------------------

  void insertMedications(List<MedicationEntry> meds, {required int profileId}) {
    if (meds.isEmpty) return;
    _assertDocsOwned(meds.map((m) => m.docId), profileId);
    _db.execute('BEGIN TRANSACTION;');
    try {
      final stmt = _db.prepare('''
        INSERT INTO medications (
          id, doc_id, drug_name_raw, generic_name, dosage,
          frequency, duration_days, prescribed_at, page_num,
          bbox_json, confidence, is_user_verified, profile_id
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
      ''');
      for (final med in meds) {
        stmt.execute([
          med.id,
          med.docId,
          med.drugNameRaw,
          med.genericName,
          med.dosage,
          med.frequency,
          med.durationDays,
          med.prescribedAt,
          med.pageNum,
          med.bboxJson,
          med.confidence,
          med.isUserVerified ? 1 : 0,
          profileId,
        ]);
      }
      stmt.close();
      _db.execute('COMMIT;');
    } catch (e) {
      _db.execute('ROLLBACK;');
      rethrow;
    }
  }

  List<MedicationEntry> getMedicationsForDocument(
    String docId, {
    required int profileId,
  }) {
    final stmt = _db.prepare(
      'SELECT * FROM medications WHERE doc_id = ? AND profile_id = ? '
      'ORDER BY page_num ASC',
    );
    final rows = stmt.select([docId, profileId]);
    stmt.close();
    return rows.map((r) => MedicationEntry.fromMap(r)).toList();
  }

  List<MedicationEntry> getAllMedications({
    required int profileId,
    int? sinceTimestamp,
  }) {
    String sql = 'SELECT * FROM medications WHERE profile_id = ?';
    final params = <dynamic>[profileId];
    if (sinceTimestamp != null) {
      sql += ' AND prescribed_at >= ?';
      params.add(sinceTimestamp);
    }
    sql += ' ORDER BY prescribed_at DESC';
    final stmt = _db.prepare(sql);
    final rows = stmt.select(params);
    stmt.close();
    return rows.map((r) => MedicationEntry.fromMap(r)).toList();
  }

  // ---------------------------------------------------------------------------
  // Clinical Events DAO
  // ---------------------------------------------------------------------------

  void insertClinicalEvents(
    List<ClinicalEventEntry> events, {
    required int profileId,
  }) {
    if (events.isEmpty) return;
    _assertDocsOwned(events.map((e) => e.docId), profileId);
    _db.execute('BEGIN TRANSACTION;');
    try {
      final stmt = _db.prepare('''
        INSERT INTO clinical_events (
          id, doc_id, event_type, summary_text, event_date,
          page_num, bbox_json, confidence, profile_id
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
      ''');
      for (final event in events) {
        stmt.execute([
          event.id,
          event.docId,
          event.eventType.value,
          event.summaryText,
          event.eventDate,
          event.pageNum,
          event.bboxJson,
          event.confidence,
          profileId,
        ]);
      }
      stmt.close();
      _db.execute('COMMIT;');
    } catch (e) {
      _db.execute('ROLLBACK;');
      rethrow;
    }
  }

  List<ClinicalEventEntry> getClinicalEventsForDocument(
    String docId, {
    required int profileId,
  }) {
    final stmt = _db.prepare(
      'SELECT * FROM clinical_events WHERE doc_id = ? AND profile_id = ?',
    );
    final rows = stmt.select([docId, profileId]);
    stmt.close();
    return rows.map((r) => ClinicalEventEntry.fromMap(r)).toList();
  }

  // ---------------------------------------------------------------------------
  // Cloud Consent Logs DAO (prototype disclosure audit)
  // ---------------------------------------------------------------------------

  void insertConsentLog(CloudConsentEntry log, {required int profileId}) {
    final stmt = _db.prepare('''
      INSERT INTO cloud_consent_logs (
        id, timestamp, destination_provider, query_intent,
        disclosed_fields_json, payload_sha256, user_decision, profile_id
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?)
    ''');
    stmt.execute([
      log.id,
      log.timestamp,
      log.destinationProvider,
      log.queryIntent,
      log.disclosedFieldsJson,
      log.payloadSha256,
      log.userDecision.value,
      profileId,
    ]);
    stmt.close();
  }

  List<CloudConsentEntry> getAllConsentLogs({required int profileId}) {
    final stmt = _db.prepare(
      'SELECT * FROM cloud_consent_logs WHERE profile_id = ? ORDER BY timestamp DESC',
    );
    final rows = stmt.select([profileId]);
    stmt.close();
    return rows.map((r) => CloudConsentEntry.fromMap(r)).toList();
  }

  // ---------------------------------------------------------------------------
  // Conversational Chat Messages DAO
  // ---------------------------------------------------------------------------

  void insertChatMessage(ChatMessageEntry msg, {required int profileId}) {
    final stmt = _db.prepare('''
      INSERT INTO chat_messages (
        id, session_id, role, content, engine_type,
        citations_json, trend_json, created_at, latency_ms, is_deflected,
        profile_id
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
    ''');
    final map = msg.toMap();
    stmt.execute([
      map['id'],
      map['session_id'],
      map['role'],
      map['content'],
      map['engine_type'],
      map['citations_json'],
      map['trend_json'],
      map['created_at'],
      map['latency_ms'],
      map['is_deflected'],
      profileId,
    ]);
    stmt.close();
  }

  List<ChatMessageEntry> getChatMessages({
    required int profileId,
    String sessionId = 'default_session',
  }) {
    final stmt = _db.prepare(
      'SELECT * FROM chat_messages WHERE session_id = ? AND profile_id = ? '
      'ORDER BY created_at ASC',
    );
    final rows = stmt.select([sessionId, profileId]);
    stmt.close();
    return rows.map((r) => ChatMessageEntry.fromMap(r)).toList();
  }

  void clearChatMessages({
    required int profileId,
    String sessionId = 'default_session',
  }) {
    final stmt = _db.prepare(
      'DELETE FROM chat_messages WHERE session_id = ? AND profile_id = ?',
    );
    stmt.execute([sessionId, profileId]);
    stmt.close();
  }

  // ---------------------------------------------------------------------------
  // App Settings DAO (Key-Value, app-wide)
  // ---------------------------------------------------------------------------

  String? getSetting(String key) {
    try {
      final stmt = _db.prepare('SELECT value FROM app_settings WHERE key = ?');
      final rows = stmt.select([key]);
      stmt.close();
      if (rows.isEmpty) return null;
      return rows.first['value'] as String?;
    } catch (_) {
      return null;
    }
  }

  void deleteSetting(String key) {
    _db.execute('DELETE FROM app_settings WHERE key = ?', [key]);
  }

  void setSetting(String key, String value) {
    try {
      final stmt = _db.prepare(
        'INSERT OR REPLACE INTO app_settings (key, value) VALUES (?, ?)',
      );
      stmt.execute([key, value]);
      stmt.close();
    } catch (_) {}
  }

  // ---------------------------------------------------------------------------
  // Family pairing (pairing demo): one local pair row and the inbox.
  // App-wide like app_settings: there is one owner per phone.
  // ---------------------------------------------------------------------------

  Map<String, Object?>? getFamilyPair() {
    final rows = _db.select('SELECT * FROM family_pair WHERE id = 1');
    return rows.isEmpty ? null : Map<String, Object?>.from(rows.first);
  }

  void saveFamilyPair({
    required String pairId,
    required String peerUid,
    required String role,
    required int pairedAt,
  }) {
    _db.execute(
      'INSERT OR REPLACE INTO family_pair '
      '(id, pair_id, peer_uid, role, peer_name, paired_at) '
      "VALUES (1, ?, ?, ?, '', ?)",
      [pairId, peerUid, role, pairedAt],
    );
  }

  void setFamilyPeerName(String name) => _db.execute(
    'UPDATE family_pair SET peer_name = ? WHERE id = 1',
    [name],
  );

  void clearFamilyPair() => _db.execute('DELETE FROM family_pair');

  /// Returns false when the alert id is already in the inbox.
  bool insertInboxEntry({
    required String id,
    required String pairId,
    required String reportLabel,
    required String relativeDate,
    required String itemsJson,
    required int receivedAt,
  }) {
    _db.execute(
      'INSERT OR IGNORE INTO family_inbox '
      '(id, pair_id, report_label, relative_date, items_json, received_at) '
      'VALUES (?, ?, ?, ?, ?, ?)',
      [id, pairId, reportLabel, relativeDate, itemsJson, receivedAt],
    );
    return _db.updatedRows > 0;
  }

  List<Map<String, Object?>> getInboxEntries() => _db
      .select('SELECT * FROM family_inbox ORDER BY received_at DESC, id')
      .map((r) => Map<String, Object?>.from(r))
      .toList();

  int unreadInboxCount() =>
      _db.select('SELECT count(*) c FROM family_inbox WHERE is_read = 0')
              .first['c']
          as int;

  void markInboxRead() => _db.execute('UPDATE family_inbox SET is_read = 1');

  // ---------------------------------------------------------------------------
  // Database Wipe & Portability
  // ---------------------------------------------------------------------------

  /// Personal settings a vault wipe removes. The onboarding flag and the
  /// appearance choice stay: they say nothing about the person.
  static const wipedSettingKeys = [
    'user_profile_name',
    'user_profile_age',
    'user_profile_sex',
    Migrator.vaultOrphansKey,
  ];

  /// Vault wipe: deletes every record, the consent history, the send log,
  /// the family pair (with the paired person's name) and the personal
  /// settings. Profile 1 (the owner) stays.
  void wipeAllData() {
    _db.execute('PRAGMA foreign_keys = OFF;');
    _db.execute('BEGIN IMMEDIATE;');
    try {
      _db.execute('DELETE FROM observations;');
      _db.execute('DELETE FROM medications;');
      _db.execute('DELETE FROM clinical_events;');
      _db.execute('DELETE FROM documents;');
      _db.execute('DELETE FROM cloud_consent_logs;');
      _db.execute('DELETE FROM chat_messages;');
      _db.execute('DELETE FROM send_log;');
      // consents is append-only during normal use; a full wipe is the one
      // place it is cleared, so lift the triggers inside this transaction.
      _db.execute('DROP TRIGGER IF EXISTS consents_no_update;');
      _db.execute('DROP TRIGGER IF EXISTS consents_no_delete;');
      _db.execute('DELETE FROM consents;');
      Migrator.createConsentTriggers(_db);
      _db.execute('DELETE FROM profiles WHERE id <> ${ProfileIds.self};');
      _db.execute('DELETE FROM report_text;');
      _db.execute('DELETE FROM family_inbox;');
      _db.execute('DELETE FROM family_pair;');
      _db.execute(
        'DELETE FROM app_settings WHERE key IN '
        '(${List.filled(wipedSettingKeys.length, '?').join(', ')});',
        wipedSettingKeys,
      );
      _db.execute('COMMIT;');
    } catch (e) {
      _db.execute('ROLLBACK;');
      rethrow;
    } finally {
      _db.execute('PRAGMA foreign_keys = ON;');
    }
  }

  void dispose() {
    _db.close();
  }

  void close() => dispose();
}
