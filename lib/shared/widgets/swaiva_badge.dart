import 'package:flutter/material.dart';

import '../../app/theme/app_typography.dart';
import '../../app/theme/swaiva_colors.dart';

enum BadgeType { high, low, review, normal, ok, blue, neutral }

/// `.badge`: 500 9.5px DM Mono, 3x6 padding, radius 7. Pass [onPaper] on
/// the light paper cards (darker text for contrast in the dark theme).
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
        return (onPaper ? c.paperHighFg : c.highFg, c.highBg);
      case BadgeType.low:
        return (onPaper ? c.paperLowFg : c.lowFg, c.lowBg);
      case BadgeType.review:
        return (onPaper ? c.paperReviewFg : c.reviewFg, c.reviewBg);
      case BadgeType.normal:
      case BadgeType.ok:
        return (onPaper ? c.paperOkFg : c.okFg, c.okBg);
      case BadgeType.blue:
        return (onPaper ? c.paperAccent : c.infoFg, c.infoBg);
      case BadgeType.neutral:
        return (onPaper ? c.paperBody : c.neutralFg, c.neutralBg);
    }
  }

  @override
  Widget build(BuildContext context) {
    final (fg, bg) = colorsOf(context.sw, type, onPaper: onPaper);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(7),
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
