import 'package:flutter/material.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_typography.dart';

enum BadgeType { high, low, review, normal, ok, blue, neutral }

/// Reusable badge matching the HTML reference:
/// `.badge { font: 500 7.5px "DM Mono"; letter-spacing: 0.04em; border-radius: 7px; padding: 3px 6px; }`
class SwaivaBadge extends StatelessWidget {
  final String text;
  final BadgeType type;
  final Widget? icon;

  const SwaivaBadge({
    super.key,
    required this.text,
    this.type = BadgeType.neutral,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    Color textColor;
    Color bgColor;

    switch (type) {
      case BadgeType.high:
        textColor = AppColors.high;
        bgColor = const Color(0x26D9773F); // rgba(217, 119, 63, 0.15)
        break;
      case BadgeType.low:
        textColor = AppColors.low;
        bgColor = const Color(0x298B7CF0); // rgba(139, 124, 240, 0.16)
        break;
      case BadgeType.review:
        textColor = AppColors.review;
        bgColor = const Color(0x29D3A21C); // rgba(211, 162, 28, 0.16)
        break;
      case BadgeType.normal:
      case BadgeType.ok:
        textColor = AppColors.ok;
        bgColor = const Color(0x243D9A7A); // rgba(61, 154, 122, 0.14)
        break;
      case BadgeType.blue:
        textColor = AppColors.accent;
        bgColor = const Color(0x2E6FB1FF); // rgba(111, 177, 255, 0.18)
        break;
      case BadgeType.neutral:
        textColor = const Color(0xFF8CA0B1);
        bgColor = const Color(0x1F8CA0B1); // rgba(140, 160, 177, 0.12)
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(7),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (icon != null) ...[icon!, const SizedBox(width: 3)],
          Text(
            text,
            style: const TextStyle(
              fontFamily: AppTypography.fontMono,
              fontSize: 10,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.35,
            ).copyWith(color: textColor),
          ),
        ],
      ),
    );
  }
}
