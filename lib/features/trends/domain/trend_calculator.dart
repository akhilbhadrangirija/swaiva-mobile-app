import '../../../core/database/models/observation_entry.dart';

/// Summary metrics computed deterministically between longitudinal biomarker observations
class BiomarkerTrendSummary {
  final String canonicalCode;
  final String testName;
  final String? unit;
  final double? refLow;
  final double? refHigh;
  final List<ObservationEntry> chronologicalPoints;
  final ObservationEntry latestObservation;
  final ObservationEntry? previousObservation;
  final ObservationEntry earliestObservation;
  final double? deltaFromPrevious;
  final double? percentChangeFromPrevious;
  final double? deltaOverall;
  final double? percentChangeOverall;

  BiomarkerTrendSummary({
    required this.canonicalCode,
    required this.testName,
    this.unit,
    this.refLow,
    this.refHigh,
    required this.chronologicalPoints,
    required this.latestObservation,
    this.previousObservation,
    required this.earliestObservation,
    this.deltaFromPrevious,
    this.percentChangeFromPrevious,
    this.deltaOverall,
    this.percentChangeOverall,
  });

  List<ObservationEntry> get points => chronologicalPoints;
  double? get overallDelta => deltaOverall;
  double? get overallPercentChange => percentChangeOverall;
}

/// Pure Dart calculator for longitudinal biomarker analytics
class TrendCalculator {
  TrendCalculator._();

  /// Groups observations by canonical code and computes longitudinal trend metrics
  /// Only includes biomarkers with at least [minCount] entries (default 2).
  static List<BiomarkerTrendSummary> computeTrends(
    List<ObservationEntry> allObservations, {
    int minCount = 2,
  }) {
    // 1. Group observations by canonical code
    final Map<String, List<ObservationEntry>> grouped = {};
    for (final obs in allObservations) {
      if (obs.valueNumeric == null) continue;
      grouped.putIfAbsent(obs.canonicalCode, () => []).add(obs);
    }

    final summaries = <BiomarkerTrendSummary>[];

    for (final entry in grouped.entries) {
      final sorted = List<ObservationEntry>.from(entry.value)
        ..sort((a, b) => a.observedAt.compareTo(b.observedAt)); // Ascending
      final points = _inLatestUnit(sorted);

      if (points.length < minCount) continue;

      final latest = points.last;
      final earliest = points.first;
      final previous = points.length >= 2 ? points[points.length - 2] : null;

      double? deltaFromPrev;
      double? pctFromPrev;
      if (previous != null &&
          latest.valueNumeric != null &&
          previous.valueNumeric != null) {
        deltaFromPrev = latest.valueNumeric! - previous.valueNumeric!;
        if (previous.valueNumeric! != 0) {
          pctFromPrev = (deltaFromPrev / previous.valueNumeric!) * 100.0;
        }
      }

      double? deltaOverall;
      double? pctOverall;
      if (latest.valueNumeric != null && earliest.valueNumeric != null) {
        deltaOverall = latest.valueNumeric! - earliest.valueNumeric!;
        if (earliest.valueNumeric! != 0) {
          pctOverall = (deltaOverall / earliest.valueNumeric!) * 100.0;
        }
      }

      summaries.add(
        BiomarkerTrendSummary(
          canonicalCode: entry.key,
          testName: latest.rawTestName,
          unit: latest.unit,
          refLow: latest.refRangeLow,
          refHigh: latest.refRangeHigh,
          chronologicalPoints: points,
          latestObservation: latest,
          previousObservation: previous,
          earliestObservation: earliest,
          deltaFromPrevious: deltaFromPrev,
          percentChangeFromPrevious: pctFromPrev,
          deltaOverall: deltaOverall,
          percentChangeOverall: pctOverall,
        ),
      );
    }

    // Sort by latest observed date descending
    summaries.sort(
      (a, b) => b.latestObservation.observedAt.compareTo(
        a.latestObservation.observedAt,
      ),
    );
    return summaries;
  }

  /// Keeps the readings in the unit of the latest reading that has one, so
  /// deltas never mix units (glucose 98 mg/dL then 5.4 mmol/L is not a
  /// -94% change). Readings with no unit are kept. [points] is ascending.
  static List<ObservationEntry> _inLatestUnit(List<ObservationEntry> points) {
    String? unitKey(ObservationEntry o) {
      final u = o.unit?.trim();
      if (u == null || u.isEmpty) return null;
      return u
          .toLowerCase()
          .replaceAll(RegExp(r'\s+'), '')
          .replaceAll(RegExp('[µμ]'), 'u');
    }

    String? ref;
    for (final o in points.reversed) {
      ref = unitKey(o);
      if (ref != null) break;
    }
    if (ref == null) return points;
    return points.where((o) {
      final k = unitKey(o);
      return k == null || k == ref;
    }).toList();
  }
}
