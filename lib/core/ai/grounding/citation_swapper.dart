import 'package:intl/intl.dart';

import 'fact.dart';

class CitationError implements Exception {
  final String reason;
  CitationError(this.reason);
  @override
  String toString() => 'CitationError($reason)';
}

class SwappedAnswer {
  final String text;
  final List<Fact> cited;
  const SwappedAnswer(this.text, this.cited);
}

/// Replaces fact ids ([f1], [f1, f2], [f1][f2]) with the report name and
/// date. This happens on the phone; the writer never saw names or dates.
class CitationSwapper {
  CitationSwapper._();

  static final RegExp _group = RegExp(r'(?:\[\s*f\d+(?:\s*[,;]\s*f\d+)*\s*\]\s*)+');
  static final RegExp _id = RegExp(r'f\d+');

  static String label(Fact f) {
    if (f.computedLabel != null) return f.computedLabel!;
    final date = DateFormat('d MMM yyyy').format(f.observedAt);
    return '${f.reportTitle}, $date';
  }

  /// Throws [CitationError] if the reply cites an id that was not given.
  ///
  /// [shownLabels] makes the text read like conversation: a report already
  /// named (in this call or an earlier sentence of the same answer) is not
  /// named again. Labels shown here are added to it. Every cited fact is
  /// still returned in [SwappedAnswer.cited] for the sources list.
  static SwappedAnswer swap(
    String reply,
    List<Fact> facts, {
    Set<String>? shownLabels,
  }) {
    final byId = {for (final f in facts) f.id: f};
    final cited = <Fact>[];
    final text = reply.replaceAllMapped(_group, (m) {
      final ids = _id.allMatches(m.group(0)!).map((x) => x.group(0)!).toList();
      final labels = <String>[];
      for (final id in ids) {
        final f = byId[id];
        if (f == null) throw CitationError('unknown fact id');
        if (!cited.contains(f)) cited.add(f);
        final l = label(f);
        if (labels.contains(l)) continue;
        if (shownLabels != null && !shownLabels.add(l)) continue;
        labels.add(l);
      }
      final trailing = m.group(0)!.endsWith(' ') ? ' ' : '';
      if (labels.isEmpty) return trailing;
      return '(${labels.join('; ')})$trailing';
    });
    return SwappedAnswer(
      text
          .replaceAll(RegExp(r' {2,}'), ' ')
          .replaceAllMapped(RegExp(r' +([.,;:!?])'), (m) => m.group(1)!)
          .trim(),
      cited,
    );
  }

  static bool hasCitation(String reply) => _group.hasMatch(reply);
}
