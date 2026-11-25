import 'package:flutter/material.dart';

import 'swaiva_colors.dart';

/// Type scale from the design: Manrope for UI and headings, DM Mono for
/// numbers, codes and eyebrows. Styles here carry no colour; take colours
/// from `context.sw` (D-038) so both themes work.
class AppTypography {
  AppTypography._();

  static const String fontSans = 'Manrope';
  static const String fontMono = 'DM Mono';

  /// `.eyebrow`: 500 11px DM Mono, 0.12em, uppercase (11 is the floor). Use with
  /// `.copyWith(color: c.textMuted)` (or `c.paperMuted` on paper).
  static const TextStyle eyebrow = TextStyle(
    fontFamily: fontMono,
    fontSize: 11,
    fontWeight: FontWeight.w500,
    height: 1.0,
    letterSpacing: 1.2,
  );

  /// `h1`: 32px, 1.05, -0.055em, 500.
  static const TextStyle h1 = TextStyle(
    fontFamily: fontSans,
    fontSize: 32,
    fontWeight: FontWeight.w500,
    height: 1.05,
    letterSpacing: -1.76,
  );

  /// `h2`: 20px, 1.2, -0.045em, 600.
  static const TextStyle h2 = TextStyle(
    fontFamily: fontSans,
    fontSize: 20,
    fontWeight: FontWeight.w600,
    height: 1.2,
    letterSpacing: -0.9,
  );

  /// Sheet title (`.sheet h3`): 20px, -0.03em, 600.
  static const TextStyle sheetTitle = TextStyle(
    fontFamily: fontSans,
    fontSize: 20,
    fontWeight: FontWeight.w600,
    height: 1.25,
    letterSpacing: -0.6,
  );

  /// `.metric strong`: 27px, -0.05em, 700.
  static const TextStyle metricLarge = TextStyle(
    fontFamily: fontSans,
    fontSize: 27,
    fontWeight: FontWeight.w700,
    letterSpacing: -1.35,
  );

  static const TextStyle metricUnit = TextStyle(
    fontFamily: fontSans,
    fontSize: 11,
    fontWeight: FontWeight.w500,
  );

  /// Card title (`.qa b`, `.scopy b`, `.opt b`): 14px 600.
  static const TextStyle cardTitle = TextStyle(
    fontFamily: fontSans,
    fontSize: 14,
    fontWeight: FontWeight.w600,
    height: 1.3,
  );

  /// Card subtitle (`.scopy small`): 12px, 1.4.
  static const TextStyle cardSub = TextStyle(
    fontFamily: fontSans,
    fontSize: 12,
    fontWeight: FontWeight.w400,
    height: 1.4,
  );

  /// Badge (`.badge`): 500 11px DM Mono, 0.04em.
  static const TextStyle badge = TextStyle(
    fontFamily: fontMono,
    fontSize: 11,
    fontWeight: FontWeight.w500,
    letterSpacing: 0.4,
  );

  /// Chip (`.chip`): 500 11px DM Mono.
  static const TextStyle chip = TextStyle(
    fontFamily: fontMono,
    fontSize: 11,
    fontWeight: FontWeight.w500,
  );

  static const TextStyle bodyLarge = TextStyle(
    fontFamily: fontSans,
    fontSize: 16,
    fontWeight: FontWeight.w400,
    height: 1.5,
    letterSpacing: -0.16,
  );

  static const TextStyle bodyMedium = TextStyle(
    fontFamily: fontSans,
    fontSize: 14,
    fontWeight: FontWeight.w400,
    height: 1.5,
  );

  static const TextStyle bodySmall = TextStyle(
    fontFamily: fontSans,
    fontSize: 12,
    fontWeight: FontWeight.w400,
    height: 1.4,
  );

  static TextTheme textTheme(SwaivaColors c) => TextTheme(
    displayLarge: h1.copyWith(color: c.title),
    displayMedium: TextStyle(
      fontFamily: fontSans,
      fontSize: 28,
      fontWeight: FontWeight.w600,
      letterSpacing: -1.4,
      color: c.title,
    ),
    titleLarge: h2.copyWith(color: c.title),
    titleMedium: TextStyle(
      fontFamily: fontSans,
      fontSize: 16,
      fontWeight: FontWeight.w600,
      color: c.text,
    ),
    titleSmall: cardTitle.copyWith(color: c.text),
    bodyLarge: bodyLarge.copyWith(color: c.text),
    bodyMedium: bodyMedium.copyWith(color: c.textSoft),
    bodySmall: bodySmall.copyWith(color: c.textMuted),
    labelLarge: TextStyle(
      fontFamily: fontSans,
      fontSize: 14,
      fontWeight: FontWeight.w600,
      color: c.text,
    ),
    labelMedium: TextStyle(
      fontFamily: fontSans,
      fontSize: 12,
      fontWeight: FontWeight.w500,
      height: 1.33,
      color: c.textMuted,
    ),
    labelSmall: TextStyle(
      fontFamily: fontMono,
      fontSize: 11,
      fontWeight: FontWeight.w500,
      letterSpacing: 0.8,
      color: c.textMuted,
    ),
  );
}
