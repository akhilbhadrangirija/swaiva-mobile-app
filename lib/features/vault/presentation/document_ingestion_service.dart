import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_mlkit_document_scanner/google_mlkit_document_scanner.dart';
import 'package:intl/intl.dart';

import '../../../app/theme/app_typography.dart';
import '../../../app/theme/swaiva_colors.dart';
import '../../../core/ai/local_document_extractor.dart';
import '../../../shared/widgets/sw_components.dart';
import '../../extraction/presentation/report_read_flow.dart';
import 'vault_providers.dart';

/// Centralized service handling camera scanning, file import, and on-device OCR extraction.
class DocumentIngestionService {
  static bool _importing = false;

  /// True while a scan or upload import is running.
  static bool get isImporting => _importing;

  /// Runs [run] unless another import is running; then calls [onBusy] and
  /// returns null. The progress screen can be closed mid-import and the add
  /// button stays on screen, so a second tap must not start a second import
  /// on top of the first (two review flows, two progress screens).
  @visibleForTesting
  static Future<T?> exclusive<T>(
    Future<T?> Function() run, {
    VoidCallback? onBusy,
  }) async {
    if (_importing) {
      onBusy?.call();
      return null;
    }
    _importing = true;
    try {
      return await run();
    } finally {
      _importing = false;
    }
  }

  static void _busyNotice(BuildContext context) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('An import is still running. Try again when it ends.'),
      ),
    );
  }

  /// Scans documents via Google ML Kit Document Scanner, encrypts into vault, and runs OCR.
  static Future<int?> scanDocument({
    required BuildContext context,
    required WidgetRef ref,
    void Function(String status)? onProgress,
  }) => exclusive(
    () => _scanDocument(context: context, ref: ref, onProgress: onProgress),
    onBusy: () => _busyNotice(context),
  );

  static Future<int?> _scanDocument({
    required BuildContext context,
    required WidgetRef ref,
    void Function(String status)? onProgress,
  }) async {
    _ImportProgress? progress;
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

      if (context.mounted) {
        progress = _ImportProgress.show(
          context,
          title: images.length == 1
              ? 'Reading your scan'
              : 'Reading ${images.length} scans',
        );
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
          progress?.step.value = 0;
          onProgress?.call('Encrypting scan ${i + 1} of ${images.length}...');
          final bytes = await file.readAsBytes();
          final doc = await repo.ingestBytes(
            bytes: bytes,
            title: 'Scan ${DateFormat("dd MMM yyyy").format(DateTime.now())}',
            mimeType: 'image/jpeg',
            reportDate: DateTime.now().millisecondsSinceEpoch,
          );
          progress?.step.value = 1;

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
      progress?.close();

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              totalExtracted > 0
                  ? 'Report scanned and $totalExtracted facts extracted to vault!'
                  : 'Report saved to vault. Tap "Extract Facts" on the timeline to parse.',
            ),
          ),
        );
      }
      return totalExtracted;
    } catch (e) {
      progress?.close();
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Document scanner notice: $e')));
      }
      return null;
    }
  }

  /// Imports PDFs or images via FilePicker, encrypts into vault, and runs OCR.
  static Future<int?> pickFiles({
    required BuildContext context,
    required WidgetRef ref,
    void Function(String status)? onProgress,
  }) => exclusive(
    () => _pickFiles(context: context, ref: ref, onProgress: onProgress),
    onBusy: () => _busyNotice(context),
  );

  static Future<int?> _pickFiles({
    required BuildContext context,
    required WidgetRef ref,
    void Function(String status)? onProgress,
  }) async {
    _ImportProgress? progress;
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png'],
        allowMultiple: true,
      );

      if (result == null || result.files.isEmpty) {
        return null;
      }

      if (context.mounted) {
        progress = _ImportProgress.show(
          context,
          title: result.files.length == 1
              ? 'Reading ${result.files.first.name}'
              : 'Reading ${result.files.length} files',
        );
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
          progress?.step.value = 0;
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
          progress?.step.value = 1;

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
      progress?.close();

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              totalExtracted > 0
                  ? 'Imported and extracted $totalExtracted facts into vault!'
                  : 'File imported to vault. Tap "Extract Facts" to parse.',
            ),
          ),
        );
      }
      return totalExtracted;
    } catch (e) {
      progress?.close();
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('File import notice: $e')));
      }
      return null;
    }
  }

  /// Opens the "Add a record" sheet (design `openImport`): scan, upload or
  /// load the sample reports.
  static Future<void> showAddRecordSheet({
    required BuildContext context,
    required WidgetRef ref,
    VoidCallback? onScanSelected,
    VoidCallback? onPickSelected,
    VoidCallback? onDone,
  }) async {
    // Same look as showSwSheet, on the root navigator so the sheet covers
    // the bottom nav.
    await showSwSheet<void>(context, useRootNavigator: true, (ctx) {
      final sc = ctx.sw;
      return SwSheet(
        title: 'Add a record',
        subtitle:
            'Encrypted on this phone the moment it arrives, then read on '
            'the phone.',
        children: [
          SwOption(
            key: const ValueKey('add-record-scan'),
            icon: Icons.photo_camera_outlined,
            title: 'Scan a report',
            subtitle: 'Camera, multi-page, with edge detection',
            onTap: () async {
              Navigator.pop(ctx);
              if (onScanSelected != null) {
                onScanSelected();
              } else {
                final count = await scanDocument(context: context, ref: ref);
                if (count != null && onDone != null) onDone();
              }
            },
          ),
          SwOption(
            key: const ValueKey('add-record-upload'),
            icon: Icons.upload_file_outlined,
            tone: IconChipTone.violet,
            title: 'Upload PDF or image',
            subtitle: 'From files, downloads or gallery · several at once',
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
          SwOption(
            key: const ValueKey('add-record-sample'),
            icon: Icons.description_outlined,
            tone: IconChipTone.green,
            title: 'Use sample reports',
            subtitle: 'Fictional demo reports: HbA1c, glucose, lipids',
            onTap: () async {
              Navigator.pop(ctx);
              await ref.read(documentListProvider.notifier).seedDemoData();
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Sample health records loaded into vault!'),
                  ),
                );
                if (onDone != null) onDone();
              }
            },
          ),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.lock_outline, size: 13, color: sc.textMuted),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  'AES-256 VAULT · OCR ON THIS PHONE',
                  textAlign: TextAlign.center,
                  style: AppTypography.eyebrow.copyWith(
                    color: sc.textMuted,
                    letterSpacing: 0.8,
                  ),
                ),
              ),
            ],
          ),
        ],
      );
    });
  }
}

