import '../../../core/normalizer/printed_number.dart';

/// A result row the user reviews before it is saved (cloud extraction or
/// manual entry). Nothing is written to the database until "Save".
class DraftResult {
  String testName;
  String valueText;
  String unit;
  String refText;

  /// Where the row came from, for the review screen.
  final DraftSource source;

  /// Why the pre-filled value should be checked against the report (it
  /// looks misread), or null. Cleared when the person edits the value.
  String? check;

  DraftResult({
    this.testName = '',
    this.valueText = '',
    this.unit = '',
    this.refText = '',
    this.source = DraftSource.manual,
    this.check,
  });

  /// The value as a number: grouping (`1,20,000`) and a decimal comma
  /// (`0,17`) read as printed ([PrintedNumber], issue 008).
  double? get valueNumeric => PrintedNumber.parse(valueText);

  /// Parses printed ranges like "70-100", "70 – 100", "< 200", "> 40".
  (double?, double?) get refBounds => parseRange(refText);

  bool get isComplete =>
      testName.trim().isNotEmpty && valueText.trim().isNotEmpty;

  /// True when [value] is printed in [source] as a whole number token (not
  /// part of a longer number). Rows whose value fails this are never shown.
  /// A value shown with a decimal point counts when the report has it with
  /// a decimal comma that reads as the same number (`0.17` for `0,17`, not
  /// `7.800` for the grouped `7,800`; issue 008).
  static bool isPrintedIn(String value, String source) {
    final t = value.trim();
    if (t.isEmpty) return false;
    if (_printedAsIs(t, source)) return true;
    if (!t.contains('.')) return false;
    final comma = t.replaceFirst('.', ',');
    final n = PrintedNumber.parse(t);
    return n != null &&
        PrintedNumber.parse(comma) == n &&
        _printedAsIs(comma, source);
  }

  static bool _printedAsIs(String value, String source) => RegExp(
    '(?<![\\d.,])${RegExp.escape(value)}(?![\\d]|,\\d)',
    caseSensitive: false,
  ).hasMatch(source);

  static const _n = '(${PrintedNumber.pattern})';
  static final _between = RegExp('^$_n\\s*[-–—to]+\\s*$_n');
  static final _upToRange = RegExp(
    '^(?:<=|<|≤)\\s*$_n\\s*(?:[-–—]+|to)\\s*$_n',
  );
  static final _below = RegExp(
    '^(?:<|<=|≤|up to|upto|less than)\\s*$_n',
    caseSensitive: false,
  );
  static final _above = RegExp(
    '^(?:>|>=|≥|more than|greater than)\\s*$_n',
    caseSensitive: false,
  );

  /// Bounds of a printed range: "70-100", "70 – 100", "< 200", "> 40", and
  /// "<1-2", an upper limit of 2 as some labs print it (issue 008). Numbers
  /// read as printed ([PrintedNumber]): `13.0 - 17,0` is 13–17,
  /// `1,50,000 - 4,10,000` is 150000–410000.
  static (double?, double?) parseRange(String text) {
    final t = text.trim();
    final upTo = _upToRange.firstMatch(t);
    if (upTo != null) return (null, PrintedNumber.parse(upTo.group(2)!));
    final between = _between.firstMatch(t);
    if (between != null) {
      return (
        PrintedNumber.parse(between.group(1)!),
        PrintedNumber.parse(between.group(2)!),
      );
    }
    final below = _below.firstMatch(t);
    if (below != null) return (null, PrintedNumber.parse(below.group(1)!));
    final above = _above.firstMatch(t);
    if (above != null) return (PrintedNumber.parse(above.group(1)!), null);
    return (null, null);
  }
}

/// Where a draft row came from: Gemini (`read_report` on), read on this phone
/// by the on-device extractor (nothing sent), or typed by the user.
enum DraftSource { cloud, onDevice, manual }
