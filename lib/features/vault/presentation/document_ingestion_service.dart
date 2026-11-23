import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_mlkit_document_scanner/google_mlkit_document_scanner.dart';
import 'package:intl/intl.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_typography.dart';
import '../../../core/ai/local_document_extractor.dart';
import '../../extraction/presentation/report_read_flow.dart';
import 'vault_providers.dart';

/// Centralized service handling camera scanning, file import, and on-device OCR extraction.
class DocumentIngestionService {
  /// Scans documents via Google ML Kit Document Scanner, encrypts into vault, and runs OCR.
  static Future<int?> scanDocument({
    required BuildContext context,
    required WidgetRef ref,
    void Function(String status)? onProgress,
  }) async {
    try {
      final scanner = DocumentScanner(
        options: DocumentScannerOptions(
          mode: ScannerMode.full,
          pageLimit: 10,
          isGalleryImport: true,
        ),
      );

      final result = await scanner.scanDocument();
      final images = result.images;
      if (images == null || images.isEmpty) {
        return null;
      }

      onProgress?.call('Encrypting scans into private vault...');
      final repo = ref.read(documentVaultRepositoryProvider);
      final db = ref.read(databaseProvider);
      final dict = await ref.read(biomarkerDictionaryProvider.future);
      final extractor = LocalDocumentExtractor(dictionary: dict);

      int totalExtracted = 0;
      for (int i = 0; i < images.length; i++) {
        final path = images[i];
        final file = File(path);
        if (await file.exists()) {
          onProgress?.call('Encrypting scan ${i + 1} of ${images.length}...');
          final bytes = await file.readAsBytes();
          final doc = await repo.ingestBytes(
            bytes: bytes,
            title: 'Scan ${DateFormat("dd MMM yyyy").format(DateTime.now())}',
            mimeType: 'image/jpeg',
            reportDate: DateTime.now().millisecondsSinceEpoch,
          );

          try {
            // Everyday phones: Gemini (read_report on) or manual entry,
            // reviewed before saving. Flagships keep on-device extraction.
            final handled = context.mounted
                ? await ReportReadFlow.runIfNotFlagship(
                    context,
                    ref,
                    doc: doc,
                    bytes: bytes,
                    profileId: repo.profileId,
                  )
                : null;
            if (handled != null) {
              totalExtracted += handled;
              continue;
            }
            onProgress?.call('Extracting facts from scan ${i + 1}...');
            final summary = await extractor.extractAndSaveDocument(
              docId: doc.id,
              bytes: bytes,
              mimeType: doc.mimeType,
              db: db,
              profileId: repo.profileId,
            );
            totalExtracted += summary.observations.length;
          } catch (ocrError) {
            debugPrint('On-device OCR extraction error: $ocrError');
          }
        }
      }

      ref.read(documentListProvider.notifier).refresh();

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              totalExtracted > 0
                  ? 'Report scanned and $totalExtracted facts extracted to vault!'
                  : 'Report saved to vault. Tap "Extract Facts" on the timeline to parse.',
            ),
            backgroundColor: AppColors.soft,
          ),
        );
      }
      return totalExtracted;
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Document scanner notice: $e'),
            backgroundColor: AppColors.soft,
          ),
        );
      }
      return null;
    }
  }

  /// Imports PDFs or images via FilePicker, encrypts into vault, and runs OCR.
  static Future<int?> pickFiles({
    required BuildContext context,
    required WidgetRef ref,
    void Function(String status)? onProgress,
  }) async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png'],
        allowMultiple: true,
      );

      if (result == null || result.files.isEmpty) {
        return null;
      }

      onProgress?.call('Encrypting files into private vault...');
      final repo = ref.read(documentVaultRepositoryProvider);
      final db = ref.read(databaseProvider);
      final dict = await ref.read(biomarkerDictionaryProvider.future);
      final extractor = LocalDocumentExtractor(dictionary: dict);

      int totalExtracted = 0;
      for (int i = 0; i < result.files.length; i++) {
        final f = result.files[i];
        if (f.path != null) {
          onProgress?.call('Encrypting ${f.name}...');
          final file = File(f.path!);
          final bytes = await file.readAsBytes();
          final isPdf = f.extension?.toLowerCase() == 'pdf';
          final doc = await repo.ingestBytes(
            bytes: bytes,
            title: f.name,
            mimeType: isPdf ? 'application/pdf' : 'image/${f.extension}',
            reportDate: DateTime.now().millisecondsSinceEpoch,
          );

          try {
            // Everyday phones: Gemini (read_report on) or manual entry,
            // reviewed before saving. Flagships keep on-device extraction.
            final handled = context.mounted
                ? await ReportReadFlow.runIfNotFlagship(
                    context,
                    ref,
                    doc: doc,
                    bytes: bytes,
                    profileId: repo.profileId,
                  )
                : null;
            if (handled != null) {
              totalExtracted += handled;
              continue;
            }
            onProgress?.call('Extracting facts from ${f.name}...');
            final summary = await extractor.extractAndSaveDocument(
              docId: doc.id,
              bytes: bytes,
              mimeType: doc.mimeType,
              db: db,
              profileId: repo.profileId,
            );
            totalExtracted += summary.observations.length;
          } catch (ocrError) {
            debugPrint('On-device OCR extraction error: $ocrError');
          }
        }
      }

      ref.read(documentListProvider.notifier).refresh();

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              totalExtracted > 0
                  ? 'Imported and extracted $totalExtracted facts into vault!'
                  : 'File imported to vault. Tap "Extract Facts" to parse.',
            ),
            backgroundColor: AppColors.soft,
          ),
        );
      }
      return totalExtracted;
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('File import notice: $e'),
            backgroundColor: AppColors.soft,
          ),
        );
      }
      return null;
    }
  }

  /// Opens the "Add a record" bottom modal sheet matching the design.
  static Future<void> showAddRecordSheet({
    required BuildContext context,
    required WidgetRef ref,
    VoidCallback? onScanSelected,
    VoidCallback? onPickSelected,
    VoidCallback? onDone,
  }) async {
    await showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        return SafeArea(
          top: false,
          child: Container(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 28),
            decoration: const BoxDecoration(
              color: Color(0xFF10171F),
              borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
              border: Border(
                top: BorderSide(color: Color(0x24CADDEF), width: 1),
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 14),
                    decoration: BoxDecoration(
                      color: const Color(0x33CADDEF),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
                const Text(
                  'Add a record',
                  style: TextStyle(
                    fontFamily: AppTypography.fontSans,
                    fontSize: 19,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.6,
                    color: AppColors.bright,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Files are encrypted on this phone the moment they arrive, then read on-device. Nothing is uploaded.',
                  style: TextStyle(
                    fontFamily: AppTypography.fontSans,
                    fontSize: 14,
                    height: 1.5,
                    color: Color(0xFF8CA0B1),
                  ),
                ),
                const SizedBox(height: 14),

                // Option 1: Scan document
                _buildSheetOption(
                  icon: Icons.camera_alt_outlined,
                  iconBg: const Color(0x246FB1FF),
                  iconColor: AppColors.blue,
                  title: 'Scan document',
                  subtitle: 'Camera · multi-page · auto edge detection',
                  onTap: () async {
                    Navigator.pop(ctx);
                    if (onScanSelected != null) {
                      onScanSelected();
                    } else {
                      final count = await scanDocument(
                        context: context,
                        ref: ref,
                      );
                      if (count != null && onDone != null) onDone();
                    }
                  },
                ),
                const SizedBox(height: 8),

                // Option 2: Import PDF or image
                _buildSheetOption(
                  icon: Icons.upload_file_outlined,
                  iconBg: const Color(0x26B6A2FF),
                  iconColor: const Color(0xFFD8CCFF),
                  title: 'Import PDF or image',
                  subtitle:
                      'From Files, Downloads or Gallery · multiple allowed',
                  onTap: () async {
                    Navigator.pop(ctx);
                    if (onPickSelected != null) {
                      onPickSelected();
                    } else {
                      final count = await pickFiles(context: context, ref: ref);
                      if (count != null && onDone != null) onDone();
                    }
                  },
                ),
                const SizedBox(height: 8),

                // Option 3: Demo Lab Records
                _buildSheetOption(
                  icon: Icons.auto_stories_outlined,
                  iconBg: const Color(0x293D9A7A),
                  iconColor: const Color(0xFF8FE0BD),
                  title: 'Load Sample Lab Reports (Demo)',
                  subtitle:
                      'Populate 3 realistic reports (HbA1c, Glucose, Lipids) instantly',
                  onTap: () async {
                    Navigator.pop(ctx);
                    await ref
                        .read(documentListProvider.notifier)
                        .seedDemoData();
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Sample health records loaded into vault!',
                          ),
                          backgroundColor: AppColors.soft,
                        ),
                      );
                      if (onDone != null) onDone();
                    }
                  },
                ),
                const SizedBox(height: 16),

                // Zero-egress chip
                const Center(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.lock_outline,
                        size: 14,
                        color: Color(0xFF8CA0B1),
                      ),
                      SizedBox(width: 6),
                      Text(
                        'AES-256-GCM VAULT · WORKS OFFLINE',
                        style: TextStyle(
                          fontFamily: AppTypography.fontMono,
                          fontSize: 8.5,
                          fontWeight: FontWeight.w500,
                          letterSpacing: 0.8,
                          color: Color(0xFF8CA0B1),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  static Widget _buildSheetOption({
    required IconData icon,
    required Color iconBg,
    required Color iconColor,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          color: const Color(0x09FFFFFF),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0x1CCADDEF)),
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: iconBg,
                borderRadius: BorderRadius.circular(13),
              ),
              child: Center(child: Icon(icon, color: iconColor, size: 20)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontFamily: AppTypography.fontSans,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: AppColors.bright,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontFamily: AppTypography.fontSans,
                      fontSize: 12,
                      color: AppColors.muted,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
