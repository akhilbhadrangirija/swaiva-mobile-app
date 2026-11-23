import '../../database/app_database.dart';
import '../../database/models/observation_entry.dart';
import 'fact.dart';

/// Turns rows from SQL/FTS into numbered facts for one profile. Changes
/// between reports are computed here in Dart and added as their own facts,
/// so a writer can mention them without inventing a number.
class FactBuilder {
  FactBuilder._();

  static const int maxReadings = 8;

  static List<Fact> fromObservations(
    AppDatabase db,
    int profileId,
    List<ObservationEntry> observations,
  ) {
    final sorted = List.of(observations)
      ..sort((a, b) => b.observedAt.compareTo(a.observedAt));
    final picked = sorted.take(maxReadings).toList();
    final facts = <Fact>[];
    var n = 1;
    for (final o in picked) {
      final doc = db.getDocumentById(o.docId, profileId: profileId);
      if (doc == null) continue; // never cite rows outside the profile
      facts.add(Fact(
        id: 'f${n++}',
        testName: o.rawTestName,
        valueText: o.valueText,
        unit: o.unit,
        rangeText: o.refRangeRaw ?? _range(o),
        observedAt: DateTime.fromMillisecondsSinceEpoch(o.observedAt),
        reportId: doc.id,
        reportTitle: doc.title,
        labName: doc.providerName,
        observationId: o.id,
      ));
    }

    // Latest vs previous for each test with 2+ numeric readings.
    final byCode = <String, List<ObservationEntry>>{};
    for (final o in picked.where((o) => o.valueNumeric != null)) {
      byCode.putIfAbsent(o.canonicalCode, () => []).add(o);
    }
    for (final list in byCode.values.where((l) => l.length >= 2)) {
      final latest = list[0];
      final previous = list[1];
      final delta = latest.valueNumeric! - previous.valueNumeric!;
      facts.add(Fact(
        id: 'f${n++}',
        testName:
            'Change in ${latest.rawTestName} since the previous report',
        valueText: '${delta >= 0 ? '+' : ''}${_fmt(delta)}',
        unit: latest.unit,
        observedAt: DateTime.fromMillisecondsSinceEpoch(latest.observedAt),
        reportId: latest.docId,
        reportTitle: '',
        computedLabel: 'calculated from your last 2 reports',
      ));
    }
    return facts;
  }

  static String? _range(ObservationEntry o) {
    if (o.refRangeLow != null && o.refRangeHigh != null) {
      return '${_fmt(o.refRangeLow!)}-${_fmt(o.refRangeHigh!)}';
    }
    return null;
  }

  static String _fmt(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(1);
}
