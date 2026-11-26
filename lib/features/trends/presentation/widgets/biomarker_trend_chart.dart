import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../app/theme/app_typography.dart';
import '../../../../app/theme/swaiva_colors.dart';
import '../../../../core/database/models/observation_entry.dart';
import '../../../../shared/widgets/sparkline_chart.dart';
import '../../../../shared/widgets/sw_cards.dart';
import '../../../../shared/widgets/sw_components.dart';
import '../../domain/trend_calculator.dart';

/// SwTone for a range flag; neutral when the report printed none.
SwTone _flagTone(AbnormalFlag f) => switch (f) {
  AbnormalFlag.high => SwTone.high,
  AbnormalFlag.low => SwTone.low,
  AbnormalFlag.normal => SwTone.ok,
  _ => SwTone.neutral,
};

String? _flagLabel(AbnormalFlag f) => switch (f) {
  AbnormalFlag.high => 'High',
  AbnormalFlag.low => 'Low',
  AbnormalFlag.normal => 'Normal',
  _ => null,
};

String _fmt(double v) => v.toStringAsFixed(v % 1 == 0 ? 0 : 1);

/// One trend as a card: icon chip + test name, big latest value, delta chip,
/// sparkline and a "N readings" line. Tap opens the detail sheet.
class BiomarkerTrendChart extends StatelessWidget {
  final BiomarkerTrendSummary summary;
  final void Function(ObservationEntry point)? onPointTap;

