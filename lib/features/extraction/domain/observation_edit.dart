import '../../../core/database/models/observation_entry.dart';
import '../../../core/normalizer/printed_number.dart';
import 'draft_result.dart';
import 'draft_saver.dart';

/// Applies a user's edits on the review screen to an observation. The
/// number, the range bounds and the high/low flag are all recomputed from
/// the edited text, the same way [DraftSaver] does for new rows.
class ObservationEdit {
  ObservationEdit._();

  static final _number = RegExp('-?(?:${PrintedNumber.pattern})');

  /// The single number in [text] ("8.4", "-2.5", "1,20,000", "0,17",
  /// "< 0.5"), or null when there is none or more than one ("1 2",
  /// "Negative"). Read as printed ([PrintedNumber], issue 008).
  static double? parseValue(String text) {
    final matches = _number.allMatches(text.trim()).toList();
    if (matches.length != 1) return null;
    return PrintedNumber.parse(matches.single.group(0)!);
  }

  static ObservationEntry apply(
    ObservationEntry obs, {
    required String valueText,
    required String unit,
    required String testName,
    required String refRange,
  }) {
    final value = valueText.trim();
    final ref = refRange.trim().isNotEmpty ? refRange.trim() : obs.refRangeRaw;
    final unchanged = value == obs.valueText.trim() && ref == obs.refRangeRaw;
    final valueNumeric = unchanged ? obs.valueNumeric : parseValue(value);
    // Keep the stored bounds while the range text is unchanged; re-parse
    // it once the user edits it.
    final (low, high) = ref == null || ref == obs.refRangeRaw
        ? (obs.refRangeLow, obs.refRangeHigh)
        : DraftResult.parseRange(ref);
    return ObservationEntry(
      id: obs.id,
      docId: obs.docId,
      canonicalCode: obs.canonicalCode,
      rawTestName: testName.trim().isNotEmpty
          ? testName.trim()
          : obs.rawTestName,
      valueNumeric: valueNumeric,
      valueText: value,
      unit: unit.trim().isNotEmpty ? unit.trim() : obs.unit,
      refRangeLow: low,
      refRangeHigh: high,
      refRangeRaw: ref,
      // Nothing the flag depends on changed: keep the report's own flag.
      abnormalFlag: unchanged
          ? obs.abnormalFlag
          : DraftSaver.flagFor(valueNumeric, low, high),
      observedAt: obs.observedAt,
      pageNum: obs.pageNum,
      bboxJson: obs.bboxJson,
      confidence: 1.0,
      isUserVerified: true,
    );
  }
}
