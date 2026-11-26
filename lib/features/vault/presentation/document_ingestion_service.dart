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
import '../../../shared/widgets/sw_cards.dart';
import '../../extraction/presentation/record_widgets.dart';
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
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Import still running')));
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
      onProgress?.call('Saving…');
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
          onProgress?.call('Saving ${i + 1}/${images.length}…');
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
            onProgress?.call('Reading ${i + 1}…');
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
                  ? 'Saved · $totalExtracted results found'
                  : 'Saved · read it later',
            ),
          ),
        );
      }
      return totalExtracted;
    } catch (e) {
      progress?.close();
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Scan problem: $e')));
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
      onProgress?.call('Saving…');
      final repo = ref.read(documentVaultRepositoryProvider);
      final db = ref.read(databaseProvider);
      final dict = await ref.read(biomarkerDictionaryProvider.future);
      final extractor = LocalDocumentExtractor(dictionary: dict);

      int totalExtracted = 0;
      for (int i = 0; i < result.files.length; i++) {
        final f = result.files[i];
        if (f.path != null) {
          progress?.step.value = 0;
          onProgress?.call('Saving ${i + 1}/${result.files.length}…');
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
            onProgress?.call('Reading ${i + 1}…');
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
                  ? 'Saved · $totalExtracted results found'
                  : 'Saved · read it later',
            ),
          ),
        );
      }
      return totalExtracted;
    } catch (e) {
      progress?.close();
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Import problem: $e')));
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
      return SwSheet(
        title: 'Add a record',
        subtitle:
            'Encrypted on this phone the moment it arrives, then read on '
            'the phone.',
        children: [
          const AddingToRow(verb: 'Adding to', suffix: 'this phone'),
          const SizedBox(height: 16),
          SwCardGrid(
            columns: 3,
            gap: 12,
            children: [
              SwActionCard(
                key: const ValueKey('add-record-scan'),
                icon: Icons.photo_camera_outlined,
                label: 'Scan report',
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
              SwActionCard(
                key: const ValueKey('add-record-upload'),
                icon: Icons.upload_file_outlined,
                tone: IconChipTone.violet,
                label: 'Upload file',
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
              SwActionCard(
                key: const ValueKey('add-record-sample'),
                icon: Icons.description_outlined,
                tone: IconChipTone.green,
                label: 'Samples',
                onTap: () async {
                  Navigator.pop(ctx);
                  await ref.read(documentListProvider.notifier).seedDemoData();
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Samples added')),
                    );
                    if (onDone != null) onDone();
                  }
                },
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              SwStatusChip(
                'AES-256 VAULT · OCR ON THIS PHONE',
                icon: Icons.lock_outline,
              ),
              SwStatusChip(
                'Samples are fictional',
                icon: Icons.science_outlined,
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
    // Root navigator, so the steps screen covers the shell's floating nav.
    final navigator = Navigator.of(context, rootNavigator: true);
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
    ('Saved on phone', Icons.lock_outline),
    ('Reading text', Icons.document_scanner_outlined),
    ('Names removed on phone', Icons.visibility_off_outlined),
    ('Finding results', Icons.science_outlined),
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
            const ScreenBar(title: 'Reading the report', close: true),
            Expanded(
              child: ValueListenableBuilder<int>(
                valueListenable: step,
                builder: (context, n, _) => ListView(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                  children: [
                    SubviewHeader(eyebrow: title, title: 'Reading…'),
                    const SizedBox(height: 14),
                    SwCard(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 2,
                      ),
                      child: Column(
                        children: [
                          for (var i = 0; i < _steps.length; i++)
                            _StepRow(
                              index: i + 1,
                              title: _steps[i].$1,
                              done: i < n,
                              // The steps after "saved" happen inside one read.
                              now: n == 0 ? i == 0 : i >= n,
                            ),
                        ],
                      ),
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

/// One step: a 28px marker (tick when done, numbered ring while running,
/// plain number while waiting), then the short title.
class _StepRow extends StatelessWidget {
  final int index;
  final String title;
  final bool done;
  final bool now;
  const _StepRow({
    required this.index,
    required this.title,
    required this.done,
    required this.now,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    // Steps not reached yet use the muted text colour rather than an
    // opacity, so their text still meets AA contrast.
    final pending = !done && !now;
    final Widget marker = done
        ? Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: c.iconChipBg,
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.check_rounded, size: 18, color: c.iconChipFg),
          )
        : Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: now ? c.primary : c.line,
                width: now ? 2 : 1,
              ),
            ),
            child: Text(
              '$index',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: now ? c.primary : c.textMuted,
              ),
            ),
          );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Row(
        children: [
          marker,
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              title,
              style: AppTypography.cardTitle.copyWith(
                fontSize: 14,
                color: pending ? c.textMuted : c.text,
              ),
            ),
          ),
          if (now)
            SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2, color: c.link),
            ),
        ],
      ),
    );
  }
}
