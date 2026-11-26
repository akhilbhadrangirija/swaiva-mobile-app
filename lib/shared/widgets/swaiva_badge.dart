import 'package:flutter/material.dart';

import '../../app/theme/app_typography.dart';
import '../../app/theme/swaiva_colors.dart';

enum BadgeType { high, low, review, normal, ok, blue, neutral }

/// Status pill ("1 high", "Visit"): 600 11px, 3x9 padding, round. Pass
/// [onPaper] on report pages (white in both themes).
class SwaivaBadge extends StatelessWidget {
  final String text;
  final BadgeType type;
  final Widget? icon;
  final bool onPaper;

  const SwaivaBadge({
    super.key,
    required this.text,
    this.type = BadgeType.neutral,
    this.icon,
    this.onPaper = false,
  });

  /// Foreground and background for [type] in the current theme.
  static (Color, Color) colorsOf(
    SwaivaColors c,
    BadgeType type, {
    bool onPaper = false,
  }) {
    switch (type) {
      case BadgeType.high:
        return onPaper ? (c.paperHighFg, c.paperHighBg) : (c.highFg, c.highBg);
      case BadgeType.low:
        return onPaper ? (c.paperLowFg, c.paperLowBg) : (c.lowFg, c.lowBg);
      case BadgeType.review:
        return onPaper
            ? (c.paperReviewFg, c.paperReviewBg)
            : (c.reviewFg, c.reviewBg);
      case BadgeType.normal:
      case BadgeType.ok:
        return onPaper ? (c.paperOkFg, c.paperOkBg) : (c.okFg, c.okBg);
      case BadgeType.blue:
        return onPaper ? (c.paperAccent, c.paperTint) : (c.infoFg, c.infoBg);
      case BadgeType.neutral:
        return onPaper
            ? (c.paperBody, c.paperLine)
            : (c.neutralFg, c.neutralBg);
    }
  }

  @override
  Widget build(BuildContext context) {
    final (fg, bg) = colorsOf(context.sw, type, onPaper: onPaper);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            IconTheme(
              data: IconThemeData(color: fg, size: 11),
              child: icon!,
            ),
            const SizedBox(width: 3),
          ],
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.badge.copyWith(color: fg),
            ),
          ),
        ],
      ),
    );
  }
}
