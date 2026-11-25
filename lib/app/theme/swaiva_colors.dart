import 'package:flutter/material.dart';

/// Colour roles for both themes (D-038). Dark keeps the Cosmic Slate values
/// the app always had; light is the same slate-blue family on a cool light
/// ground, laid out like the design's light mode (borderless filled cards,
/// a dark pill nav). Every text/background pair is checked for WCAG AA
/// contrast in `test/unit/theme/contrast_test.dart`.
///
/// Read with `context.sw` (see [SwaivaColorsX]).
@immutable
class SwaivaColors extends ThemeExtension<SwaivaColors> {
  /// True for the light theme. Only used where the two themes differ in
  /// layout, not colour (borders vs. filled cards). The nav and add button
  /// share one layout in both themes.
  final bool isLight;

  // Grounds and surfaces
  final Color ground; // scaffold
  final Color deep; // darkest wells (code blocks, inputs on dark)
  final Color surface; // settings groups, answer cards, phone card
  final Color surfaceSub; // chips, insight rows, inner boxes on surface
  final Color tile; // quick-action tiles, list cards on ground
  final Color sheet; // bottom sheets
  final Color dock; // sticky bottom bars on full screens
  final Color field; // input fill
  final Color line; // borders
  final Color lineSoft; // row dividers

  // Text on ground / surface
  final Color title;
  final Color text;
  final Color textSoft;
  final Color textMuted;

  // The light "paper" cards (health story, trends, timeline preview)
  final Color paper;
  final Color paperStrong;
  final Color paperBody;
  final Color paperMuted;
  final Color paperLine;
  final Color paperTint; // insight / icon fill on paper
  final Color paperAccent; // icons and links on paper

  // Actions
  final Color primary; // primary buttons, selected chips, send
  final Color onPrimary;
  final List<Color> primaryGradient;
  final Color highlight; // "on" fill: selected option, active toggle (light)
  final Color onHighlight;
  final Color highlightSoft; // selected option background
  final Color link; // text buttons and links on ground/surface
  final Color focus;

  // Icon chips (square on dark, white circles on light)
  final Color iconChipBg;
  final Color iconChipFg;
  final Color iconChipVioletBg;
  final Color iconChipVioletFg;
  final Color iconChipGreenBg;
  final Color iconChipGreenFg;

  // Navigation
  final Color navBg;
  final Color navBorder;
  final Color navFg;
  final Color navActiveFg;
  final Color navActiveBg;
  final Color fabBg;
  final List<Color> fabGradient;
  final Color fabFg;

  // Toggles
  final Color toggleTrackOff;
  final Color toggleKnobOff;
  final Color toggleTrackOn;
  final Color toggleKnobOn;

  // Status (badges): foreground + tinted background
  final Color highFg;
  final Color highBg;
  final Color lowFg;
  final Color lowBg;
  final Color reviewFg;
  final Color reviewBg;
  final Color okFg;
  final Color okBg;
  final Color infoFg;
  final Color infoBg;
  final Color neutralFg;
  final Color neutralBg;

  // Status on paper cards
  final Color paperHighFg;
  final Color paperLowFg;
  final Color paperReviewFg;
  final Color paperOkFg;

  // Data paths (where a record or answer went)
  final Color localFg;
  final Color localBg;
  final Color localBorder;
  final Color cloudFg;
  final Color cloudBg;
  final Color cloudBorder;

  // Ask
  final Color userBubble;
  final Color onUserBubble;
  final Color answerBg;
  final Color answerBorder;
  final Color answerText;
  final Color citeFg;
  final Color citeBg;

  // Warnings
  final Color warnFg;
  final Color warnBg;
  final Color warnBorder;
  final Color dangerFg;
  final Color dangerBg;
  final Color dangerBorder;

  // Overlays
  final Color scrim;
  final Color toastBg;
  final Color toastFg;
  final Color shadow;

  // Hero (home) gradient and glow
  final List<Color> heroGradient;
  final Color heroBorder;
  final Color heroGlow;
  final Color heroEm; // the highlighted word in the hero title
  final Color? heroEmUnderline; // light: marker underline behind the word

  // Charts
  final Color chartLine;
  final Color chartFill;

  // Radii (light uses rounder, borderless cards)
  final double radiusHero;
  final double radiusCard;
  final double radiusTile;
  final double radiusButton;
  final double radiusSheet;

