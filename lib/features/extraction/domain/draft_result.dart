/// A result row the user reviews before it is saved (cloud extraction or
/// manual entry). Nothing is written to the database until "Save".
class DraftResult {
  String testName;
  String valueText;
  String unit;
  String refText;

  /// Where the row came from, for the review screen.
  final DraftSource source;

  DraftResult({
    this.testName = '',
    this.valueText = '',
    this.unit = '',
    this.refText = '',
    this.source = DraftSource.manual,
  });

  double? get valueNumeric => double.tryParse(valueText.trim().replaceAll(',', ''));

  /// Parses printed ranges like "70-100", "70 – 100", "< 200", "> 40".
  (double?, double?) get refBounds => parseRange(refText);

  bool get isComplete =>
      testName.trim().isNotEmpty && valueText.trim().isNotEmpty;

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

enum DraftSource { cloud, manual }
