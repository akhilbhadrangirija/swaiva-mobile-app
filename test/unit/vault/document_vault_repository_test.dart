import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:swaiva_app/core/database/app_database.dart';
import 'package:swaiva_app/core/database/models/document_entry.dart';
import 'package:swaiva_app/core/security/encrypted_vault.dart';
import 'package:swaiva_app/core/security/keystore_provider.dart';
import 'package:swaiva_app/features/vault/data/document_vault_repository.dart';

void main() {
  late Directory tempVaultDir;
  late AppDatabase db;
  late EncryptedVault vault;
  late DocumentVaultRepository repository;

  setUp(() async {
    tempVaultDir = await Directory.systemTemp.createTemp('swaiva_repo_vault_');
    db = AppDatabase.openInMemory();
    vault = EncryptedVault(
      keystoreProvider: KeystoreProvider(),
      customVaultDir: tempVaultDir.path,
    );
    repository = DocumentVaultRepository(db: db, vault: vault, profileId: 1);
  });

  tearDown(() async {
    db.dispose();
    if (await tempVaultDir.exists()) {
      await tempVaultDir.delete(recursive: true);
    }
  });

  test(
    'Ingest bytes encrypts in vault and creates QUEUED document record',
    () async {
      final rawPdfBytes = utf8.encode('%PDF-1.4 Synthetic Lab Report Content');

      final doc = await repository.ingestBytes(
        bytes: rawPdfBytes,
        title: 'Dr Lal PathLabs Blood Test',
        mimeType: 'application/pdf',
        docType: DocType.labReport,
        providerName: 'Dr. Lal PathLabs',
        reportDate: 1770000000000,
      );

      expect(doc.id.isNotEmpty, isTrue);
      expect(doc.processingStatus, ProcessingStatus.queued);
      expect(doc.encryptedFilePath, 'docs/${doc.id}.enc');

      // Verify stored file on disk is encrypted
      final encryptedFile = File(
        '${tempVaultDir.path}/${doc.encryptedFilePath}',
      );
      expect(await encryptedFile.exists(), isTrue);
      final rawDiskBytes = await encryptedFile.readAsBytes();
      expect(String.fromCharCodes(rawDiskBytes).contains('%PDF-1.4'), isFalse);

      // Verify decrypted retrieval
      final decryptedBytes = await repository.getDecryptedDocumentBytes(doc.id);
      expect(
        utf8.decode(decryptedBytes),
        '%PDF-1.4 Synthetic Lab Report Content',
      );
    },
  );

  test(
    'Export all data generates swaiva_export.json and decrypted files',
    () async {
      final rawBytes = utf8.encode('Sample Lab Document For Export');
      final doc = await repository.ingestBytes(
        bytes: rawBytes,
        title: 'Thyrocare Profile',
        mimeType: 'application/pdf',
      );

      final exportDir = await Directory.systemTemp.createTemp(
        'swaiva_export_test_',
      );

      final exportJsonFile = await repository.exportAllData(
        targetDirectory: exportDir,
      );
      expect(await exportJsonFile.exists(), isTrue);

      final jsonContent = jsonDecode(
        await exportJsonFile.readAsString(),
      ) as Map<String, dynamic>;
      expect(jsonContent['version'], '1.0.0');
      expect((jsonContent['documents'] as List).length, 1);
      expect(jsonContent['documents'][0]['id'], doc.id);

      // Verify decrypted copy
      final decryptedFile = File('${exportDir.path}/files/${doc.id}.pdf');
      expect(await decryptedFile.exists(), isTrue);
      expect(
        await decryptedFile.readAsString(),
        'Sample Lab Document For Export',
      );

      await exportDir.delete(recursive: true);
    },
  );

  test('Wipe vault deletes database records and vault files', () async {
    final rawBytes = utf8.encode('Secret Data');
    final doc = await repository.ingestBytes(
      bytes: rawBytes,
      title: 'Sensitive Scan',
      mimeType: 'image/jpeg',
    );

    expect(await vault.fileExists(doc.encryptedFilePath), isTrue);
    expect(repository.getDocuments().length, 1);

    await repository.wipeVault();

    expect(await vault.fileExists(doc.encryptedFilePath), isFalse);
    expect(repository.getDocuments().isEmpty, isTrue);
  });
}
