import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../app/theme/app_typography.dart';
import '../../../../app/theme/swaiva_colors.dart';
import '../../../../core/database/models/observation_entry.dart';
import '../../../../shared/widgets/paper_card.dart';
import '../../../../shared/widgets/sparkline_chart.dart';
import '../../../../shared/widgets/sw_components.dart';
import '../../../../shared/widgets/swaiva_badge.dart';
import '../../domain/trend_calculator.dart';

/// Longitudinal biomarker trend card matching `.tcard` in the design.
/// Supports both compact sparkline view and rich expanded chart with reference range bands,
/// metrics comparison grid, and source-cited individual readings.
class BiomarkerTrendChart extends StatefulWidget {
  final BiomarkerTrendSummary summary;
  final void Function(ObservationEntry point)? onPointTap;

  const BiomarkerTrendChart({
    super.key,
    required this.summary,
    this.onPointTap,
  });

  @override
  State<BiomarkerTrendChart> createState() => _BiomarkerTrendChartState();
}

class _BiomarkerTrendChartState extends State<BiomarkerTrendChart> {
  bool _isExpanded = false;
  int _selectedMonths = 0; // 0 = All

  @override
  Widget build(BuildContext context) {
    final allPoints = widget.summary.chronologicalPoints;
    if (allPoints.isEmpty) return const SizedBox.shrink();
    // The chart and the readings list follow the All/1Y/6M/3M tab.
    final points = _inWindow(allPoints);

    final dateFormat = DateFormat('MMM yy');
    final latestVal = widget.summary.latestObservation.valueNumeric ?? 0.0;
    final unit = widget.summary.unit ?? '';

    final earliest = points.first;
    final latest = points.last;
    final earliestDateStr = dateFormat.format(
      DateTime.fromMillisecondsSinceEpoch(earliest.observedAt),
    );
    final latestDateStr = dateFormat.format(
      DateTime.fromMillisecondsSinceEpoch(latest.observedAt),
    );

    // The card header and sparkline always describe every reading.
    final allRangeStr =
        '${dateFormat.format(DateTime.fromMillisecondsSinceEpoch(allPoints.first.observedAt))}'
        ' – '
        '${dateFormat.format(DateTime.fromMillisecondsSinceEpoch(allPoints.last.observedAt))}';
    final values = allPoints
        .map((ObservationEntry p) => p.valueNumeric ?? 0.0)
        .where((double v) => v > 0)
        .toList();

    final isDeltaNegative = (widget.summary.deltaFromPrevious ?? 0) < 0;
    final deltaText = widget.summary.deltaFromPrevious != null
        ? '${isDeltaNegative ? "−" : "+"}${widget.summary.deltaFromPrevious!.abs().toStringAsFixed(1)} $unit'
        : null;
    final pctText = widget.summary.percentChangeFromPrevious != null
        ? '(${isDeltaNegative ? "−" : "+"}${widget.summary.percentChangeFromPrevious!.abs().toStringAsFixed(1)}% relative)'
        : '';

    final flag = _mapAbnormalFlag(
      widget.summary.latestObservation.abnormalFlag,
    );

    final c = context.sw;
    final strong = TextStyle(
      fontFamily: AppTypography.fontSans,
      color: c.paperStrong,
    );
    final body = TextStyle(
      fontFamily: AppTypography.fontSans,
      fontSize: 12,
      height: 1.4,
      color: c.paperBody,
    );

    // `.tcard`
    return PaperCard(
      margin: const EdgeInsets.only(top: 10),
      borderRadius: c.isLight ? 28 : 22,
      padding: const EdgeInsets.all(16),
      onTap: () {
        setState(() {
          _isExpanded = !_isExpanded;
        });
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // `.top`: eyebrow, name and value; sparkline on the right
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Eyebrow(
                      '${allPoints.length} REPORTS · $allRangeStr',
                      onPaper: true,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      widget.summary.testName,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: strong.copyWith(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    // `.val`
                    RichText(
                      text: TextSpan(
                        style: strong.copyWith(
                          fontSize: 24,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -1.0,
                        ),
                        children: [
                          TextSpan(
                            text: latestVal > 0
                                ? latestVal.toStringAsFixed(1)
                                : widget.summary.latestObservation.valueText,
                          ),
                          TextSpan(
                            text: ' $unit',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                              letterSpacing: 0,
                              color: c.paperMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              if (!_isExpanded && values.length >= 2)
                SparklineChart(
                  values: values,
                  width: 110,
                  height: 44,
                  showDots: true,
                ),
            ],
          ),
          const SizedBox(height: 10),

          // `.foot`: change and status
          Row(
            children: [
              Expanded(
                child: Text(
                  deltaText != null
                      ? 'vs previous: $deltaText $pctText'
                      : 'Initial reading in vault',
                  style: body,
                ),
              ),
              const SizedBox(width: 8),
              SwaivaBadge(
                text: flag.name.toUpperCase(),
                type: flag,
                onPaper: true,
              ),
              const SizedBox(width: 4),
              Icon(
                _isExpanded
                    ? Icons.keyboard_arrow_up
                    : Icons.keyboard_arrow_down,
                size: 18,
                color: c.paperMuted,
              ),
            ],
          ),

          // `.readings`
          if (_isExpanded) ...[
            const SizedBox(height: 12),
            Divider(height: 1, thickness: 1, color: c.paperLine),
            const SizedBox(height: 12),

            // Timeframe tabs
            Row(
              children: [
                _buildTimeTab(0, 'All'),
                const SizedBox(width: 4),
                _buildTimeTab(12, '1Y'),
                const SizedBox(width: 4),
                _buildTimeTab(6, '6M'),
                const SizedBox(width: 4),
                _buildTimeTab(3, '3M'),
              ],
            ),
            const SizedBox(height: 14),

            const Eyebrow('Tap any point to open its source', onPaper: true),
            const SizedBox(height: 10),

            SizedBox(height: 150, child: _buildBigChart(context, points)),
            const SizedBox(height: 14),

            // Latest vs previous / earliest vs latest
            if (points.length >= 2) ...[
              Row(
                children: [
                  Expanded(
                    child: _metricBox(
                      context,
                      label: 'Latest vs previous',
                      value: deltaText ?? '—',
                      sub: '$pctText relative',
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _metricBox(
                      context,
                      label: 'Earliest vs latest',
                      value: _calculateEarliestDelta(earliest, latest, unit),
                      sub: '$earliestDateStr → $latestDateStr',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
            ],

            const Padding(
              padding: EdgeInsets.only(top: 12, bottom: 4),
              child: Eyebrow(
                'Readings · tap to open the source',
                onPaper: true,
              ),
            ),
            ...points.reversed.map((ObservationEntry p) {
              final pDate = DateFormat('dd MMM yyyy')
                  .format(DateTime.fromMillisecondsSinceEpoch(p.observedAt));
              final pFlag = _mapAbnormalFlag(p.abnormalFlag);

              // `.reading`
              return InkWell(
                onTap: widget.onPointTap != null
                    ? () => widget.onPointTap!(p)
                    : null,
                child: Container(
                  constraints: const BoxConstraints(minHeight: 48),
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(
                    border: Border(bottom: BorderSide(color: c.paperLine)),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${p.valueText} ${p.unit ?? ""}',
                              style: strong.copyWith(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 1),
                            Text(
                              '$pDate · ${p.rawTestName} · page ${p.pageNum}',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: body.copyWith(fontSize: 11.5),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      SwaivaBadge(
                        text: pFlag.name.toUpperCase(),
                        type: pFlag,
                        onPaper: true,
                      ),
                    ],
                  ),
                ),
              );
            }),

            // `.math-note`
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                'Calculated on your phone from the values in your reports. Swaiva compares numbers; it doesn’t interpret what they mean for you.',
                style: body.copyWith(fontSize: 11.5, height: 1.45),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _metricBox(
    BuildContext context, {
    required String label,
    required String value,
    required String sub,
  }) {
    final c = context.sw;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: c.paperLine),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Eyebrow(label, onPaper: true),
          const SizedBox(height: 6),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: AppTypography.fontSans,
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: c.paperStrong,
            ),
          ),
          Text(
            sub,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: AppTypography.fontSans,
              fontSize: 11.5,
              color: c.paperBody,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTimeTab(int months, String label) {
    final c = context.sw;
    final isSelected = _selectedMonths == months;
    return Material(
      color: isSelected ? c.paperStrong : Colors.transparent,
      shape: StadiumBorder(
        side: isSelected ? BorderSide.none : BorderSide(color: c.paperLine),
      ),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: () => setState(() => _selectedMonths = months),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Text(
            label,
            style: AppTypography.badge.copyWith(
              fontWeight: FontWeight.w600,
              color: isSelected ? c.paper : c.paperMuted,
            ),
          ),
        ),
      ),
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
      color: c.paperMuted,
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
              FlLine(color: c.paperLine, strokeWidth: 1),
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
              getTitlesWidget: (val, meta) {
                final idx = val.toInt();
                if (idx < 0 || idx >= points.length) {
                  return const SizedBox.shrink();
                }
                final d = DateTime.fromMillisecondsSinceEpoch(
                  points[idx].observedAt,
                );
                return Text(
                  DateFormat('MMM yy').format(d).toUpperCase(),
                  style: axisStyle,
                );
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
                  dotStroke = c.paperHighFg;
                } else if (obs.abnormalFlag == AbnormalFlag.low) {
                  dotStroke = c.paperLowFg;
                }

                return FlDotCirclePainter(
                  radius: 4.5,
                  color: c.paper,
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

  String _calculateEarliestDelta(
    ObservationEntry earliest,
    ObservationEntry latest,
    String unit,
  ) {
    if (earliest.valueNumeric == null || latest.valueNumeric == null) {
      return '—';
    }
    final delta = latest.valueNumeric! - earliest.valueNumeric!;
    final sign = delta >= 0 ? '+' : '−';
    return '$sign${delta.abs().toStringAsFixed(1)} $unit';
  }

  BadgeType _mapAbnormalFlag(AbnormalFlag flag) {
    switch (flag) {
      case AbnormalFlag.high:
        return BadgeType.high;
      case AbnormalFlag.low:
        return BadgeType.low;
      case AbnormalFlag.normal:
        return BadgeType.normal;
      default:
        return BadgeType.neutral;
    }
  }
}
