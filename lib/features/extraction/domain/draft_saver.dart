import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';
import '../../../core/database/models/document_entry.dart';
import '../../../core/database/models/observation_entry.dart';
import '../../../core/normalizer/biomarker_dictionary.dart';
import '../../../core/security/pii_scrubber.dart';
import 'draft_result.dart';

/// Saves reviewed draft rows as observations of one document. Abnormal
/// flags are computed here in Dart from the printed range.
class DraftSaver {
  final AppDatabase db;
  final BiomarkerDictionary dictionary;
  final Uuid _uuid;

  DraftSaver({required this.db, required this.dictionary, Uuid? uuid})
    : _uuid = uuid ?? const Uuid();

  /// Returns the number of rows saved. Incomplete rows are skipped.
  int save({
    required int profileId,
    required String docId,
    required List<DraftResult> drafts,
    required int observedAt,
    String? ocrText,
  }) {
    final doc = db.getDocumentById(docId, profileId: profileId);
    if (doc == null) throw ArgumentError('Document not in this profile');

    final rows = <ObservationEntry>[];
    for (final d in drafts.where((d) => d.isComplete)) {
      final (low, high) = d.refBounds;
      final value = d.valueNumeric;
      rows.add(ObservationEntry(
        id: _uuid.v4(),
        docId: docId,
        canonicalCode: codeFor(dictionary, d.testName),
        rawTestName: d.testName.trim(),
        valueNumeric: value,
        valueText: d.valueText.trim(),
        unit: d.unit.trim().isEmpty ? null : d.unit.trim(),
        refRangeLow: low,
        refRangeHigh: high,
        refRangeRaw: d.refText.trim().isEmpty ? null : d.refText.trim(),
        abnormalFlag: flagFor(value, low, high),
        observedAt: observedAt,
        pageNum: 1,
        bboxJson: '[0.0, 0.0, 1.0, 1.0]',
        confidence: 1.0,
        // The user reviewed (or typed) every row before saving.
        isUserVerified: true,
      ));
    }
    // One transaction: a failure part-way leaves nothing saved, so a retry
    // cannot insert the rows twice.
    db.transaction(() {
      db.insertObservations(rows, profileId: profileId);
      if (ocrText != null && ocrText.trim().isNotEmpty) {
        db.insertOcrFts(
          docId: docId,
          pageNum: 1,
          rawText: PiiScrubber.scrubRawText(ocrText),
          profileId: profileId,
        );
      }
      db.updateDocument(
        doc.copyWith(
          reportDate: observedAt,
          processingStatus: ProcessingStatus.verified,
        ),
        profileId: profileId,
      );
    });
    return rows.length;
  }

  static AbnormalFlag flagFor(double? value, double? low, double? high) {
    if (value == null || (low == null && high == null)) {
      return AbnormalFlag.unknown;
    }
    if (high != null && value > high) return AbnormalFlag.high;
    if (low != null && value < low) return AbnormalFlag.low;
    return AbnormalFlag.normal;
  }

  /// The code a reviewed row is saved under: the dictionary's, else one
  /// made from the printed name.
  static String codeFor(BiomarkerDictionary dictionary, String testName) =>
      dictionary.matchCanonicalCode(testName) ?? _fallbackCode(testName);

  static String _fallbackCode(String name) => name
      .trim()
      .toUpperCase()
      .replaceAll(RegExp(r'[^A-Z0-9]+'), '_')
      .replaceAll(RegExp(r'^_|_$'), '');
}
