import 'package:flutter/material.dart';

import '../../../../app/theme/app_typography.dart';
import '../../../../app/theme/swaiva_colors.dart';
import '../../domain/models/structured_health_response.dart';

/// Inline delta chip with the deterministic comparison next to it.
class TrendInsightCard extends StatelessWidget {
  final TrendInsightModel trend;

  const TrendInsightCard({super.key, required this.trend});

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

    // One inline row: direction chip with the change, then the comparison.
    return Semantics(
      label: trend.comparisonPeriod,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: chipBg,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(trendIcon, size: 15, color: chipFg),
                  const SizedBox(width: 4),
                  Text(
                    trend.formattedDelta,
                    style: TextStyle(
                      fontFamily: AppTypography.fontSans,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: chipFg,
                    ),
                  ),
                ],
              ),
            ),
            Text(
              trend.formattedComparison,
              style: TextStyle(
                fontFamily: AppTypography.fontMono,
                fontSize: 11.5,
                color: c.textSoft,
              ),
            ),
            if (trend.formattedOverall != null)
              Text(
                trend.formattedOverall!,
                style: TextStyle(
                  fontFamily: AppTypography.fontMono,
                  fontSize: 11,
                  color: c.textMuted,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
