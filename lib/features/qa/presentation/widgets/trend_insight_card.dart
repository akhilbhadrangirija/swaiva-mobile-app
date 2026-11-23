import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_typography.dart';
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
    final isUp = trend.isIncrease;
    final isDown = trend.isDecrease;

    // Subtle accent styling based on direction (restrained, clinical)
    final Color tintColor = isUp
        ? const Color(0xFF9A3F10)
        : isDown
            ? const Color(0xFF4A3AA8)
            : const Color(0xFF334E68);

    final IconData trendIcon = isUp
        ? Icons.trending_up_rounded
        : isDown
            ? Icons.trending_down_rounded
            : Icons.trending_flat_rounded;

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0x0D0284C7),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: const Color(0x260284C7),
          width: 1.0,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header: Comparison Period Title
          Row(
            children: [
              Icon(
                trendIcon,
                size: 15,
                color: tintColor,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  trend.comparisonPeriod.toUpperCase(),
                  style: const TextStyle(
                    fontFamily: AppTypography.fontMono,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.5,
                    color: Color(0xFF0C4A6E),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),

          // Primary Metric: Large Delta
          Text(
            trend.formattedDelta,
            style: const TextStyle(
              fontFamily: AppTypography.fontSans,
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: AppColors.paperStrong,
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 3),

          // Secondary Metric: Previous → Latest · Percent Change
          Text(
            trend.formattedComparison,
            style: const TextStyle(
              fontFamily: AppTypography.fontMono,
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: Color(0xFF334E68),
            ),
          ),

          // Overall Context (if >= 3 readings) to distinguish latest vs overall change
          if (trend.formattedOverall != null) ...[
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: const Color(0x0F1F3447),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: const Color(0x1F1F3447),
                  width: 0.8,
                ),
              ),
              child: Text(
                trend.formattedOverall!,
                style: const TextStyle(
                  fontFamily: AppTypography.fontMono,
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF334E68),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
