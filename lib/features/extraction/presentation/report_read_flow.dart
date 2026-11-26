import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ai/local_document_extractor.dart';
import '../../../core/ai/writer/writer_providers.dart';
import '../../../core/database/models/consent_record.dart';
import '../../../core/database/models/document_entry.dart';
import '../../../core/firebase/firebase_providers.dart';
import '../../../core/normalizer/biomarker_dictionary.dart';
import '../../../core/security/pii_scrubber.dart';
import '../../consent/presentation/consent_notice_sheet.dart';
import '../../family/presentation/family_providers.dart';
import '../../vault/presentation/vault_providers.dart';
import '../data/ocr_reader.dart';
import '../domain/cloud_extractor.dart';
import '../domain/draft_result.dart';
import '../domain/draft_saver.dart';
import '../domain/extraction_router.dart';
import '../domain/on_device_drafts.dart';
import '../../../shared/widgets/sw_components.dart';
import 'draft_review_screen.dart';

/// Builds the OCR reader (overridden in tests; ML Kit is native).
final ocrReaderFactoryProvider =
    Provider<OcrReader Function(BiomarkerDictionary)>(
      (ref) =>
          (dict) => MlKitOcrReader(LocalDocumentExtractor(dictionary: dict)),
    );

/// Turns a just-imported report into result rows on everyday phones:
/// Gemini (read_report on), else rows read on this phone, else manual entry;
/// always reviewed before saving.
class ReportReadFlow {
  ReportReadFlow._();

  /// Returns the number of results saved, or `null` on a flagship, where
  /// the caller keeps the prototype's on-device extraction.
  static Future<int?> runIfNotFlagship(
    BuildContext context,
    WidgetRef ref, {
    required DocumentEntry doc,
    required List<int> bytes,
    required int profileId,
  }) async {
    final isFlagship = await ref.read(isFlagshipProvider.future);
    if (isFlagship) return null;

    final cloudReady =
        ref.read(cloudAvailabilityProvider).isReady &&
        ref.read(cloudConfigSourceProvider).current.cloudEnabled;
    var granted = false;
    if (cloudReady && context.mounted) {
      granted = await ensureCloudConsent(
        context,
        ref,
        profileId: profileId,
        purpose: ConsentPurpose.readReport,
      );
    }
    final path = ExtractionRouter.choose(
      isFlagship: false,
      readReportGranted: granted,
      cloudReady: cloudReady,
    );

    final dict = await ref.read(biomarkerDictionaryProvider.future);
    final ocr = await ref
        .read(ocrReaderFactoryProvider)(dict)
        .read(bytes: bytes, mimeType: doc.mimeType);
    final scrubbed = PiiScrubber.scrubRawText(ocr.text);

    // Rows read on this phone (nothing sent): the layout pass first, else
    // the OCR text line by line. Used whenever the screen would otherwise
    // open empty (issue 001, D-042).
    List<DraftResult> readOnPhone() => ocr.localRows.isNotEmpty
        ? ocr.localRows
        : OnDeviceDrafts.fromText(
            ocr.text,
            LocalDocumentExtractor(dictionary: dict),
          );
    const checkOnPhoneRows =
        'These rows were read on this phone. Check each '
        'one against the report and add any that are missing.';

    var drafts = <DraftResult>[];
    DraftBanner banner;
    if (path == ExtractionPath.cloud) {
      try {
        drafts = await CloudExtractor(ref.read(cloudGatewayProvider))
            .extract(profileId: profileId, scrubbedText: scrubbed);
        if (drafts.isNotEmpty) {
          banner = const DraftBanner(
            label: 'Google AI · names removed',
            tone: PathTone.cloud,
            detail:
                'Suggested by Google AI from the report text, after '
                'names, ID numbers and dates were removed on this phone. '
                'Check every row before saving.',
          );
        } else {
          drafts = readOnPhone();
          banner = DraftBanner(
            label: 'Google AI · none found',
            tone: PathTone.cloud,
            detail: drafts.isEmpty
                ? 'Google AI found no results in this report. Enter them '
                      'below.'
                : 'Google AI found no results in this report. '
                      '$checkOnPhoneRows',
          );
        }
      } catch (_) {
        drafts = readOnPhone();
        banner = DraftBanner(
          label: 'AI unavailable',
          detail: drafts.isEmpty
              ? 'This report could not be read with AI. Enter the results '
                    'from the report.'
              : 'This report could not be read with AI. $checkOnPhoneRows',
        );
      }
    } else {
      drafts = readOnPhone();
      if (drafts.isEmpty) {
        banner = DraftBanner(
          label: 'Nothing sent',
          tone: PathTone.local,
          detail: cloudReady
              ? 'Reading reports with AI is off for this profile, so nothing '
                    'was sent. Enter the results from the report.'
              : 'Enter the results from the report. Nothing leaves this '
                    'phone.',
        );
      } else {
        banner = DraftBanner(
          label: 'Read on this phone',
          tone: PathTone.local,
          detail: cloudReady
              ? 'Reading reports with AI is off for this profile, so nothing '
                    'was sent. $checkOnPhoneRows'
              : 'Nothing leaves this phone. $checkOnPhoneRows',
        );
      }
    }

    if (!context.mounted) return 0;
    // Root navigator: the shell's floating nav and add button are drawn over
    // the tab navigators, so a route pushed there hides the Save dock.
    final result = await Navigator.of(
      context,
      rootNavigator: true,
    ).push<DraftReviewResult>(
      MaterialPageRoute(
        builder: (_) => DraftReviewScreen(
          initialRows: drafts,
          initialReportDate: DateTime.fromMillisecondsSinceEpoch(
            ocr.detectedReportDate ?? doc.reportDate ?? doc.importedAt,
          ),
          reportTitle: doc.title,
          banner: banner,
        ),
      ),
    );
    if (result == null) return 0; // cancelled: the report is kept, no rows

    final saved = DraftSaver(db: ref.read(databaseProvider), dictionary: dict)
        .save(
          profileId: profileId,
          docId: doc.id,
          drafts: result.rows,
          observedAt: result.reportDate.millisecondsSinceEpoch,
          ocrText: ocr.text,
        );
    // Pairing demo: a reviewed report may send a family alert.
    unawaited(notifyFamilyOfSavedReport(ref, doc.id));
    return saved;
  }
}
