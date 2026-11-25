import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_typography.dart';
import '../../../../core/database/models/observation_entry.dart';
import '../../../../shared/widgets/paper_card.dart';
import '../../../../shared/widgets/sparkline_chart.dart';
import '../../../../shared/widgets/swaiva_badge.dart';
import '../../domain/trend_calculator.dart';

/// Longitudinal biomarker trend card matching `.trend-card` from the Swaiva HTML reference.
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
    final allEarliestStr = dateFormat.format(
      DateTime.fromMillisecondsSinceEpoch(allPoints.first.observedAt),
    );
    final allLatestStr = dateFormat.format(
      DateTime.fromMillisecondsSinceEpoch(allPoints.last.observedAt),
    );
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

    return PaperCard(
      margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      borderRadius: 24,
      padding: const EdgeInsets.all(17),
      onTap: () {
        setState(() {
          _isExpanded = !_isExpanded;
        });
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Top Row: Eyebrow + Name + Value on left, Sparkline on right
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${allPoints.length} REPORTS · ${allEarliestStr.toUpperCase()} – ${allLatestStr.toUpperCase()}',
                      style: AppTypography.eyebrowDark,
                    ),
                    const SizedBox(height: 5),
                    Text(
                      widget.summary.testName,
                      style: const TextStyle(
                        fontFamily: AppTypography.fontSans,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: AppColors.paperStrong,
                      ),
                    ),
                    const SizedBox(height: 4),
                    RichText(
                      text: TextSpan(
                        style: const TextStyle(
                          fontFamily: AppTypography.fontSans,
                          fontSize: 24,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -1.0,
                          color: AppColors.paperStrong,
                        ),
                        children: [
                          TextSpan(
                            text: latestVal > 0
                                ? latestVal.toStringAsFixed(1)
                                : widget.summary.latestObservation.valueText,
                          ),
                          TextSpan(
                            text: ' $unit',
                            style: AppTypography.metricUnit,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              // Sparkline on right
              if (!_isExpanded && values.length >= 2)
                SparklineChart(
                  values: values,
                  width: 110,
                  height: 42,
                  showDots: true,
                ),
            ],
          ),
          const SizedBox(height: 8),

          // Foot Row: vs previous text & status badge
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                deltaText != null
                    ? 'vs previous: $deltaText $pctText'
                    : 'Initial reading in vault',
                style: const TextStyle(
                  fontFamily: AppTypography.fontMono,
                  fontSize: 8.5,
                  color: AppColors.paperBody,
                ),
              ),
              Row(
                children: [
                  SwaivaBadge(text: flag.name.toUpperCase(), type: flag),
                  const SizedBox(width: 4),
                  Icon(
                    _isExpanded
                        ? Icons.keyboard_arrow_up
                        : Icons.keyboard_arrow_down,
                    size: 16,
                    color: AppColors.paperBody,
                  ),
                ],
              ),
            ],
          ),

          // Expanded detail view
          if (_isExpanded) ...[
            const Divider(height: 24, color: Color(0x1F1F3447)),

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

            const Text(
              'TAP ANY POINT TO OPEN ITS SOURCE',
              style: AppTypography.eyebrowDark,
            ),
            const SizedBox(height: 10),

            // Big fl_chart with reference range band
            SizedBox(height: 150, child: _buildBigChart(context, points)),
            const SizedBox(height: 14),

            // Metrics Comparison Grid (2 columns)
            if (points.length >= 2) ...[
              Row(
                children: [
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0x0F1F3447),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'LATEST VS PREVIOUS',
                            style: TextStyle(
                              fontFamily: AppTypography.fontMono,
                              fontSize: 7.5,
                              letterSpacing: 0.8,
                              color: AppColors.paperBody,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            deltaText ?? '—',
                            style: const TextStyle(
                              fontFamily: AppTypography.fontSans,
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: AppColors.paperStrong,
                            ),
                          ),
                          Text(
                            '$pctText relative',
                            style: const TextStyle(
                              fontFamily: AppTypography.fontSans,
                              fontSize: 12,
                              color: AppColors.paperBody,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0x0F1F3447),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'EARLIEST VS LATEST',
                            style: TextStyle(
                              fontFamily: AppTypography.fontMono,
                              fontSize: 8.5,
                              letterSpacing: 0.8,
                              color: AppColors.paperBody,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _calculateEarliestDelta(earliest, latest, unit),
                            style: const TextStyle(
                              fontFamily: AppTypography.fontSans,
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: AppColors.paperStrong,
                            ),
                          ),
                          Text(
                            '$earliestDateStr → $latestDateStr',
                            style: const TextStyle(
                              fontFamily: AppTypography.fontSans,
                              fontSize: 12,
                              color: AppColors.paperBody,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
            ],

            const Text(
              'Calculated on your phone from the values in your reports. Swaiva compares numbers; it doesn’t interpret what they mean for you.',
              style: TextStyle(
                fontFamily: AppTypography.fontMono,
                fontSize: 8,
                height: 1.45,
                color: AppColors.paperBody,
              ),
            ),
            const SizedBox(height: 14),

            // Readings: Source-cited individual observations
            const Text(
              'READINGS · SOURCE CITED',
              style: AppTypography.eyebrowDark,
            ),
            const SizedBox(height: 6),
            ...points.reversed.map((ObservationEntry p) {
              final pDate = DateFormat('dd MMM yyyy')
                  .format(DateTime.fromMillisecondsSinceEpoch(p.observedAt));
              final pFlag = _mapAbnormalFlag(p.abnormalFlag);

              return InkWell(
                onTap: widget.onPointTap != null
                    ? () => widget.onPointTap!(p)
                    : null,
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: const BoxDecoration(
                    border: Border(
                      top: BorderSide(color: Color(0x171F3447), width: 1),
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              pDate,
                              style: const TextStyle(
                                fontFamily: AppTypography.fontSans,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: AppColors.paperStrong,
                              ),
                            ),
                            Text(
                              '${p.rawTestName} · page ${p.pageNum}',
                              style: const TextStyle(
                                fontFamily: AppTypography.fontSans,
                                fontSize: 12,
                                color: AppColors.paperBody,
                              ),
                            ),
                          ],
                        ),
                      ),
                      SwaivaBadge(text: pFlag.name.toUpperCase(), type: pFlag),
                      const SizedBox(width: 8),
                      Text(
                        '${p.valueText} ${p.unit ?? ""}',
                        style: const TextStyle(
                          fontFamily: AppTypography.fontSans,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.paperStrong,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
          ],
        ],
      ),
    );
  }

  Widget _buildTimeTab(int months, String label) {
    final isSelected = _selectedMonths == months;
    return GestureDetector(
      onTap: () => setState(() => _selectedMonths = months),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.paperStrong : const Color(0x0F1F3447),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: AppTypography.fontMono,
            fontSize: 8.5,
            fontWeight: FontWeight.w600,
            color: isSelected ? Colors.white : const Color(0xFF6C8395),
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
                    color: const Color(0x1F3D9A7A), // green reference band
                  ),
                ],
              )
            : null,
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          horizontalInterval: ((maxY - minY) / 3).clamp(1.0, double.infinity),
          getDrawingHorizontalLine: (value) =>
              const FlLine(color: Color(0x1A2A475F), strokeWidth: 1),
        ),
        titlesData: FlTitlesData(
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 32,
              getTitlesWidget: (val, meta) => Text(
                val.toStringAsFixed(0),
                style: const TextStyle(
                  fontFamily: AppTypography.fontMono,
                  fontSize: 7.5,
                  color: Color(0xFF687D8E),
                ),
              ),
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 20,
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
                  style: const TextStyle(
                    fontFamily: AppTypography.fontMono,
                    fontSize: 7,
                    color: Color(0xFF687D8E),
                  ),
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
            color: const Color(0xFF3479B9),
            barWidth: 2.2,
            isStrokeCapRound: true,
            dotData: FlDotData(
              show: true,
              getDotPainter: (spot, percent, barData, index) {
                final obs = points[index];
                Color dotStroke = const Color(0xFF3479B9);
                if (obs.abnormalFlag == AbnormalFlag.high) {
                  dotStroke = AppColors.high;
                } else if (obs.abnormalFlag == AbnormalFlag.low) {
                  dotStroke = AppColors.low;
                }

                return FlDotCirclePainter(
                  radius: 4.5,
                  color: AppColors.paper,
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
