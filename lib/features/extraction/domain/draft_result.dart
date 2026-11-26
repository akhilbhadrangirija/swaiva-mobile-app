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

  double? get valueNumeric => double.tryParse(valueText.trim().replaceAll(',', ''));

  /// Parses printed ranges like "70-100", "70 – 100", "< 200", "> 40".
  (double?, double?) get refBounds => parseRange(refText);

  bool get isComplete =>
      testName.trim().isNotEmpty && valueText.trim().isNotEmpty;

  /// True when [value] is printed in [source] as a whole number token (not
  /// part of a longer number). Rows whose value fails this are never shown.
  static bool isPrintedIn(String value, String source) {
    final v = RegExp.escape(value.trim());
    if (v.isEmpty) return false;
    return RegExp('(?<![\\d.])$v(?![\\d])', caseSensitive: false)
        .hasMatch(source);
  }

  static (double?, double?) parseRange(String text) {
    final t = text.trim().replaceAll(',', '');
    final between = RegExp(r'^(\d+(?:\.\d+)?)\s*[-–—to]+\s*(\d+(?:\.\d+)?)')
        .firstMatch(t);
    if (between != null) {
      return (double.parse(between.group(1)!), double.parse(between.group(2)!));
    }
    final below = RegExp(r'^(?:<|<=|≤|up to|upto|less than)\s*(\d+(?:\.\d+)?)',
            caseSensitive: false)
        .firstMatch(t);
    if (below != null) return (null, double.parse(below.group(1)!));
    final above = RegExp(r'^(?:>|>=|≥|more than|greater than)\s*(\d+(?:\.\d+)?)',
            caseSensitive: false)
        .firstMatch(t);
    if (above != null) return (double.parse(above.group(1)!), null);
    return (null, null);
  }
}

/// Where a draft row came from: Gemini (`read_report` on), read on this phone
/// by the on-device extractor (nothing sent), or typed by the user.
enum DraftSource { cloud, onDevice, manual }
