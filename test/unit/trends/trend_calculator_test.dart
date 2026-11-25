import 'package:flutter_test/flutter_test.dart';
import 'package:swaiva_app/core/database/models/observation_entry.dart';
import 'package:swaiva_app/features/trends/domain/trend_calculator.dart';

void main() {
  test(
    'PRD Acceptance Criteria FEAT-04: Three HbA1c entries compute exact deltas',
    () {
      // 3 reports dated Jan, May, Oct 2026
      final hba1cJan = ObservationEntry(
        id: 'obs-jan',
        docId: 'doc-jan',
        canonicalCode: 'HBA1C',
        rawTestName: 'Glycosylated Hemoglobin',
        valueNumeric: 7.4,
        valueText: '7.4',
        unit: '%',
        refRangeLow: 4.0,
        refRangeHigh: 5.6,
        abnormalFlag: AbnormalFlag.high,
        observedAt: 1767225600000, // Jan 2026
        pageNum: 1,
        bboxJson: '[0.1, 0.2, 0.4, 0.25]',
        confidence: 0.95,
      );

      final hba1cMay = ObservationEntry(
        id: 'obs-may',
        docId: 'doc-may',
        canonicalCode: 'HBA1C',
        rawTestName: 'HbA1c',
        valueNumeric: 6.9,
        valueText: '6.9',
        unit: '%',
        refRangeLow: 4.0,
        refRangeHigh: 5.6,
        abnormalFlag: AbnormalFlag.high,
        observedAt: 1777593600000, // May 2026
        pageNum: 1,
        bboxJson: '[0.1, 0.2, 0.4, 0.25]',
        confidence: 0.95,
      );

      final hba1cOct = ObservationEntry(
        id: 'obs-oct',
        docId: 'doc-oct',
        canonicalCode: 'HBA1C',
        rawTestName: 'Hemoglobin A1c',
        valueNumeric: 6.5,
        valueText: '6.5',
        unit: '%',
        refRangeLow: 4.0,
        refRangeHigh: 5.6,
        abnormalFlag: AbnormalFlag.high,
        observedAt: 1790812800000, // Oct 2026
        pageNum: 1,
        bboxJson: '[0.1, 0.2, 0.4, 0.25]',
        confidence: 0.95,
      );

      final singleTsh = ObservationEntry(
        id: 'obs-tsh',
        docId: 'doc-jan',
        canonicalCode: 'TSH',
        rawTestName: 'TSH',
        valueNumeric: 2.5,
        valueText: '2.5',
        unit: 'μIU/mL',
        abnormalFlag: AbnormalFlag.normal,
        observedAt: 1767225600000,
        pageNum: 1,
        bboxJson: '[0.1, 0.4, 0.4, 0.45]',
        confidence: 0.92,
      );

      final summaries = TrendCalculator.computeTrends([
        hba1cOct, // Feed in mixed order to test chronological sorting
        singleTsh,
        hba1cJan,
        hba1cMay,
      ], minCount: 2);

      // TSH has only 1 entry so it must be excluded
      expect(summaries.length, 1);
      final hba1cTrend = summaries.first;

      expect(hba1cTrend.canonicalCode, 'HBA1C');
      expect(hba1cTrend.chronologicalPoints.length, 3);
      expect(hba1cTrend.chronologicalPoints.first.id, 'obs-jan');
      expect(hba1cTrend.chronologicalPoints.last.id, 'obs-oct');

      // Prior was 6.9, latest is 6.5 -> delta = -0.4
      expect(hba1cTrend.deltaFromPrevious! - (-0.4) < 0.0001, isTrue);
      // Relative pct change = (-0.4 / 6.9) * 100 = -5.797% (~ -5.8%)
      expect(
        (hba1cTrend.percentChangeFromPrevious! + 5.797).abs() < 0.05,
        isTrue,
      );

      // Overall delta from earliest (7.4 to 6.5) = -0.9
      expect((hba1cTrend.deltaOverall! - (-0.9)).abs() < 0.0001, isTrue);
    },
  );

  group('mixed units', () {
    ObservationEntry glucose(String id, double v, String? unit, int day) =>
        ObservationEntry(
          id: id,
          docId: 'doc-$id',
          canonicalCode: 'GLUCOSE_FASTING',
          rawTestName: 'Fasting glucose',
          valueNumeric: v,
          valueText: '$v',
          unit: unit,
          abnormalFlag: AbnormalFlag.normal,
          observedAt: DateTime(2026, 1, day).millisecondsSinceEpoch,
          pageNum: 1,
          bboxJson: '[0, 0, 1, 1]',
          confidence: 1.0,
        );

    test('a reading in another unit is left out of the delta', () {
      final trends = TrendCalculator.computeTrends([
        glucose('a', 95, 'mg/dL', 1),
        glucose('b', 98, 'mg/dL', 2),
        glucose('c', 5.4, 'mmol/L', 3),
        glucose('d', 5.6, 'mmol / L', 4),
      ]);
      expect(trends, hasLength(1));
      final t = trends.single;
      expect(t.unit, 'mmol / L');
      expect(t.chronologicalPoints.map((p) => p.id), ['c', 'd']);
      expect(t.deltaFromPrevious, closeTo(0.2, 1e-9));
      expect(t.deltaOverall, closeTo(0.2, 1e-9));
    });

    test('readings with no unit stay in the trend', () {
      final t = TrendCalculator.computeTrends([
        glucose('a', 95, null, 1),
        glucose('b', 98, 'mg/dL', 2),
      ]).single;
      expect(t.chronologicalPoints, hasLength(2));
      expect(t.deltaFromPrevious, 3);
    });

    test('one reading left in the latest unit is not a trend', () {
      final trends = TrendCalculator.computeTrends([
        glucose('a', 98, 'mg/dL', 1),
        glucose('b', 5.4, 'mmol/L', 2),
      ]);
      expect(trends, isEmpty);
    });
  });
}