  const SwaivaColors({
    required this.isLight,
    required this.ground,
    required this.deep,
    required this.surface,
    required this.surfaceSub,
    required this.tile,
    required this.sheet,
    required this.dock,
    required this.field,
    required this.line,
    required this.lineSoft,
    required this.title,
    required this.text,
    required this.textSoft,
    required this.textMuted,
    required this.paper,
    required this.paperStrong,
    required this.paperBody,
    required this.paperMuted,
    required this.paperLine,
    required this.paperTint,
    required this.paperAccent,
    required this.primary,
    required this.onPrimary,
    required this.primaryGradient,
    required this.highlight,
    required this.onHighlight,
    required this.highlightSoft,
    required this.link,
    required this.focus,
    required this.iconChipBg,
    required this.iconChipFg,
    required this.iconChipVioletBg,
    required this.iconChipVioletFg,
    required this.iconChipGreenBg,
    required this.iconChipGreenFg,
    required this.navBg,
    required this.navBorder,
    required this.navFg,
    required this.navActiveFg,
    required this.navActiveBg,
    required this.fabBg,
    required this.fabGradient,
    required this.fabFg,
    required this.toggleTrackOff,
    required this.toggleKnobOff,
    required this.toggleTrackOn,
    required this.toggleKnobOn,
    required this.highFg,
    required this.highBg,
    required this.lowFg,
    required this.lowBg,
    required this.reviewFg,
    required this.reviewBg,
    required this.okFg,
    required this.okBg,
    required this.infoFg,
    required this.infoBg,
    required this.neutralFg,
    required this.neutralBg,
    required this.paperHighFg,
    required this.paperLowFg,
    required this.paperReviewFg,
    required this.paperOkFg,
    required this.localFg,
    required this.localBg,
    required this.localBorder,
    required this.cloudFg,
    required this.cloudBg,
    required this.cloudBorder,
    required this.userBubble,
    required this.onUserBubble,
    required this.answerBg,
    required this.answerBorder,
    required this.answerText,
    required this.citeFg,
    required this.citeBg,
    required this.warnFg,
    required this.warnBg,
    required this.warnBorder,
    required this.dangerFg,
    required this.dangerBg,
    required this.dangerBorder,
    required this.scrim,
    required this.toastBg,
    required this.toastFg,
    required this.shadow,
    required this.heroGradient,
    required this.heroBorder,
    required this.heroGlow,
    required this.heroEm,
    required this.heroEmUnderline,
    required this.chartLine,
    required this.chartFill,
    required this.radiusHero,
    required this.radiusCard,
    required this.radiusTile,
    required this.radiusButton,
    required this.radiusSheet,
  });

