import 'fact.dart';

/// Every number in a writer's reply must appear in the facts it was given
/// (privacy/safety invariant 6). Fact ids like [f2] are not numbers.
class NumberCheck {
  NumberCheck._();

  static final RegExp _citation = RegExp(r'\[\s*f\d+(?:\s*[,;]\s*f\d+)*\s*\]');
  static final RegExp _digitComma = RegExp(r'(?<=\d),(?=\d)');
  static final RegExp _number = RegExp(r'(?<![A-Za-z0-9.])\d+(?:\.\d+)?');

  /// A list marker ("1. ", "2) ") at the start of a line, or a streamed
  /// sentence that is only the marker ("1."). One or two digits, then `.`
  /// or `)`, then whitespace or the end: "5.4 mg/dL" is not a marker.
  static final RegExp _listMarker = RegExp(
    r'^[ \t]*\d{1,2}[.)](?=\s|$)',
    multiLine: true,
  );

  /// Numbers in [text] as normalised strings ("110.0" -> "110").
  static Set<String> numbersIn(String text) {
    final cleaned = text.replaceAll(_citation, ' ').replaceAll(_digitComma, '');
    return _number
        .allMatches(cleaned)
        .map((m) => _normalise(m.group(0)!))
        .toSet();
  }

  /// Numbers that do not appear in any fact line. Empty means the reply
  /// passes.
  static Set<String> unknownNumbers(
    String reply,
    List<Fact> facts, {
    DateTime? now,
  }) {
    final allowed = <String>{};
    for (final f in facts) {
      allowed.addAll(numbersIn(f.promptLine(now: now)));
    }
    // List numbering is not a claim about the records (D-041).
    return numbersIn(reply.replaceAll(_listMarker, ' ')).difference(allowed);
  }

  static bool passes(String reply, List<Fact> facts, {DateTime? now}) =>
      unknownNumbers(reply, facts, now: now).isEmpty;

  static String _normalise(String n) {
    final d = double.tryParse(n);
    if (d == null) return n;
    if (d == d.roundToDouble()) return d.toInt().toString();
    return d.toString();
  }
}
