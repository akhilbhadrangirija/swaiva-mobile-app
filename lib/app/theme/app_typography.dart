import 'package:flutter/material.dart';

import 'app_colors.dart';

/// Typography hierarchy matching the Swaiva HTML design specifications.
/// Uses Manrope metrics for UI & headings, and DM Mono for numbers, codes, and eyebrows.
class AppTypography {
  AppTypography._();

  static const String fontSans = 'Manrope';
  static const String fontMono = 'DM Mono';

  // Eyebrow / Monospace labels (HTML: .eyebrow { font: 500 9px/1 "DM Mono"; letter-spacing: 0.12em; })
  static const TextStyle eyebrow = TextStyle(
    fontFamily: fontMono,
    fontSize: 9,
    fontWeight: FontWeight.w500,
    letterSpacing: 1.08,
    color: AppColors.muted,
  );

  static const TextStyle eyebrowDark = TextStyle(
    fontFamily: fontMono,
    fontSize: 9,
    fontWeight: FontWeight.w500,
    letterSpacing: 1.08,
    color: Color(0xFF60798D),
  );

  // Large display heading (HTML: h1 { font-size: 35px; line-height: 1.04; letter-spacing: -0.06em; font-weight: 500; })
  static const TextStyle h1 = TextStyle(
    fontFamily: fontSans,
    fontSize: 35,
    fontWeight: FontWeight.w500,
    height: 1.04,
    letterSpacing: -2.1,
    color: Color(0xFFEEF7FF),
  );

  // Section heading (HTML: h2 { font-size: 20px; line-height: 1.2; letter-spacing: -0.045em; font-weight: 600; })
  static const TextStyle h2 = TextStyle(
    fontFamily: fontSans,
    fontSize: 20,
    fontWeight: FontWeight.w600,
    height: 1.2,
    letterSpacing: -0.9,
    color: AppColors.paperStrong,
  );

  // Metric Display (HTML: strong { font-size: 27px; letter-spacing: -0.05em; })
  static const TextStyle metricLarge = TextStyle(
    fontFamily: fontSans,
    fontSize: 27,
    fontWeight: FontWeight.w700,
    letterSpacing: -1.35,
    color: AppColors.paperStrong,
  );

  static const TextStyle metricUnit = TextStyle(
    fontFamily: fontSans,
    fontSize: 9,
    fontWeight: FontWeight.w500,
    color: Color(0xFF687D8E),
  );

  // Body Text styles matching Stitch design tokens
  // body-lg: 16px / 24px line-height (-0.01em tracking)
  static const TextStyle bodyLarge = TextStyle(
    fontFamily: fontSans,
    fontSize: 16,
    fontWeight: FontWeight.w400,
    height: 1.5,
    letterSpacing: -0.16,
    color: AppColors.bright,
  );

  // body-md: 14px / 20px line-height (0em tracking)
  static const TextStyle bodyMedium = TextStyle(
    fontFamily: fontSans,
    fontSize: 14,
    fontWeight: FontWeight.w400,
    height: 1.43,
    letterSpacing: 0.0,
    color: AppColors.softText,
  );

  // body-sm: 12px / 16px line-height (0.01em tracking)
  static const TextStyle bodySmall = TextStyle(
    fontFamily: fontSans,
    fontSize: 12,
    fontWeight: FontWeight.w400,
    height: 1.33,
    letterSpacing: 0.12,
    color: AppColors.muted,
  );

  // Paper card body text styles matching Stitch design tokens
  static const TextStyle bodyMediumPaper = TextStyle(
    fontFamily: fontSans,
    fontSize: 14,
    fontWeight: FontWeight.w400,
    height: 1.43,
    letterSpacing: 0.0,
    color: AppColors.paperBody,
  );

  static const TextStyle bodySmallPaper = TextStyle(
    fontFamily: fontSans,
    fontSize: 12,
    fontWeight: FontWeight.w400,
    height: 1.33,
    letterSpacing: 0.12,
    color: AppColors.paperBody,
  );

  // Aliases directly matching Stitch token names
  static const TextStyle bodyLg = bodyLarge;
  static const TextStyle bodyMd = bodyMedium;
  static const TextStyle bodySm = bodySmall;

  // Default Dark Text Theme
  static const TextTheme darkTextTheme = TextTheme(
    displayLarge: TextStyle(
      fontFamily: fontSans,
      fontSize: 35,
      fontWeight: FontWeight.w500,
      letterSpacing: -2.1,
      color: Color(0xFFEEF7FF),
    ),
    displayMedium: TextStyle(
      fontFamily: fontSans,
      fontSize: 28,
      fontWeight: FontWeight.w600,
      letterSpacing: -1.4,
      color: AppColors.bright,
    ),
    titleLarge: TextStyle(
      fontFamily: fontSans,
      fontSize: 20,
      fontWeight: FontWeight.w600,
      letterSpacing: -0.9,
      color: AppColors.bright,
    ),
    titleMedium: TextStyle(
      fontFamily: fontSans,
      fontSize: 16,
      fontWeight: FontWeight.w600,
      color: AppColors.bright,
    ),
    titleSmall: TextStyle(
      fontFamily: fontSans,
      fontSize: 14,
      fontWeight: FontWeight.w600,
      color: AppColors.muted,
    ),
    bodyLarge: TextStyle(
      fontFamily: fontSans,
      fontSize: 16,
      fontWeight: FontWeight.w400,
      height: 1.5,
      letterSpacing: -0.16,
      color: AppColors.bright,
    ),
    bodyMedium: TextStyle(
      fontFamily: fontSans,
      fontSize: 14,
      fontWeight: FontWeight.w400,
      height: 1.43,
      letterSpacing: 0.0,
      color: AppColors.softText,
    ),
    bodySmall: TextStyle(
      fontFamily: fontSans,
      fontSize: 12,
      fontWeight: FontWeight.w400,
      height: 1.33,
      letterSpacing: 0.12,
      color: AppColors.muted,
    ),
    labelMedium: TextStyle(
      fontFamily: fontSans,
      fontSize: 12,
      fontWeight: FontWeight.w500,
      height: 1.33,
      letterSpacing: 0.48,
      color: AppColors.muted,
    ),
    labelSmall: TextStyle(
      fontFamily: fontMono,
      fontSize: 10,
      fontWeight: FontWeight.w600,
      letterSpacing: 0.8,
      color: AppColors.muted,
    ),
  );

  // Backward compatibility alias
  static const TextTheme lightTextTheme = darkTextTheme;
}