  /// Cosmic Slate: the app's existing dark palette.
  static const dark = SwaivaColors(
    isLight: false,
    ground: Color(0xFF0B0E12),
    deep: Color(0xFF070A0E),
    surface: Color(0xFF131B25),
    surfaceSub: Color(0x0AFFFFFF),
    tile: Color(0x09FFFFFF),
    sheet: Color(0xFF10171F),
    dock: Color(0xF50B0E12),
    field: Color(0x0DFFFFFF),
    line: Color(0x1FCADDEF),
    lineSoft: Color(0x14CADDEF),
    title: Color(0xFFEEF7FF),
    text: Color(0xFFDCE7EF),
    textSoft: Color(0xFF9DB5C8),
    textMuted: Color(0xFF8296A7),
    paper: Color(0xFFEDF3F8),
    paperStrong: Color(0xFF1F3447),
    paperBody: Color(0xFF4D6579),
    paperMuted: Color(0xFF536B7F),
    paperLine: Color(0x171F3447),
    paperTint: Color(0x2E6FB1FF),
    paperAccent: Color(0xFF155E9F),
    primary: Color(0xFFB4D7FF),
    onPrimary: Color(0xFF0B0E12),
    primaryGradient: [Color(0xFFB4D7FF), Color(0xFF8FB9F5)],
    highlight: Color(0xFFB4D7FF),
    onHighlight: Color(0xFF0B0E12),
    highlightSoft: Color(0x14B4D7FF),
    link: Color(0xFF6FB1FF),
    focus: Color(0xFF6FB1FF),
    iconChipBg: Color(0x2E6FB1FF),
    iconChipFg: Color(0xFFB4D7FF),
    iconChipVioletBg: Color(0x33B6A2FF),
    iconChipVioletFg: Color(0xFFD8CCFF),
    iconChipGreenBg: Color(0x333D9A7A),
    iconChipGreenFg: Color(0xFF8FE0BD),
    navBg: Color(0xEB0F1821),
    navBorder: Color(0x2BCADDEF),
    navFg: Color(0xFF8296A7),
    navActiveFg: Color(0xFFB4D7FF),
    navActiveBg: Color(0x266FB1FF),
    fabBg: Color(0xFFB4D7FF),
    fabGradient: [Color(0xFFB4D7FF), Color(0xFF8FB9F5)],
    fabFg: Color(0xFF0B0E12),
    toggleTrackOff: Color(0xFF2A3846),
    toggleKnobOff: Color(0xFFC7D4DF),
    toggleTrackOn: Color(0xFF3479B9),
    toggleKnobOn: Color(0xFFFFFFFF),
    highFg: Color(0xFFE08A57),
    highBg: Color(0x26D9773F),
    lowFg: Color(0xFFA297F5),
    lowBg: Color(0x298B7CF0),
    reviewFg: Color(0xFFE2B53A),
    reviewBg: Color(0x29D3A21C),
    okFg: Color(0xFF56B893),
    okBg: Color(0x243D9A7A),
    infoFg: Color(0xFF6FB1FF),
    infoBg: Color(0x266FB1FF),
    neutralFg: Color(0xFF9FB2C2),
    neutralBg: Color(0x1F8CA0B1),
    paperHighFg: Color(0xFF93451B),
    paperLowFg: Color(0xFF5B4BC4),
    paperReviewFg: Color(0xFF715706),
    paperOkFg: Color(0xFF1F6B52),
    localFg: Color(0xFF8FE0BD),
    localBg: Color(0x1A3D9A7A),
    localBorder: Color(0x593D9A7A),
    cloudFg: Color(0xFFD8CCFF),
    cloudBg: Color(0x1AB6A2FF),
    cloudBorder: Color(0x4DB6A2FF),
    userBubble: Color(0xFF1D4ED8),
    onUserBubble: Color(0xFFFFFFFF),
    answerBg: Color(0xFF131B25),
    answerBorder: Color(0x2E6FB1FF),
    answerText: Color(0xFFDBE6EE),
    citeFg: Color(0xFF9FCBFF),
    citeBg: Color(0x246FB1FF),
    warnFg: Color(0xFFEFCF73),
    warnBg: Color(0x1FD3A21C),
    warnBorder: Color(0x4DD3A21C),
    dangerFg: Color(0xFFFFB0A0),
    dangerBg: Color(0x24D95A3F),
    dangerBorder: Color(0x66FF8C6E),
    scrim: Color(0x99030609),
    toastBg: Color(0xFFE9F2FA),
    toastFg: Color(0xFF1F3447),
    shadow: Color(0x73000000),
    heroGradient: [Color(0xFF101923), Color(0xFF0D1721), Color(0xFF10233A)],
    heroBorder: Color(0x218FC5FF),
    heroGlow: Color(0x336FB1FF),
    heroEm: Color(0xFF89C6FF),
    heroEmUnderline: null,
    chartLine: Color(0xFF3479B9),
    chartFill: Color(0x406FB1FF),
    radiusHero: 30,
    radiusCard: 26,
    radiusTile: 20,
    radiusButton: 15,
    radiusSheet: 28,
  );

