/// A number as a lab report prints it and OCR reads it: one reader for the
/// extractor, draft rows, the check hint and edits, so they agree (issue
/// 008, D-048).
///
/// - Thousands grouping, Western or Indian: `7,800`, `1,234,567`,
///   `1,50,000`. The last group is always three digits and the first is
///   never a lone `0`.
/// - A decimal comma (a decimal point OCR read as a comma): a comma
///   followed by one or two digits and no more (`4,78`, `17,0`), or after a
///   lone `0` (`0,17`, `0,170`).
/// - A plain number: `120`, `8.4`.
///
/// Known trade-off: a grouped number that lost a digit (`7,80` for `7,800`)
/// reads as a decimal (7.80). Both readings are wrong; against a closed
/// range the draft's check hint catches either.
class PrintedNumber {
  PrintedNumber._();

  static const _grouped = r'(?!0,)\d{1,3}(?:,\d{2,3})*,\d{3}(?!\d)(?:\.\d+)?';
  static const _decimalComma = r'0,\d+|\d+,\d{1,2}(?!\d)';

  /// The pattern for one printed number, without a sign and without
  /// capturing groups, so it can sit inside other patterns. Comma forms
  /// start at the first digit of a run (never inside `12345,6`).
  static const pattern =
      '(?<!\\d)(?:$_grouped)|(?<!\\d)(?:$_decimalComma)|\\d+(?:\\.\\d+)?';

  static final _whole = RegExp('^-?(?:$pattern)\$');
  static final _groupedWhole = RegExp('^(?:$_grouped)\$');
  static final _any = RegExp(pattern);

  /// The value of [text] when it is one printed number (an optional minus
  /// sign, then the number; surrounding spaces ignored), else null.
  static double? parse(String text) {
    final t = text.trim();
    if (!_whole.hasMatch(t)) return null;
    final negative = t.startsWith('-');
    final digits = _withPoint(negative ? t.substring(1) : t);
    final v = double.tryParse(digits.replaceAll(',', ''));
    return v == null ? null : (negative ? -v : v);
  }

  /// [text] with every decimal comma written as a point (`0,17` → `0.17`,
  /// `13.0 - 17,0` → `13.0 - 17.0`); grouping commas stay (`1,50,000`).
  /// The report prints a point and OCR misread it; a saved `0,17` would
  /// read as 17 elsewhere (the grounded-answer number check drops a comma
  /// between digits).
  static String withDecimalPoints(String text) =>
      text.replaceAllMapped(_any, (m) => _withPoint(m[0]!));

  /// [number] (one match of [pattern]) with its decimal comma as a point.
  static String _withPoint(String number) =>
      _groupedWhole.hasMatch(number) ? number : number.replaceFirst(',', '.');
}
