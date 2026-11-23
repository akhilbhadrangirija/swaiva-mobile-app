import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart';

import '../../app/config/app_constants.dart';
import 'models/chat_message_entry.dart';
import 'models/clinical_event_entry.dart';
import 'models/cloud_consent_entry.dart';
import 'models/document_entry.dart';
import 'models/medication_entry.dart';
import 'models/observation_entry.dart';

/// Local Relational Database implementation matching PRD Section 3 SQL schemas.
class AppDatabase {
  final Database _db;

  AppDatabase(this._db) {
    _initSchema();
  }

  /// Factory constructor for persistent application database
  static Future<AppDatabase> open({String? customPath}) async {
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

      final db = sqlite3.open(dbPath);
      return AppDatabase(db);
    } catch (_) {
      // In testing, desktop, web, or restricted environments, fallback gracefully to in-memory DB
      return openInMemory();
    }
  }

  /// Factory constructor for in-memory database used in tests
  static AppDatabase openInMemory() {
    final db = sqlite3.openInMemory();
    return AppDatabase(db);
  }

  void _initSchema() {
    _db.execute('PRAGMA foreign_keys = ON;');

    // 3.1 documents table
    _db.execute('''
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
    _db.execute('''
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
    _db.execute('''
      CREATE INDEX IF NOT EXISTS idx_obs_canonical_date ON observations(canonical_code, observed_at DESC);
    ''');

    // 3.3 medications table
    _db.execute('''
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
    _db.execute('''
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

    // 3.5 cloud_consent_logs table
    _db.execute('''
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

    // 3.6 OCR full-text search index (FTS5)
    _db.execute('''
      CREATE VIRTUAL TABLE IF NOT EXISTS ocr_fts USING fts5(
        doc_id,
        page_num,
        raw_text
      );
    ''');

    // 3.7 chat_messages table (Multi-turn conversational Q&A)
    _db.execute('''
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
    _db.execute('''
      CREATE INDEX IF NOT EXISTS idx_chat_messages_session ON chat_messages(session_id, created_at ASC);
    ''');

    // 3.8 app_settings table (Key-value persistence for onboarding, preferences)
    _db.execute('''
      CREATE TABLE IF NOT EXISTS app_settings (
        key TEXT PRIMARY KEY NOT NULL,
        value TEXT NOT NULL
      );
    ''');
  }

  // ---------------------------------------------------------------------------
  // Documents DAO
  // ---------------------------------------------------------------------------

  void insertDocument(DocumentEntry doc) {
    final stmt = _db.prepare('''
      INSERT INTO documents (
        id, title, doc_type, encrypted_file_path, mime_type,
        page_count, provider_name, report_date, imported_at,
        processing_status, error_message
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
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
    ]);
    stmt.close();
  }

  void updateDocument(DocumentEntry doc) {
    final stmt = _db.prepare('''
      UPDATE documents SET
        title = ?, doc_type = ?, encrypted_file_path = ?, mime_type = ?,
        page_count = ?, provider_name = ?, report_date = ?, imported_at = ?,
        processing_status = ?, error_message = ?
      WHERE id = ?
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
    ]);
    stmt.close();
  }

  DocumentEntry? getDocumentById(String id) {
    final stmt = _db.prepare('SELECT * FROM documents WHERE id = ?');
    final rows = stmt.select([id]);
    stmt.close();
    if (rows.isEmpty) return null;
    return DocumentEntry.fromMap(rows.first);
  }

  List<DocumentEntry> getAllDocuments({
    String? filterType,
    bool abnormalOnly = false,
  }) {
    String sql = 'SELECT d.* FROM documents d';
    final params = <dynamic>[];

    if (abnormalOnly) {
      sql += '''
        INNER JOIN observations o ON d.id = o.doc_id
        WHERE o.abnormal_flag IN ('HIGH', 'LOW', 'ABNORMAL')
      ''';
      if (filterType != null && filterType != 'All') {
        sql += ' AND d.doc_type = ?';
        params.add(filterType);
      }
      sql += ' GROUP BY d.id';
    } else if (filterType != null && filterType != 'All') {
      sql += ' WHERE d.doc_type = ?';
      params.add(filterType);
    }

    // Sort by report_date descending, falling back to imported_at
    sql += ' ORDER BY COALESCE(d.report_date, d.imported_at) DESC';

    final stmt = _db.prepare(sql);
    final rows = stmt.select(params);
    stmt.close();

    return rows.map((r) => DocumentEntry.fromMap(r)).toList();
  }

  List<DocumentEntry> searchDocuments(String query) {
    final pattern = '%$query%';
    final stmt = _db.prepare('''
      SELECT DISTINCT d.* FROM documents d
      LEFT JOIN observations o ON d.id = o.doc_id
      LEFT JOIN medications m ON d.id = m.doc_id
      WHERE d.title LIKE ?
         OR d.provider_name LIKE ?
         OR o.raw_test_name LIKE ?
         OR o.canonical_code LIKE ?
         OR m.drug_name_raw LIKE ?
         OR m.generic_name LIKE ?
      ORDER BY COALESCE(d.report_date, d.imported_at) DESC
    ''');
    final rows = stmt.select([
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

  void deleteDocument(String id) {
    final stmt = _db.prepare('DELETE FROM documents WHERE id = ?');
    stmt.execute([id]);
    stmt.close();
    try {
      final ftsStmt = _db.prepare('DELETE FROM ocr_fts WHERE doc_id = ?');
      ftsStmt.execute([id]);
      ftsStmt.close();
    } catch (_) {}
  }

  // ---------------------------------------------------------------------------
  // OCR Full-Text Search (FTS5) DAO
  // ---------------------------------------------------------------------------

  void insertOcrFts({
    required String docId,
    required int pageNum,
    required String rawText,
  }) {
    if (rawText.trim().isEmpty) return;
    try {
      final stmt = _db.prepare('''
        INSERT INTO ocr_fts (doc_id, page_num, raw_text)
        VALUES (?, ?, ?)
      ''');
      stmt.execute([docId, pageNum, rawText]);
      stmt.close();
    } catch (_) {}
  }

  List<Map<String, dynamic>> searchOcrFts(String query) {
    final sanitized = query.replaceAll(RegExp(r'["*^]'), ' ').trim();
    if (sanitized.isEmpty) return [];
    try {
      final stmt = _db.prepare('''
        SELECT doc_id, page_num, raw_text
        FROM ocr_fts
        WHERE ocr_fts MATCH ?
      ''');
      final rows = stmt.select([sanitized]);
      stmt.close();
      return rows.map((r) => Map<String, dynamic>.from(r)).toList();
    } catch (_) {
      return [];
    }
  }

  // ---------------------------------------------------------------------------
  // Observations DAO
  // ---------------------------------------------------------------------------

  void insertObservations(List<ObservationEntry> observations) {
    if (observations.isEmpty) return;
    _db.execute('BEGIN TRANSACTION;');
    try {
      final stmt = _db.prepare('''
        INSERT INTO observations (
          id, doc_id, canonical_code, raw_test_name, value_numeric,
          value_text, unit, ref_range_low, ref_range_high, ref_range_raw,
          abnormal_flag, observed_at, page_num, bbox_json, confidence,
          is_user_verified
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
      ''');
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
        ]);
      }
      stmt.close();
      _db.execute('COMMIT;');
    } catch (e) {
      _db.execute('ROLLBACK;');
      rethrow;
    }
  }

  void updateObservation(ObservationEntry obs) {
    final stmt = _db.prepare('''
      UPDATE observations SET
        canonical_code = ?, raw_test_name = ?, value_numeric = ?,
        value_text = ?, unit = ?, ref_range_low = ?, ref_range_high = ?,
        ref_range_raw = ?, abnormal_flag = ?, observed_at = ?, page_num = ?,
        bbox_json = ?, confidence = ?, is_user_verified = ?
      WHERE id = ?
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
    ]);
    stmt.close();
  }

  List<ObservationEntry> getObservationsForDocument(String docId) {
    final stmt = _db.prepare(
      'SELECT * FROM observations WHERE doc_id = ? ORDER BY page_num ASC',
    );
    final rows = stmt.select([docId]);
    stmt.close();
    return rows.map((r) => ObservationEntry.fromMap(r)).toList();
  }

  ObservationEntry? getObservationById(String id) {
    final stmt = _db.prepare(
      'SELECT * FROM observations WHERE id = ? LIMIT 1',
    );
    final rows = stmt.select([id]);
    stmt.close();
    if (rows.isEmpty) return null;
    return ObservationEntry.fromMap(rows.first);
  }

  List<ObservationEntry> getObservationsByCanonicalCode(String canonicalCode) {
    final stmt = _db.prepare('''
      SELECT * FROM observations
      WHERE canonical_code = ?
      ORDER BY observed_at ASC
    ''');
    final rows = stmt.select([canonicalCode]);
    stmt.close();
    return rows.map((r) => ObservationEntry.fromMap(r)).toList();
  }

  List<ObservationEntry> getDistinctBiomarkersWithCount({int minCount = 2}) {
    final stmt = _db.prepare('''
      SELECT canonical_code, COUNT(*) as cnt
      FROM observations
      GROUP BY canonical_code
      HAVING cnt >= ?
    ''');
    final rows = stmt.select([minCount]);
    stmt.close();

    final biomarkers = <ObservationEntry>[];
    for (final row in rows) {
      final code = row['canonical_code'] as String;
      final obsList = getObservationsByCanonicalCode(code);
      if (obsList.isNotEmpty) {
        biomarkers.add(obsList.last); // latest observation
      }
    }
    return biomarkers;
  }

  List<ObservationEntry> getAbnormalObservations({int? limit}) {
    String sql = '''
      SELECT * FROM observations
      WHERE abnormal_flag IN ('HIGH', 'LOW', 'ABNORMAL')
      ORDER BY observed_at DESC
    ''';
    if (limit != null) {
      sql += ' LIMIT $limit';
    }
    final stmt = _db.prepare(sql);
    final rows = stmt.select();
    stmt.close();
    return rows.map((r) => ObservationEntry.fromMap(r)).toList();
  }

  // ---------------------------------------------------------------------------
  // Medications DAO
  // ---------------------------------------------------------------------------

  void insertMedications(List<MedicationEntry> meds) {
    if (meds.isEmpty) return;
    _db.execute('BEGIN TRANSACTION;');
    try {
      final stmt = _db.prepare('''
        INSERT INTO medications (
          id, doc_id, drug_name_raw, generic_name, dosage,
          frequency, duration_days, prescribed_at, page_num,
          bbox_json, confidence, is_user_verified
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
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
        ]);
      }
      stmt.close();
      _db.execute('COMMIT;');
    } catch (e) {
      _db.execute('ROLLBACK;');
      rethrow;
    }
  }

  List<MedicationEntry> getMedicationsForDocument(String docId) {
    final stmt = _db.prepare(
      'SELECT * FROM medications WHERE doc_id = ? ORDER BY page_num ASC',
    );
    final rows = stmt.select([docId]);
    stmt.close();
    return rows.map((r) => MedicationEntry.fromMap(r)).toList();
  }

  List<MedicationEntry> getAllMedications({int? sinceTimestamp}) {
    String sql = 'SELECT * FROM medications';
    final params = <dynamic>[];
    if (sinceTimestamp != null) {
      sql += ' WHERE prescribed_at >= ?';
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

  void insertClinicalEvents(List<ClinicalEventEntry> events) {
    if (events.isEmpty) return;
    _db.execute('BEGIN TRANSACTION;');
    try {
      final stmt = _db.prepare('''
        INSERT INTO clinical_events (
          id, doc_id, event_type, summary_text, event_date,
          page_num, bbox_json, confidence
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?)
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
        ]);
      }
      stmt.close();
      _db.execute('COMMIT;');
    } catch (e) {
      _db.execute('ROLLBACK;');
      rethrow;
    }
  }

  List<ClinicalEventEntry> getClinicalEventsForDocument(String docId) {
    final stmt = _db.prepare('SELECT * FROM clinical_events WHERE doc_id = ?');
    final rows = stmt.select([docId]);
    stmt.close();
    return rows.map((r) => ClinicalEventEntry.fromMap(r)).toList();
  }

  // ---------------------------------------------------------------------------
  // Cloud Consent Logs DAO
  // ---------------------------------------------------------------------------

  void insertConsentLog(CloudConsentEntry log) {
    final stmt = _db.prepare('''
      INSERT INTO cloud_consent_logs (
        id, timestamp, destination_provider, query_intent,
        disclosed_fields_json, payload_sha256, user_decision
      ) VALUES (?, ?, ?, ?, ?, ?, ?)
    ''');
    stmt.execute([
      log.id,
      log.timestamp,
      log.destinationProvider,
      log.queryIntent,
      log.disclosedFieldsJson,
      log.payloadSha256,
      log.userDecision.value,
    ]);
    stmt.close();
  }

  List<CloudConsentEntry> getAllConsentLogs() {
    final stmt = _db.prepare(
      'SELECT * FROM cloud_consent_logs ORDER BY timestamp DESC',
    );
    final rows = stmt.select();
    stmt.close();
    return rows.map((r) => CloudConsentEntry.fromMap(r)).toList();
  }

  // ---------------------------------------------------------------------------
  // Conversational Chat Messages DAO
  // ---------------------------------------------------------------------------

  void insertChatMessage(ChatMessageEntry msg) {
    final stmt = _db.prepare('''
      INSERT INTO chat_messages (
        id, session_id, role, content, engine_type,
        citations_json, trend_json, created_at, latency_ms, is_deflected
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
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
    ]);
    stmt.close();
  }

  List<ChatMessageEntry> getChatMessages({String sessionId = 'default_session'}) {
    final stmt = _db.prepare(
      'SELECT * FROM chat_messages WHERE session_id = ? ORDER BY created_at ASC',
    );
    final rows = stmt.select([sessionId]);
    stmt.close();
    return rows.map((r) => ChatMessageEntry.fromMap(r)).toList();
  }

  void clearChatMessages({String sessionId = 'default_session'}) {
    final stmt = _db.prepare('DELETE FROM chat_messages WHERE session_id = ?');
    stmt.execute([sessionId]);
    stmt.close();
  }

  // ---------------------------------------------------------------------------
  // App Settings DAO (Key-Value)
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
  // Database Wipe & Portability
  // ---------------------------------------------------------------------------

  void wipeAllData() {
    _db.execute('PRAGMA foreign_keys = OFF;');
    _db.execute('DELETE FROM observations;');
    _db.execute('DELETE FROM medications;');
    _db.execute('DELETE FROM clinical_events;');
    _db.execute('DELETE FROM documents;');
    _db.execute('DELETE FROM cloud_consent_logs;');
    _db.execute('DELETE FROM chat_messages;');
    try {
      _db.execute('DELETE FROM ocr_fts;');
    } catch (_) {}
    _db.execute('PRAGMA foreign_keys = ON;');
  }

  void dispose() {
    _db.close();
  }

  void close() => dispose();
}
