import 'package:flutter/material.dart';

import '../../../../app/theme/app_typography.dart';
import '../../../../app/theme/swaiva_colors.dart';
import '../../domain/models/structured_health_response.dart';

/// Single consolidated Trend Insight Card displaying deterministic biomarker
/// comparison metrics between readings without repeating calculations elsewhere.
class TrendInsightCard extends StatelessWidget {
  final TrendInsightModel trend;

  const TrendInsightCard({
    super.key,
    required this.trend,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    final isUp = trend.isIncrease;
    final isDown = trend.isDecrease;

    // Direction chip: status fg on its own bg.
    final (chipFg, chipBg) = isUp
        ? (c.highFg, c.highBg)
        : isDown
            ? (c.lowFg, c.lowBg)
            : (c.neutralFg, c.neutralBg);

    final IconData trendIcon = isUp
        ? Icons.trending_up_rounded
        : isDown
            ? Icons.trending_down_rounded
            : Icons.trending_flat_rounded;

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: c.surfaceSub,
        borderRadius: BorderRadius.circular(c.isLight ? 18 : 14),
        border: c.cardBorder,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  color: chipBg,
                  shape: c.isLight ? BoxShape.circle : BoxShape.rectangle,
                  borderRadius: c.isLight ? null : BorderRadius.circular(8),
                ),
                child: Icon(trendIcon, size: 15, color: chipFg),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  trend.comparisonPeriod.toUpperCase(),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.eyebrow.copyWith(
                    color: c.textMuted,
                    height: 1.3,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),

          // Primary metric: the change
          Text(
            trend.formattedDelta,
            style: TextStyle(
              fontFamily: AppTypography.fontSans,
              fontSize: 20,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.5,
              color: c.title,
            ),
          ),
          const SizedBox(height: 3),

          // Previous -> latest · percent change
          Text(
            trend.formattedComparison,
            style: TextStyle(
              fontFamily: AppTypography.fontMono,
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: c.textSoft,
            ),
          ),

          // Overall change when there are 3 or more readings
          if (trend.formattedOverall != null) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: c.neutralBg,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                trend.formattedOverall!,
                style: TextStyle(
                  fontFamily: AppTypography.fontMono,
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  color: c.neutralFg,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
