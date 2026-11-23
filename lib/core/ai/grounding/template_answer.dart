import 'package:intl/intl.dart';

import 'citation_swapper.dart';
import 'fact.dart';

/// Deterministic answer built only from facts. Shown when no writer is
/// available (consent off, not configured, offline) or a writer's reply
/// fails the number or citation check. Every number is copied from a fact.
class TemplateAnswer {
  TemplateAnswer._();

  static String build(List<Fact> facts) {
    final readings = facts.where((f) => f.computedLabel == null).toList();
    if (readings.isEmpty) {
      return "No matching results were found in this profile's reports.";
    }
    final byTest = <String, List<Fact>>{};
    for (final f in readings) {
      byTest.putIfAbsent(f.testName, () => []).add(f);
    }
    final lines = <String>[];
    byTest.forEach((test, list) {
      list.sort((a, b) => b.observedAt.compareTo(a.observedAt));
      final latest = list.first;
      final prefix = list.length > 1 ? 'Latest $test' : test;
      lines.add('$prefix: ${_reading(latest)} (${CitationSwapper.label(latest)}).');
      if (list.length > 1) {
        final earlier = list
            .skip(1)
            .take(4)
            .map((f) => '${_value(f)} on ${_date(f)}')
            .join(', ');
        lines.add('Earlier: $earlier.');
      }
    });
    return lines.join('\n');
  }

  static String _value(Fact f) =>
      f.unit == null || f.unit!.isEmpty ? f.valueText : '${f.valueText} ${f.unit}';

  static String _reading(Fact f) {
    final range = f.rangeText == null || f.rangeText!.isEmpty
        ? ''
        : ' (printed range ${f.rangeText})';
    return '${_value(f)}$range';
  }

  static String _date(Fact f) => DateFormat('d MMM yyyy').format(f.observedAt);
}
