import '../../../core/ai/grounding/relative_date.dart';
import '../../../core/cloud/payload_guard.dart';
import '../../../core/database/models/document_entry.dart';
import '../../../core/database/models/observation_entry.dart';
import '../../../core/normalizer/biomarker_dictionary.dart';
import 'family_alert.dart';

/// Builds a family alert from a just-saved, reviewed report: each value is
/// compared with the range printed on that report. Rows with no printed
/// range are skipped. Only test names and directions come out.
class AlertBuilder {
  AlertBuilder._();

  /// Null when nothing is outside its printed range.
  static FamilyAlertContent? build({
    required DocumentEntry doc,
    required List<ObservationEntry> rows,
    required BiomarkerDictionary dictionary,
    Iterable<String> knownNames = const [],
    DateTime? now,
  }) {
    final items = <AlertItem>[];
    for (final o in rows) {
      final direction = directionOf(o);
      if (direction == null) continue;
      final name = _name(o, dictionary, knownNames);
      if (name == null) continue;
      final item = AlertItem(name, direction);
      if (!items.contains(item)) items.add(item);
      if (items.length == FamilyAlertContent.maxItems) break;
    }
    if (items.isEmpty) return null;
    final at = DateTime.fromMillisecondsSinceEpoch(
      doc.reportDate ?? doc.importedAt,
    );
    return FamilyAlertContent(
      reportLabel: _label(doc.docType),
      relativeDate: relativeDate(at, now: now),
      items: items,
    );
  }

  /// Above or below the printed range, or null (in range, no printed range,
  /// or no numeric value).
  static AlertDirection? directionOf(ObservationEntry o) {
    final printed = o.refRangeRaw?.trim() ?? '';
    final v = o.valueNumeric;
    if (printed.isEmpty || v == null) return null;
    if (o.refRangeHigh != null && v > o.refRangeHigh!) {
      return AlertDirection.above;
    }
    if (o.refRangeLow != null && v < o.refRangeLow!) {
      return AlertDirection.below;
    }
    return null;
  }

  /// The dictionary's name for a known test, else the printed name if it is
  /// a plain test name (no digits that could be values, no person's name).
  static String? _name(
    ObservationEntry o,
    BiomarkerDictionary dictionary,
    Iterable<String> knownNames,
  ) {
    final candidate =
        (dictionary.getDefinition(o.canonicalCode)?.name ?? o.rawTestName)
            .trim();
    if (!AlertNames.isSafe(candidate)) return null;
    try {
      PayloadGuard.verify(candidate, knownNames: knownNames);
    } catch (_) {
      return null;
    }
    return candidate;
  }

  static String _label(DocType t) => switch (t) {
    DocType.labReport => 'lab report',
    _ => 'report',
  };
}
