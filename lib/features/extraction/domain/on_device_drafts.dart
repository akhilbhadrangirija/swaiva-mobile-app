import '../../../core/ai/local_document_extractor.dart';
import '../../../core/database/models/observation_entry.dart';
import 'draft_result.dart';

/// Turns rows read by the on-device extractor into draft rows for the review
/// screen (issue 001, D-042). Nothing here touches the network or the
/// database.
///
/// A draft shows only what is printed on the report: the extractor fills in
/// the dictionary's range and unit when it cannot read them, which is fine
/// for its own flow but would put words in the report's mouth here.
class OnDeviceDrafts {
  OnDeviceDrafts._();

  /// Draft rows from extractor [observations], checked against [ocrText].
  /// One row per test (first wins); rows whose value is not printed are
  /// dropped; range text is the printed range only; a unit is kept only
  /// when it is printed, as written or in a spelling that [standardizeUnit]
  /// maps to it (`uIU/ml` → `μIU/mL`).
  static List<DraftResult> fromObservations(
    Iterable<ObservationEntry> observations, {
    required String ocrText,
    String Function(String raw)? standardizeUnit,
  }) {
    final seen = <String>{};
    final out = <DraftResult>[];
    final compactText = _compact(ocrText);
    final printedUnits = standardizeUnit == null
        ? const <String>{}
        : {
            for (final token in ocrText.split(RegExp(r'\s+')))
              if (token.isNotEmpty)
                standardizeUnit(token.replaceAll(RegExp(r'[,;:()\[\]]'), '')),
          };
    bool printed(String unit) =>
        compactText.contains(_compact(unit)) || printedUnits.contains(unit);
    for (final o in observations) {
      if (!seen.add(o.canonicalCode)) continue;
      final value = o.valueText.trim();
      if (!DraftResult.isPrintedIn(value, ocrText)) continue;
      final unit = (o.unit ?? '').trim();
      out.add(
        DraftResult(
          testName: o.rawTestName.trim(),
          valueText: value,
          unit: unit.isNotEmpty && printed(unit) ? unit : '',
          refText: (o.refRangeRaw ?? '').trim(),
          source: DraftSource.onDevice,
        ),
      );
    }
    return out;
  }

  /// Draft rows read from plain OCR [ocrText] line by line (used when the
  /// layout pass found none, or no layout is available).
  static List<DraftResult> fromText(
    String ocrText,
    LocalDocumentExtractor extractor,
  ) {
    if (ocrText.trim().isEmpty) return const [];
    final summary = extractor.extractFromText(docId: 'draft', rawText: ocrText);
    return fromObservations(
      summary.observations,
      ocrText: ocrText,
      standardizeUnit: extractor.dictionary.standardizeUnit,
    );
  }

  static String _compact(String s) =>
      s.toLowerCase().replaceAll(RegExp(r'\s+'), '');
}
