import 'dart:convert';
import 'dart:io';

import 'package:mime/mime.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';
import '../../../core/database/models/cloud_consent_entry.dart';
import '../../../core/database/models/document_entry.dart';
import '../../../core/security/encrypted_vault.dart';
import '../../demo/demo_seed.dart';

/// Repository managing multi-source document ingestion, vault encryption,
/// data portability export, and cryptographic wipe.
class DocumentVaultRepository {
  final AppDatabase db;
  final EncryptedVault vault;
  final Uuid _uuid;

  /// Documents are imported into, read from and exported for this profile
  /// only. The vault wipe is the one app-wide operation.
  final int profileId;

  DocumentVaultRepository({
    required this.db,
    required this.vault,
    required this.profileId,
    Uuid? uuid,
  }) : _uuid = uuid ?? const Uuid();

  /// Ingests an incoming PDF or Image stream:
  /// 1. Generates UUIDv4 document_id
  /// 2. Encrypts into app-private vault with AES-256-GCM
  /// 3. Creates documents row with QUEUED status
  Future<DocumentEntry> ingestDocument({
    required File sourceFile,
    String? customTitle,
    DocType docType = DocType.labReport,
    String? providerName,
    int? reportDate,
    bool deleteSource = false,
  }) async {
    final docId = _uuid.v4();
    final fileName = p.basename(sourceFile.path);
    final title = customTitle ?? p.basenameWithoutExtension(fileName);
    final mimeType = lookupMimeType(sourceFile.path) ?? 'application/pdf';
    final relativeEncryptedPath = 'docs/$docId.enc';

    // Encrypt file into private vault
    await vault.encryptAndSaveFile(
      inputFile: sourceFile,
      relativePath: relativeEncryptedPath,
      deleteSource: deleteSource,
    );

    final docEntry = DocumentEntry(
      id: docId,
      title: title,
      docType: docType,
      encryptedFilePath: relativeEncryptedPath,
      mimeType: mimeType,
      pageCount: 1, // Will be updated during PDF rendering/OCR
      providerName: providerName,
      reportDate: reportDate,
      importedAt: DateTime.now().millisecondsSinceEpoch,
      processingStatus: ProcessingStatus.queued,
    );

    db.insertDocument(docEntry, profileId: profileId);
    return docEntry;
  }

  /// Ingests raw memory bytes (e.g. from camera scan or Share Intent stream)
  Future<DocumentEntry> ingestBytes({
    required List<int> bytes,
    required String title,
    required String mimeType,
    DocType docType = DocType.labReport,
    String? providerName,
    int? reportDate,
  }) async {
    final docId = _uuid.v4();
    final relativeEncryptedPath = 'docs/$docId.enc';

    await vault.encryptAndSaveBytes(
      plainBytes: bytes,
      relativePath: relativeEncryptedPath,
    );

    final docEntry = DocumentEntry(
      id: docId,
      title: title,
      docType: docType,
      encryptedFilePath: relativeEncryptedPath,
      mimeType: mimeType,
      pageCount: 1,
      providerName: providerName,
      reportDate: reportDate,
      importedAt: DateTime.now().millisecondsSinceEpoch,
      processingStatus: ProcessingStatus.queued,
    );

    db.insertDocument(docEntry, profileId: profileId);
    return docEntry;
  }

  /// Retrieves all documents matching optional filter chips
  List<DocumentEntry> getDocuments({
    String? filterType,
    bool abnormalOnly = false,
  }) {
    return db.getAllDocuments(
      profileId: profileId,
      filterType: filterType,
      abnormalOnly: abnormalOnly,
    );
  }

  /// Retrieves a single document by ID
  DocumentEntry? getDocumentById(String id) {
    return db.getDocumentById(id, profileId: profileId);
  }

  /// Decrypts and reads document bytes into memory for viewing
  Future<List<int>> getDecryptedDocumentBytes(String docId) async {
    final doc = db.getDocumentById(docId, profileId: profileId);
    if (doc == null) {
      throw ArgumentError('Document with ID $docId not found');
    }
    return vault.readAndDecrypt(relativePath: doc.encryptedFilePath);
  }

  /// Deletes a document, removing its SQLCipher rows and overwriting encrypted file
  Future<void> deleteDocument(String docId) async {
    final doc = db.getDocumentById(docId, profileId: profileId);
    if (doc != null) {
      await vault.deleteFile(doc.encryptedFilePath);
      db.deleteDocument(docId, profileId: profileId);
    }
  }

  /// Export All Data (FEAT-01.4):
  /// Generates swaiva_export.json + decrypted original documents in target directory
  Future<File> exportAllData({required Directory targetDirectory}) async {
    if (!await targetDirectory.exists()) {
      await targetDirectory.create(recursive: true);
    }

    final allDocs = db.getAllDocuments(profileId: profileId);
    final exportDocs = <Map<String, dynamic>>[];
    final exportObs = <Map<String, dynamic>>[];
    final exportMeds = <Map<String, dynamic>>[];
    final exportEvents = <Map<String, dynamic>>[];

    final exportData = <String, dynamic>{
      'version': '1.0.0',
      'exported_at': DateTime.now().toIso8601String(),
      'documents': exportDocs,
      'observations': exportObs,
      'medications': exportMeds,
      'clinical_events': exportEvents,
      'cloud_consent_logs': db
          .getAllConsentLogs(profileId: profileId)
          .map((CloudConsentEntry c) => c.toMap())
          .toList(),
    };

    final filesExportDir = Directory(p.join(targetDirectory.path, 'files'));
    if (!await filesExportDir.exists()) {
      await filesExportDir.create(recursive: true);
    }

    for (final doc in allDocs) {
      exportDocs.add(doc.toMap());

      final obs = db.getObservationsForDocument(doc.id, profileId: profileId);
      exportObs.addAll(obs.map((o) => o.toMap()));

      final meds = db.getMedicationsForDocument(doc.id, profileId: profileId);
      exportMeds.addAll(meds.map((m) => m.toMap()));

      final events = db.getClinicalEventsForDocument(doc.id, profileId: profileId);
      exportEvents.addAll(events.map((e) => e.toMap()));

      // Decrypt copy for export
      try {
        final decryptedBytes = await vault.readAndDecrypt(
          relativePath: doc.encryptedFilePath,
        );
        final ext = doc.mimeType == 'application/pdf' ? 'pdf' : 'jpg';
        final fileOut = File(p.join(filesExportDir.path, '${doc.id}.$ext'));
        await fileOut.writeAsBytes(decryptedBytes);
      } catch (_) {
        // Continue export even if single file is missing
      }
    }

    final jsonFile = File(p.join(targetDirectory.path, 'swaiva_export.json'));
    await jsonFile.writeAsString(
      const JsonEncoder.withIndent('  ').convert(exportData),
    );
    return jsonFile;
  }

  /// Complete Vault Wipe (FEAT-01.4):
  /// Overwrites and deletes all encrypted files and wipes all SQLite tables
  Future<void> wipeVault() async {
    await vault.wipeVault();
    db.wipeAllData();
  }

  /// Seeds fictional demo reports for both profiles (you and a parent).
  /// See `DemoSeed` (spec: the parent's 95, 104, 110 fasting glucose).
  Future<void> seedDemoData() =>
      DemoSeed.seedBoth(db: db, vault: vault);
}