  const BiomarkerTrendChart({
    super.key,
    required this.summary,
    this.onPointTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    final pts = summary.chronologicalPoints;
    if (pts.isEmpty) return const SizedBox.shrink();
    final latest = summary.latestObservation;
    final unit = summary.unit ?? '';
    final values = pts
        .map((p) => p.valueNumeric ?? 0.0)
        .where((v) => v > 0)
        .toList();
    final delta = summary.deltaFromPrevious;
    final pct = summary.percentChangeFromPrevious;
    final up = (delta ?? 0) > 0;

    return SwTile(
      key: ValueKey('trend-card-${summary.canonicalCode}'),
      onTap: () => showTrendDetail(context, summary, onPointTap),
      radius: c.radiusTile,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const IconChip(Icons.trending_up_rounded),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  summary.testName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.cardTitle.copyWith(color: c.text),
                ),
              ),
              if (pct != null)
                SwStatusChip(
                  '${pct.abs().toStringAsFixed(1)}%',
                  icon: up
                      ? Icons.north_east_rounded
                      : Icons.south_east_rounded,
                  tone: _flagTone(latest.abnormalFlag),
                ),
              Icon(Icons.chevron_right_rounded, size: 20, color: c.textMuted),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Text.rich(
                  TextSpan(
                    style: AppTypography.metricLarge.copyWith(color: c.title),
                    children: [
                      TextSpan(
                        text: latest.valueNumeric != null
                            ? _fmt(latest.valueNumeric!)
                            : latest.valueText,
                      ),
                      if (unit.isNotEmpty)
                        TextSpan(
                          text: ' $unit',
                          style: AppTypography.metricUnit.copyWith(
                            color: c.textMuted,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              if (values.length >= 2)
                SparklineChart(
                  values: values,
                  width: 120,
                  height: 40,
                  dotColor: c.tile,
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '${pts.length} readings',
            style: AppTypography.cardSub.copyWith(color: c.textMuted),
          ),
        ],
      ),
    );
  }
}

/// Opens the detail sheet for [summary].
Future<void> showTrendDetail(
  BuildContext context,
  BiomarkerTrendSummary summary,
  void Function(ObservationEntry point)? onPointTap,
) {
  return showSwSheet<void>(
    context,
    (ctx) => SwSheet(
      title: summary.testName,
      children: [_TrendDetail(summary: summary, onPointTap: onPointTap)],
    ),
  );
}

class _TrendDetail extends StatefulWidget {
  final BiomarkerTrendSummary summary;
  final void Function(ObservationEntry point)? onPointTap;
  const _TrendDetail({required this.summary, this.onPointTap});

  @override
  State<_TrendDetail> createState() => _TrendDetailState();
}

class _TrendDetailState extends State<_TrendDetail> {
  static const _tabs = ['All', '1Y', '6M', '3M'];
  static const _months = [0, 12, 6, 3];
  int _tab = 0;
  int get _selectedMonths => _months[_tab];

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    final points = _inWindow(widget.summary.chronologicalPoints);
    final unit = widget.summary.unit ?? '';
    final dateFmt = DateFormat('dd MMM yy');
    final deltaPrev = widget.summary.deltaFromPrevious;
    final pctPrev = widget.summary.percentChangeFromPrevious;
    final earliest = points.first;
    final latest = points.last;

    String signed(double d) =>
        '${d < 0 ? "−" : "+"}${d.abs().toStringAsFixed(1)}';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilterPills(
          labels: _tabs,
          selected: _tab,
          onSelected: (i) => setState(() => _tab = i),
        ),
        const SizedBox(height: 14),
        SizedBox(height: 170, child: _buildBigChart(context, points)),
        const SizedBox(height: 14),
        if (points.length >= 2)
          Row(
            children: [
              Expanded(
                child: SwStatCard(
                  key: const ValueKey('trend-vs-previous'),
                  value: deltaPrev != null ? signed(deltaPrev) : '—',
                  label: pctPrev != null
                      ? 'vs previous · ${pctPrev.abs().toStringAsFixed(1)}%'
                      : 'vs previous',
                  icon: (deltaPrev ?? 0) < 0
                      ? Icons.south_east_rounded
                      : Icons.north_east_rounded,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: SwStatCard(
                  key: const ValueKey('trend-vs-first'),
                  value:
                      earliest.valueNumeric != null &&
                          latest.valueNumeric != null
                      ? signed(latest.valueNumeric! - earliest.valueNumeric!)
                      : '—',
                  label: 'vs first',
                  icon: Icons.flag_outlined,
                ),
              ),
            ],
          ),
        const SizedBox(height: 14),
        for (final p in points.reversed)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: SwTile(
              onTap: widget.onPointTap == null
                  ? null
                  : () => widget.onPointTap!(p),
              radius: c.radiusTile,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 36),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        dateFmt.format(
                          DateTime.fromMillisecondsSinceEpoch(p.observedAt),
                        ),
                        style: AppTypography.cardSub.copyWith(
                          color: c.textMuted,
                        ),
                      ),
                    ),
                    Text(
                      '${p.valueText} ${p.unit ?? unit}'.trim(),
                      style: AppTypography.cardTitle.copyWith(color: c.text),
                    ),
                    if (_flagLabel(p.abnormalFlag) != null) ...[
                      const SizedBox(width: 8),
                      SwStatusChip(
                        _flagLabel(p.abnormalFlag)!,
                        tone: _flagTone(p.abnormalFlag),
                      ),
                    ],
                    const SizedBox(width: 4),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 20,
                      color: c.textMuted,
                    ),
                  ],
                ),
              ),
            ),
          ),
        const SizedBox(height: 6),
        Center(
          child: Text(
            'On-phone maths · not medical advice',
            style: AppTypography.cardSub.copyWith(color: c.textMuted),
          ),
        ),
      ],
    );
  }

  /// Points within [_selectedMonths] of the latest reading (all when 0).
  /// Counted back from the latest reading, not today, so older reports
  /// still show; the latest reading is always kept.
  List<ObservationEntry> _inWindow(List<ObservationEntry> points) {
    if (_selectedMonths == 0) return points;
    final latest = DateTime.fromMillisecondsSinceEpoch(points.last.observedAt);
    final cutoff = DateTime(
      latest.year,
      latest.month - _selectedMonths,
      latest.day,
    ).millisecondsSinceEpoch;
    return points.where((p) => p.observedAt >= cutoff).toList();
  }

  Widget _buildBigChart(BuildContext context, List<ObservationEntry> points) {
    final c = context.sw;
    double minY = points
        .map((p) => p.valueNumeric ?? 0.0)
        .reduce((a, b) => a < b ? a : b);
    double maxY = points
        .map((p) => p.valueNumeric ?? 0.0)
        .reduce((a, b) => a > b ? a : b);

    if (widget.summary.refLow != null && widget.summary.refLow! < minY) {
      minY = widget.summary.refLow!;
    }
    if (widget.summary.refHigh != null && widget.summary.refHigh! > maxY) {
      maxY = widget.summary.refHigh!;
    }

    final yPadding = (maxY - minY) * 0.15;
    minY = (minY - yPadding).clamp(0.0, double.infinity);
    maxY = maxY + yPadding;

    final spots = <FlSpot>[];
    for (int i = 0; i < points.length; i++) {
      spots.add(FlSpot(i.toDouble(), points[i].valueNumeric ?? 0.0));
    }

    final hasRefRange = widget.summary.refHigh != null;
    final axisStyle = TextStyle(
      fontFamily: AppTypography.fontMono,
      fontSize: 11,
      color: c.textMuted,
    );

    return LineChart(
      LineChartData(
        minY: minY,
        maxY: maxY,
        minX: 0,
        // One reading in the window: give the axis a width.
        maxX: points.length > 1 ? (points.length - 1).toDouble() : 1,
        rangeAnnotations: hasRefRange
            ? RangeAnnotations(
                horizontalRangeAnnotations: [
                  HorizontalRangeAnnotation(
                    y1: widget.summary.refLow ?? minY,
                    y2: widget.summary.refHigh!,
                    color: c.okBg, // printed reference range band
                  ),
                ],
              )
            : null,
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          horizontalInterval: ((maxY - minY) / 3).clamp(1.0, double.infinity),
          getDrawingHorizontalLine: (value) =>
              FlLine(color: c.line, strokeWidth: 1),
        ),
        titlesData: FlTitlesData(
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 40,
              getTitlesWidget: (val, meta) =>
                  Text(val.toStringAsFixed(0), style: axisStyle),
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 22,
              interval: 1,
              getTitlesWidget: (val, meta) {
                final idx = val.toInt();
                if (val != idx.toDouble() || idx < 0 || idx >= points.length) {
                  return const SizedBox.shrink();
                }
                final d = DateTime.fromMillisecondsSinceEpoch(
                  points[idx].observedAt,
                );
                return Text(DateFormat('d MMM').format(d), style: axisStyle);
              },
            ),
          ),
          topTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          rightTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
        ),
        borderData: FlBorderData(show: false),
        lineTouchData: LineTouchData(
          enabled: true,
          touchCallback: (event, response) {
            if (event is FlTapUpEvent && response?.lineBarSpots != null) {
              final spot = response!.lineBarSpots!.first;
              final idx = spot.x.toInt();
              if (idx >= 0 && idx < points.length) {
                widget.onPointTap?.call(points[idx]);
              }
            }
          },
        ),
        lineBarsData: [
          LineChartBarData(
            spots: spots,
            isCurved: true,
            curveSmoothness: 0.35,
            color: c.chartLine,
            barWidth: 2.2,
            isStrokeCapRound: true,
            belowBarData: BarAreaData(
              show: true,
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [c.chartFill, c.chartFill.withValues(alpha: 0)],
              ),
            ),
            dotData: FlDotData(
              show: true,
              getDotPainter: (spot, percent, barData, index) {
                final obs = points[index];
                var dotStroke = c.chartLine;
                if (obs.abnormalFlag == AbnormalFlag.high) {
                  dotStroke = c.highFg;
                } else if (obs.abnormalFlag == AbnormalFlag.low) {
                  dotStroke = c.lowFg;
                }

                return FlDotCirclePainter(
                  radius: 4.5,
                  color: c.sheet,
                  strokeColor: dotStroke,
                  strokeWidth: 2.2,
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