/// The import steps (design `startImport`), shown as a full screen while a
/// file is encrypted and read. Step 0 is "saved and encrypted"; after it the
/// reading steps run inside one call, so they show together as in progress
/// rather than ticking off one by one.
class _ImportProgress {
  final NavigatorState _navigator;
  final Route<void> _route;
  final ValueNotifier<int> step;

  _ImportProgress._(this._navigator, this._route, this.step);

  static _ImportProgress show(BuildContext context, {required String title}) {
    final step = ValueNotifier<int>(0);
    final route = MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => _ImportStepsScreen(title: title, step: step),
    );
    final navigator = Navigator.of(context);
    navigator.push(route);
    return _ImportProgress._(navigator, route, step);
  }

  void close() {
    if (_route.isActive) _navigator.removeRoute(_route);
  }
}

class _ImportStepsScreen extends StatelessWidget {
  final String title;
  final ValueListenable<int> step;
  const _ImportStepsScreen({required this.title, required this.step});

  static const _steps = [
    ('Saved and encrypted on this phone', 'The original file stays here'),
    ('Reading the text on this phone', 'ML Kit text recognition'),
    (
      'Removing names, phone numbers and IDs',
      'Done on this phone before anything else',
    ),
    ('Turning text into results', 'You check the rows before they are saved'),
  ];

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    return Scaffold(
      backgroundColor: c.ground,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ScreenBar(title: title, subtitle: 'For your records', close: true),
            Expanded(
              child: ValueListenableBuilder<int>(
                valueListenable: step,
                builder: (context, n, _) => ListView(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                  children: [
                    for (var i = 0; i < _steps.length; i++)
                      _StepRow(
                        index: i,
                        title: _steps[i].$1,
                        subtitle: _steps[i].$2,
                        done: i < n,
                        // The steps after "saved" happen inside one read.
                        now: n == 0 ? i == 0 : i >= n,
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// `.step`: number circle, title, small line. Done = tick, now = spinner.
class _StepRow extends StatelessWidget {
  final int index;
  final String title;
  final String subtitle;
  final bool done;
  final bool now;
  const _StepRow({
    required this.index,
    required this.title,
    required this.subtitle,
    required this.done,
    required this.now,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    final circleBg = done ? c.okBg : Colors.transparent;
    final circleFg = done ? c.okFg : (now ? c.link : c.textMuted);
    final circleBorder = done ? c.okBg : (now ? c.focus : c.line);
    // Steps not reached yet use the muted text colour rather than an
    // opacity, so their text still meets AA contrast.
    final pending = !done && !now;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.lineSoft)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 26,
            height: 26,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: circleBg,
              border: Border.all(color: circleBorder),
            ),
            child: done
                ? Icon(Icons.check_rounded, size: 14, color: circleFg)
                : now
                ? SizedBox(
                    width: 12,
                    height: 12,
                    child: CircularProgressIndicator(
                      strokeWidth: 1.6,
                      color: circleFg,
                    ),
                  )
                : Text(
                    '${index + 1}',
                    style: TextStyle(fontSize: 12, color: circleFg),
                  ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: AppTypography.cardTitle.copyWith(
                    color: pending ? c.textMuted : c.text,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: AppTypography.cardSub.copyWith(color: c.textMuted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
