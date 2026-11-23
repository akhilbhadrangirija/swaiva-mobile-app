import 'package:flutter/foundation.dart';

import 'relative_date.dart';

/// One fact produced by code (SQL or FTS), never by a model.
///
/// The writer sees only [promptLine]: test, value, unit, printed range and a
/// relative date. Report name, lab, absolute date and ids stay on the phone
/// and are used for the citation swap.
@immutable
class Fact {
  /// Prompt id: f1, f2, ...
  final String id;
  final String testName;

  /// Value as printed (e.g. "110", "6.8", "Negative").
  final String valueText;
  final String? unit;

  /// Printed reference range, e.g. "70-100". Null if none was printed.
  final String? rangeText;
  final DateTime observedAt;

  // Local-only provenance (never sent).
  final String reportId;
  final String reportTitle;
  final String? labName;
  final String? observationId;

  /// Set for facts computed in Dart (e.g. a change between two reports);
  /// shown instead of a single report in the citation.
  final String? computedLabel;

  const Fact({
    required this.id,
    required this.testName,
    required this.valueText,
    this.unit,
    this.rangeText,
    required this.observedAt,
    required this.reportId,
    required this.reportTitle,
    this.labName,
    this.observationId,
    this.computedLabel,
  });

  /// The only representation of a fact that a writer (or the cloud) sees.
  String promptLine({DateTime? now}) {
    final b = StringBuffer('[$id] $testName: $valueText');
    if (unit != null && unit!.trim().isNotEmpty) b.write(' ${unit!.trim()}');
    if (rangeText != null && rangeText!.trim().isNotEmpty) {
      b.write(' (printed range ${rangeText!.trim()})');
    }
    b.write(', ${relativeDate(observedAt, now: now)}');
    return b.toString();
  }
}