  /// Light: the same slate-blue family on a cool light ground. Ink takes the
  /// design's black, pastel blue takes its "on" accent.
  static const light = SwaivaColors(
    isLight: true,
    ground: Color(0xFFE3E9EF),
    deep: Color(0xFFDDE4EB),
    surface: Color(0xFFFBFCFD),
    surfaceSub: Color(0xFFEEF2F6),
    tile: Color(0xFFEBF0F4),
    sheet: Color(0xFFF2F5F8),
    dock: Color(0xF5E3E9EF),
    field: Color(0xFFFBFCFD),
    line: Color(0x1A0B0E12),
    lineSoft: Color(0x120B0E12),
    title: Color(0xFF0B0E12),
    text: Color(0xFF0B0E12),
    textSoft: Color(0xFF3E4E5C),
    textMuted: Color(0xFF56677A),
    paper: Color(0xFFFBFCFD),
    paperStrong: Color(0xFF0B0E12),
    paperBody: Color(0xFF3E4E5C),
    paperMuted: Color(0xFF56677A),
    paperLine: Color(0x120B0E12),
    paperTint: Color(0xFFEEF2F6),
    paperAccent: Color(0xFF155E9F),
    primary: Color(0xFF0B0E12),
    onPrimary: Color(0xFFF2F5F8),
    primaryGradient: [Color(0xFF0B0E12), Color(0xFF0B0E12)],
    highlight: Color(0xFFB4D7FF),
    onHighlight: Color(0xFF0B0E12),
    highlightSoft: Color(0xFFDCEBFF),
    link: Color(0xFF155E9F),
    focus: Color(0xFF155E9F),
    iconChipBg: Color(0xFFFFFFFF),
    iconChipFg: Color(0xFF0B0E12),
    iconChipVioletBg: Color(0xFFFFFFFF),
    iconChipVioletFg: Color(0xFF0B0E12),
    iconChipGreenBg: Color(0xFFFFFFFF),
    iconChipGreenFg: Color(0xFF0B0E12),
    navBg: Color(0xFF0B0E12),
    navBorder: Color(0x00000000),
    navFg: Color(0xFF9AA9B6),
    navActiveFg: Color(0xFF0B0E12),
    navActiveBg: Color(0xFFFBFCFD),
    fabBg: Color(0xFF0B0E12),
    fabGradient: [Color(0xFF0B0E12), Color(0xFF0B0E12)],
    fabFg: Color(0xFFB4D7FF),
    toggleTrackOff: Color(0xFFDDE4EB),
    toggleKnobOff: Color(0xFF66778A),
    toggleTrackOn: Color(0xFFB4D7FF),
    toggleKnobOn: Color(0xFF0B0E12),
    highFg: Color(0xFF9A4314),
    highBg: Color(0xFFF6DCCB),
    lowFg: Color(0xFF4D3FA0),
    lowBg: Color(0xFFE6E1F6),
    reviewFg: Color(0xFF6E5200),
    reviewBg: Color(0xFFF5E6B3),
    okFg: Color(0xFF1F6B52),
    okBg: Color(0xFFD6EFE5),
    infoFg: Color(0xFF0B0E12),
    infoBg: Color(0xFFDCEBFF),
    neutralFg: Color(0xFF3E4E5C),
    neutralBg: Color(0xFFEBF0F4),
    paperHighFg: Color(0xFF9A4314),
    paperLowFg: Color(0xFF4D3FA0),
    paperReviewFg: Color(0xFF6E5200),
    paperOkFg: Color(0xFF1F6B52),
    localFg: Color(0xFF1F6B52),
    localBg: Color(0xFFD6EFE5),
    localBorder: Color(0x00000000),
    cloudFg: Color(0xFF4D3FA0),
    cloudBg: Color(0xFFEBE6F7),
    cloudBorder: Color(0x00000000),
    userBubble: Color(0xFF0B0E12),
    onUserBubble: Color(0xFFF2F5F8),
    answerBg: Color(0xFFFBFCFD),
    answerBorder: Color(0x00000000),
    answerText: Color(0xFF0B0E12),
    citeFg: Color(0xFF155E9F),
    citeBg: Color(0xFFDCEBFF),
    warnFg: Color(0xFF6E5200),
    warnBg: Color(0xFFF5E6B3),
    warnBorder: Color(0x00000000),
    dangerFg: Color(0xFFA8361C),
    dangerBg: Color(0xFFF8E1DA),
    dangerBorder: Color(0x00000000),
    scrim: Color(0x4D0B0E12),
    toastBg: Color(0xFF0B0E12),
    toastFg: Color(0xFFF2F5F8),
    shadow: Color(0x330B0E12),
    heroGradient: [Color(0xFFFBFCFD), Color(0xFFFBFCFD), Color(0xFFF4F8FC)],
    heroBorder: Color(0x00000000),
    heroGlow: Color(0xB3B4D7FF),
    heroEm: Color(0xFF0B0E12),
    heroEmUnderline: Color(0xFFB4D7FF),
    chartLine: Color(0xFF155E9F),
    chartFill: Color(0x40B4D7FF),
    radiusHero: 32,
    radiusCard: 28,
    radiusTile: 28,
    radiusButton: 22,
    radiusSheet: 32,
  );

  /// Border for cards and tiles: a hairline on dark, none on light.
  BorderSide get cardSide =>
      isLight ? BorderSide.none : BorderSide(color: line);

  Border? get cardBorder => isLight ? null : Border.all(color: line);

  @override
  SwaivaColors copyWith() => this;

  @override
  SwaivaColors lerp(ThemeExtension<SwaivaColors>? other, double t) {
    if (other is! SwaivaColors) return this;
    return t < 0.5 ? this : other;
  }
}

extension SwaivaColorsX on BuildContext {
  /// The current theme's colour roles.
  SwaivaColors get sw =>
      Theme.of(this).extension<SwaivaColors>() ?? SwaivaColors.dark;
}
