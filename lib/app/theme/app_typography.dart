import 'package:flutter/material.dart';

import 'swaiva_colors.dart';

/// Type scale from the Emerald design (D-052): Swaiva Display (Space
/// Grotesk) for h1–h3 and section heads, Swaiva Sans (Google Sans Flex) for
/// everything else. Both are bundled in `assets/fonts/`. Styles here carry no
/// colour; take colours from `context.sw` (D-038) so both themes work.
class AppTypography {
  AppTypography._();

  static const String fontSans = 'Swaiva Sans';
  static const String fontDisplay = 'Swaiva Display';

  /// The design has no monospace face; numbers, codes and eyebrows use the
  /// sans with tabular figures. Kept as a name so older call sites compile.
  static const String fontMono = fontSans;

  static const List<FontFeature> tabular = [FontFeature.tabularFigures()];

  /// Small caps label ("LAST UPDATED :"): 500 11px, 0.04em, uppercase (11 is
  /// the floor). Use with `.copyWith(color: c.textSoft)`.
  static const TextStyle eyebrow = TextStyle(
    fontFamily: fontSans,
    fontSize: 11,
    fontWeight: FontWeight.w500,
    height: 1.2,
    letterSpacing: 0.44,
  );

  /// Section head (`h2` "YOUR RECORDS"): Display 15px 500, 0.03em. Pass the
  /// text upper-cased.
  static const TextStyle section = TextStyle(
    fontFamily: fontDisplay,
    fontSize: 15,
    fontWeight: FontWeight.w500,
    height: 1.3,
    letterSpacing: 0.45,
  );

  /// Wordmark `SWAIVA`: 700 17px, 0.08em.
  static const TextStyle wordmark = TextStyle(
    fontFamily: fontSans,
    fontSize: 17,
    fontWeight: FontWeight.w700,
    height: 1.2,
    letterSpacing: 1.36,
  );

  /// `h1` ("Health Memory"): Display 32px 500, -0.02em.
  static const TextStyle h1 = TextStyle(
    fontFamily: fontDisplay,
    fontSize: 32,
    fontWeight: FontWeight.w500,
    height: 1.15,
    letterSpacing: -0.64,
  );

  /// Lead line above an h1 ("Welcome back to your"): 18px 400.
  static const TextStyle lead = TextStyle(
    fontFamily: fontSans,
    fontSize: 18,
    fontWeight: FontWeight.w400,
    height: 1.3,
  );

  /// `h2` (screen titles in sub screens): Display 22px 600, -0.01em.
  static const TextStyle h2 = TextStyle(
    fontFamily: fontDisplay,
    fontSize: 22,
    fontWeight: FontWeight.w600,
    height: 1.25,
    letterSpacing: -0.22,
  );

  /// `h3` (profile card name, card headings): Display 18px 600, -0.01em.
  static const TextStyle h3 = TextStyle(
    fontFamily: fontDisplay,
    fontSize: 18,
    fontWeight: FontWeight.w600,
    height: 1.3,
    letterSpacing: -0.18,
  );

  /// Sheet title: Display 20px 600.
  static const TextStyle sheetTitle = TextStyle(
    fontFamily: fontDisplay,
    fontSize: 20,
    fontWeight: FontWeight.w600,
    height: 1.3,
    letterSpacing: -0.2,
  );

  /// Big value ("110 mg/dL"): 24px 600, -0.01em, tabular.
  static const TextStyle metricLarge = TextStyle(
    fontFamily: fontSans,
    fontSize: 24,
    fontWeight: FontWeight.w600,
    height: 1.2,
    letterSpacing: -0.24,
    fontFeatures: tabular,
  );

  /// Stat tile value ("03"): 18px 500, tabular.
  static const TextStyle metricTile = TextStyle(
    fontFamily: fontSans,
    fontSize: 18,
    fontWeight: FontWeight.w500,
    height: 1.25,
    fontFeatures: tabular,
  );

  static const TextStyle metricUnit = TextStyle(
    fontFamily: fontSans,
    fontSize: 13,
    fontWeight: FontWeight.w500,
  );

  /// Card / row title: 14px 600.
  static const TextStyle cardTitle = TextStyle(
    fontFamily: fontSans,
    fontSize: 14,
    fontWeight: FontWeight.w600,
    height: 1.3,
  );

  /// Card / row meta line: 12px, 16px line.
  static const TextStyle cardSub = TextStyle(
    fontFamily: fontSans,
    fontSize: 12,
    fontWeight: FontWeight.w400,
    height: 1.33,
  );

  /// Status pill ("1 high"): 600 11px.
  static const TextStyle badge = TextStyle(
    fontFamily: fontSans,
    fontSize: 11,
    fontWeight: FontWeight.w600,
    height: 1.2,
  );

  /// Chip text: 600 11px.
  static const TextStyle chip = TextStyle(
    fontFamily: fontSans,
    fontSize: 11,
    fontWeight: FontWeight.w600,
    height: 1.2,
  );

  /// Button label: 600 15px.
  static const TextStyle button = TextStyle(
    fontFamily: fontSans,
    fontSize: 15,
    fontWeight: FontWeight.w600,
    height: 1.2,
  );

  static const TextStyle bodyLarge = TextStyle(
    fontFamily: fontSans,
    fontSize: 16,
    fontWeight: FontWeight.w400,
    height: 1.5,
  );

  static const TextStyle bodyMedium = TextStyle(
    fontFamily: fontSans,
    fontSize: 14,
    fontWeight: FontWeight.w400,
    height: 1.45,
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
      fontFamily: fontDisplay,
      fontSize: 28,
      fontWeight: FontWeight.w600,
      letterSpacing: -0.28,
      color: c.title,
    ),
    headlineSmall: h2.copyWith(color: c.title),
    titleLarge: h2.copyWith(color: c.title),
    titleMedium: h3.copyWith(fontSize: 16, color: c.text),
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
      fontFamily: fontSans,
      fontSize: 11,
      fontWeight: FontWeight.w500,
      letterSpacing: 0.44,
      color: c.textMuted,
    ),
  );
}
