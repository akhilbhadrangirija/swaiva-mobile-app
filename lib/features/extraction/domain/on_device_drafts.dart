import '../../../core/ai/local_document_extractor.dart';
import '../../../core/database/models/observation_entry.dart';
import '../../../core/normalizer/biomarker_dictionary.dart';
import '../../../core/normalizer/printed_number.dart';
import 'draft_result.dart';
import 'draft_saver.dart';

/// Turns rows read by the on-device extractor into draft rows for the review
/// screen (issue 001, D-042). Nothing here touches the network or the
/// database.
///
/// A draft shows only what is printed on the report: the extractor fills in
/// the dictionary's range and unit when it cannot read them, which is fine
/// for its own flow but would put words in the report's mouth here.
class OnDeviceDrafts {
  OnDeviceDrafts._();

  /// How far outside a closed printed range a value must be to look
  /// misread: over this many times the top, or under the bottom divided by
  /// it. A lost decimal point is ten times off (creatinine 8.1 read as 84);
  /// real results this far out are rare. Tuned on the draft benchmark
  /// (D-047).
  static const checkFactor = 5.0;

  /// Below this extractor confidence the value was read among other
  /// numbers (`LocalDocumentExtractor.ambiguousValueConfidence`).
  static const _ambiguousBelow = 0.6;

  /// Why a pre-filled value should be checked against the report, or null
  /// (issue 007, D-047):
  /// - negative where the printed range starts at 0 or more, or is an
  ///   upper limit ("< 5");
  /// - over [checkFactor] times the top, or under the bottom divided by
  ///   it, of a closed printed range whose bottom is above 0 (a range from
  ///   0 is a cut-off: many times it is a real result, as for CRP or ALT);
  /// - read among other numbers ([confidence] under 0.6).
  static String? checkFor({
    required String valueText,
    required String refText,
    required double confidence,
  }) {
    final v = PrintedNumber.parse(valueText);
    if (v != null && refText.trim().isNotEmpty) {
      final (low, high) = DraftResult.parseRange(refText);
      if (v < 0 &&
          ((low != null && low >= 0) || (low == null && high != null))) {
        return 'negative';
      }
      if (low != null &&
          low > 0 &&
          high != null &&
          (v > high * checkFactor || v < low / checkFactor)) {
        return 'far outside the printed range';
      }
    }
    if (confidence < _ambiguousBelow) return 'read among other numbers';
    return null;
  }

  /// Draft rows from extractor [observations], checked against [ocrText].
  /// One row per test (first wins); rows whose value is not printed are
  /// dropped; range text is the printed range only; a unit is kept only
  /// when it is printed, as written or in a spelling the [dictionary]'s
  /// `standardizeUnit` maps to it (`uIU/ml` → `μIU/mL`).
  ///
  /// With a [dictionary], a row's name always leads back to the extractor's
  /// test when it is saved (`DraftSaver.codeFor`). The extractor's cleaned
  /// name can point elsewhere ("Non-HDL Cholesterol" becomes "NonHDL
  /// Cholesterol", which matches total cholesterol); then the dictionary's
  /// name for the test is shown instead (D-044).
  static List<DraftResult> fromObservations(
    Iterable<ObservationEntry> observations, {
    required String ocrText,
    BiomarkerDictionary? dictionary,
  }) {
    final seen = <String>{};
    final out = <DraftResult>[];
    final compactText = _compact(ocrText);
    final printedUnits = dictionary == null
        ? const <String>{}
        : {
            for (final token in ocrText.split(RegExp(r'\s+')))
              if (token.isNotEmpty)
                dictionary.standardizeUnit(
                  token.replaceAll(RegExp(r'[,;:()\[\]]'), ''),
                ),
            // Units with spaces inside ("10^6 /µL", "mill/cu mm").
            for (final unit in LocalDocumentExtractor.printedUnits(ocrText))
              dictionary.standardizeUnit(unit),
          };
    // Whole tokens only: "g/dL" is not printed just because "µg/dL" is
    // (issue 006). Spaces around '/' are ignored ("mg / dl" = "mg/dl").
    bool printed(String unit) =>
        RegExp('(?<![a-zµμ])${RegExp.escape(_compact(unit))}(?![a-z])')
            .hasMatch(compactText) ||
        printedUnits.contains(unit);
    for (final o in observations) {
      if (!seen.add(o.canonicalCode)) continue;
      final value = o.valueText.trim();
      if (!DraftResult.isPrintedIn(value, ocrText)) continue;
      final unit = (o.unit ?? '').trim();
      final refText = (o.refRangeRaw ?? '').trim();
      out.add(
        DraftResult(
          testName: _nameFor(o, dictionary),
          valueText: value,
          unit: unit.isNotEmpty && printed(unit) ? unit : '',
          refText: refText,
          source: DraftSource.onDevice,
          check: checkFor(
            valueText: value,
            refText: refText,
            confidence: o.confidence,
          ),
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
    final summary = extractor.extractFromText(
      docId: 'draft',
      rawText: ocrText,
      printedOnly: true,
    );
    return fromObservations(
      summary.observations,
      ocrText: ocrText,
      dictionary: extractor.dictionary,
    );
  }

  static String _nameFor(ObservationEntry o, BiomarkerDictionary? dict) {
    final printed = o.rawTestName.trim();
    if (dict == null) return printed;
    if (DraftSaver.codeFor(dict, printed) == o.canonicalCode) return printed;
    final name = dict.getDefinition(o.canonicalCode)?.name;
    if (name != null && DraftSaver.codeFor(dict, name) == o.canonicalCode) {
      return name;
    }
    return printed;
  }

  /// Lower case, with spaces around '/' removed ("mg / dl" → "mg/dl").
  /// Other whitespace stays, so a unit never runs into the next word.
  static String _compact(String s) =>
      s.toLowerCase().replaceAll(RegExp(r'\s*/\s*'), '/').trim();
}
