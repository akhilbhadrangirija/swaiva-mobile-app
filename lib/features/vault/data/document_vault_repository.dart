import 'dart:convert';
import 'dart:io';

import 'package:mime/mime.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';
import '../../../core/database/models/cloud_consent_entry.dart';
import '../../../core/database/models/document_entry.dart';
import '../../../core/database/models/medication_entry.dart';
import '../../../core/database/models/observation_entry.dart';
import '../../../core/security/encrypted_vault.dart';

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

  /// Seeds realistic demo clinical documents and observations for interactive walkthrough
  Future<void> seedDemoData() async {
    if (db.getAllDocuments(profileId: profileId).isNotEmpty) return;

    // Report 1: Jan 2026 (Dr. Lal PathLabs)
    final doc1 = await ingestBytes(
      bytes: utf8.encode(
        'Sample Report 1: Dr Lal PathLabs - HbA1c 6.8%, Fasting Glucose 110 mg/dL, Total Cholesterol 195 mg/dL, Metformin 500mg',
      ),
      title: 'Dr Lal PathLabs - Comprehensive Panel',
      mimeType: 'application/pdf',
      docType: DocType.labReport,
      providerName: 'Dr. Lal PathLabs',
      reportDate: DateTime(2026, 1, 15).millisecondsSinceEpoch,
    );
    db.updateDocument(
      doc1.copyWith(processingStatus: ProcessingStatus.verified),
      profileId: profileId,
    );

    db.insertObservations([
      ObservationEntry(
        id: _uuid.v4(),
        docId: doc1.id,
        canonicalCode: 'HBA1C',
        rawTestName: 'Glycosylated Hemoglobin (HbA1c)',
        valueNumeric: 6.8,
        valueText: '6.8',
        unit: '%',
        refRangeLow: 4.0,
        refRangeHigh: 5.6,
        refRangeRaw: '4.0 - 5.6',
        abnormalFlag: AbnormalFlag.high,
        observedAt: doc1.reportDate!,
        pageNum: 1,
        bboxJson: '[0.12, 0.28, 0.45, 0.33]',
        confidence: 0.96,
      ),
      ObservationEntry(
        id: _uuid.v4(),
        docId: doc1.id,
        canonicalCode: 'GLUCOSE_FASTING',
        rawTestName: 'Fasting Plasma Glucose',
        valueNumeric: 110.0,
        valueText: '110',
        unit: 'mg/dL',
        refRangeLow: 70.0,
        refRangeHigh: 99.0,
        refRangeRaw: '70 - 99',
        abnormalFlag: AbnormalFlag.high,
        observedAt: doc1.reportDate!,
        pageNum: 1,
        bboxJson: '[0.12, 0.35, 0.45, 0.40]',
        confidence: 0.94,
      ),
      ObservationEntry(
        id: _uuid.v4(),
        docId: doc1.id,
        canonicalCode: 'CHOLESTEROL_TOTAL',
        rawTestName: 'Total Cholesterol',
        valueNumeric: 195.0,
        valueText: '195',
        unit: 'mg/dL',
        refRangeLow: 0.0,
        refRangeHigh: 200.0,
        refRangeRaw: '< 200',
        abnormalFlag: AbnormalFlag.normal,
        observedAt: doc1.reportDate!,
        pageNum: 1,
        bboxJson: '[0.12, 0.42, 0.45, 0.47]',
        confidence: 0.92,
      ),
    ], profileId: profileId);

    db.insertMedications([
      MedicationEntry(
        id: _uuid.v4(),
        docId: doc1.id,
        drugNameRaw: 'Metformin Hydrochloride',
        genericName: 'Metformin',
        dosage: '500 mg',
        frequency: 'Twice daily',
        durationDays: 90,
        prescribedAt: doc1.reportDate!,
        pageNum: 1,
        bboxJson: '[0.12, 0.55, 0.60, 0.60]',
        confidence: 0.95,
      ),
    ], profileId: profileId);

    // Report 2: Aug 2025 (Apollo Diagnostics)
    final doc2 = await ingestBytes(
      bytes: utf8.encode(
        'Sample Report 2: Apollo Diagnostics - HbA1c 6.2%, Fasting Glucose 104 mg/dL, Total Cholesterol 210 mg/dL',
      ),
      title: 'Apollo Diagnostics - Diabetes Screening',
      mimeType: 'application/pdf',
      docType: DocType.labReport,
      providerName: 'Apollo Diagnostics',
      reportDate: DateTime(2025, 8, 10).millisecondsSinceEpoch,
    );
    db.updateDocument(
      doc2.copyWith(processingStatus: ProcessingStatus.verified),
      profileId: profileId,
    );

    db.insertObservations([
      ObservationEntry(
        id: _uuid.v4(),
        docId: doc2.id,
        canonicalCode: 'HBA1C',
        rawTestName: 'HbA1c Glycated Hemoglobin',
        valueNumeric: 6.2,
        valueText: '6.2',
        unit: '%',
        refRangeLow: 4.0,
        refRangeHigh: 5.6,
        refRangeRaw: '4.0 - 5.6',
        abnormalFlag: AbnormalFlag.high,
        observedAt: doc2.reportDate!,
        pageNum: 1,
        bboxJson: '[0.15, 0.30, 0.48, 0.35]',
        confidence: 0.95,
      ),
      ObservationEntry(
        id: _uuid.v4(),
        docId: doc2.id,
        canonicalCode: 'GLUCOSE_FASTING',
        rawTestName: 'Fasting Blood Sugar',
        valueNumeric: 104.0,
        valueText: '104',
        unit: 'mg/dL',
        refRangeLow: 70.0,
        refRangeHigh: 99.0,
        refRangeRaw: '70 - 99',
        abnormalFlag: AbnormalFlag.high,
        observedAt: doc2.reportDate!,
        pageNum: 1,
        bboxJson: '[0.15, 0.37, 0.48, 0.42]',
        confidence: 0.91,
      ),
      ObservationEntry(
        id: _uuid.v4(),
        docId: doc2.id,
        canonicalCode: 'CHOLESTEROL_TOTAL',
        rawTestName: 'Total Cholesterol',
        valueNumeric: 210.0,
        valueText: '210',
        unit: 'mg/dL',
        refRangeLow: 0.0,
        refRangeHigh: 200.0,
        refRangeRaw: '< 200',
        abnormalFlag: AbnormalFlag.high,
        observedAt: doc2.reportDate!,
        pageNum: 1,
        bboxJson: '[0.15, 0.44, 0.48, 0.49]',
        confidence: 0.88,
      ),
    ], profileId: profileId);

    // Report 3: Feb 2025 (SRL Diagnostics)
    final doc3 = await ingestBytes(
      bytes: utf8.encode(
        'Sample Report 3: SRL Diagnostics - HbA1c 5.7%, Fasting Glucose 95 mg/dL, Total Cholesterol 228 mg/dL',
      ),
      title: 'SRL Diagnostics - Routine Health Checkup',
      mimeType: 'application/pdf',
      docType: DocType.labReport,
      providerName: 'SRL Diagnostics',
      reportDate: DateTime(2025, 2, 20).millisecondsSinceEpoch,
    );
    db.updateDocument(
      doc3.copyWith(processingStatus: ProcessingStatus.verified),
      profileId: profileId,
    );

    db.insertObservations([
      ObservationEntry(
        id: _uuid.v4(),
        docId: doc3.id,
        canonicalCode: 'HBA1C',
        rawTestName: 'HbA1c',
        valueNumeric: 5.7,
        valueText: '5.7',
        unit: '%',
        refRangeLow: 4.0,
        refRangeHigh: 5.6,
        refRangeRaw: '4.0 - 5.6',
        abnormalFlag: AbnormalFlag.high,
        observedAt: doc3.reportDate!,
        pageNum: 1,
        bboxJson: '[0.10, 0.25, 0.42, 0.30]',
        confidence: 0.95,
      ),
      ObservationEntry(
        id: _uuid.v4(),
        docId: doc3.id,
        canonicalCode: 'GLUCOSE_FASTING',
        rawTestName: 'Glucose Fasting',
        valueNumeric: 95.0,
        valueText: '95',
        unit: 'mg/dL',
        refRangeLow: 70.0,
        refRangeHigh: 99.0,
        refRangeRaw: '70 - 99',
        abnormalFlag: AbnormalFlag.normal,
        observedAt: doc3.reportDate!,
        pageNum: 1,
        bboxJson: '[0.10, 0.32, 0.42, 0.37]',
        confidence: 0.90,
      ),
      ObservationEntry(
        id: _uuid.v4(),
        docId: doc3.id,
        canonicalCode: 'CHOLESTEROL_TOTAL',
        rawTestName: 'Serum Cholesterol',
        valueNumeric: 228.0,
        valueText: '228',
        unit: 'mg/dL',
        refRangeLow: 0.0,
        refRangeHigh: 200.0,
        refRangeRaw: '< 200',
        abnormalFlag: AbnormalFlag.high,
        observedAt: doc3.reportDate!,
        pageNum: 1,
        bboxJson: '[0.10, 0.39, 0.42, 0.44]',
        confidence: 0.89,
      ),
    ], profileId: profileId);
  }
}
