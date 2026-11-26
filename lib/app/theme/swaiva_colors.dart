import 'package:flutter/material.dart';

/// Colour roles for both themes (D-038, Emerald palette D-052). Light is a
/// neutral grey ground with white cards and an emerald accent; dark is the
/// same layout on near-black with mint. Both themes share one layout: cards
/// are borderless with a soft shadow ([cardShadow]). Every text/background
/// pair is checked for WCAG AA contrast in
/// `test/unit/theme/contrast_test.dart`.
///
/// Read with `context.sw` (see [SwaivaColorsX]).
@immutable
class SwaivaColors extends ThemeExtension<SwaivaColors> {
  /// True for the light theme. Layout is the same in both themes; use this
  /// only for platform details such as the status bar icons.
  final bool isLight;

  // Grounds and surfaces
  final Color ground; // scaffold
  final Color deep; // wells: segmented-control track, code blocks
  final Color surface; // cards, settings groups, answer cards
  final Color surfaceSub; // chips, inner boxes on a card ("LAST UPDATED")
  final Color tile; // cards on the ground (same as surface)
  final Color sheet; // bottom sheets (cards inside them are outlined)
  final Color dock; // sticky bottom bars on full screens
  final Color field; // input fill
  final Color line; // borders: round header buttons, inputs, outlined cards
  final Color lineSoft; // row dividers inside a card
  final Color chipLine; // outlined pills ("View All", range filters)
  final Color fade; // the hairline fade under the header and inside cards

  // Text
  final Color title;
  final Color text;
  final Color textSoft;
  final Color textMuted;

  // Paper (rendered report pages): white in both themes
  final Color paper;
  final Color paperStrong;
  final Color paperBody;
  final Color paperMuted;
  final Color paperLine;
  final Color paperTint; // insight / icon fill on paper
  final Color paperAccent; // icons and links on paper

  // Primary / accent
  final Color primary; // primary buttons, selected chips, send
  final Color onPrimary;
  final List<Color> primaryGradient;
  final Color highlight; // "on" fill: selected option, active toggle
  final Color onHighlight;
  final Color highlightSoft; // selected option background, active nav square
  final Color link; // text buttons and links on ground/surface
  final Color focus;
  final Color accent; // emerald icons and chart strokes on cards

  // Icon chips (tinted square behind an icon)
  final Color iconChipBg;
  final Color iconChipFg;
  final Color iconChipVioletBg;
  final Color iconChipVioletFg;
  final Color iconChipGreenBg;
  final Color iconChipGreenFg;

  // Category tiles and chips (Home stat tiles, record types)
  final Color catBlueBg;
  final Color catBlueFg;
  final Color catPinkBg;
  final Color catPinkFg;
  final Color catVioletBg;
  final Color catVioletFg;

  // Family (paired phone): indigo
  final Color familyFg;
  final Color familyBg;
  final Color familyBorder;
  final Color familyDot; // unread dot on the bell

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

  // Status (flags)
  final Color highFg;
  final Color highBg;
  final Color highBorder;
  final Color lowFg;
  final Color lowBg;
  final Color reviewFg;
  final Color reviewBg;
  final Color okFg;
  final Color okBg;
  final Color infoFg;
  final Color infoBg;
  final Color infoBorder;
  final Color neutralFg;
  final Color neutralBg;

  // Status on paper (same in both themes)
  final Color paperHighFg;
  final Color paperLowFg;
  final Color paperReviewFg;
  final Color paperOkFg;
  final Color paperHighBg;
  final Color paperLowBg;
  final Color paperReviewBg;
  final Color paperOkBg;

  // Privacy path chips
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

  // Notices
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

  /// The soft two-layer shadow under every card and the nav bar.
  final List<BoxShadow> cardShadow;

  /// The deeper shadow under the add button.
  final List<BoxShadow> fabShadow;

  // Hero (onboarding, lock) background and glow
  final List<Color> heroGradient;
  final Color heroBorder;
  final Color heroGlow; // the radial glow in the top-right of Home
  final Color heroEm; // the highlighted word in a hero title
  final Color? heroEmUnderline; // marker underline behind the word, if any

  // Charts
  final Color chartLine;
  final Color chartFill;

  // Radii: one scale in both themes
  final double radiusHero;
  final double radiusCard; // cards
  final double radiusTile; // inner tiles, icon chips, menu rows
  final double radiusButton; // full-width buttons
  final double radiusSmall; // small buttons ("View Details")
  final double radiusSheet; // top corners of sheets, drawer edge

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
    required this.chipLine,
    required this.fade,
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
    required this.accent,
    required this.iconChipBg,
    required this.iconChipFg,
    required this.iconChipVioletBg,
    required this.iconChipVioletFg,
    required this.iconChipGreenBg,
    required this.iconChipGreenFg,
    required this.catBlueBg,
    required this.catBlueFg,
    required this.catPinkBg,
    required this.catPinkFg,
    required this.catVioletBg,
    required this.catVioletFg,
    required this.familyFg,
    required this.familyBg,
    required this.familyBorder,
    required this.familyDot,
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
    required this.highBorder,
    required this.lowFg,
    required this.lowBg,
    required this.reviewFg,
    required this.reviewBg,
    required this.okFg,
    required this.okBg,
    required this.infoFg,
    required this.infoBg,
    required this.infoBorder,
    required this.neutralFg,
    required this.neutralBg,
    required this.paperHighFg,
    required this.paperLowFg,
    required this.paperReviewFg,
    required this.paperOkFg,
    required this.paperHighBg,
    required this.paperLowBg,
    required this.paperReviewBg,
    required this.paperOkBg,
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
    required this.cardShadow,
    required this.fabShadow,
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
    required this.radiusSmall,
    required this.radiusSheet,
  });

  /// Emerald light: grey ground, white cards, ink text, emerald accent.
  static const light = SwaivaColors(
    isLight: true,
    ground: Color(0xFFF5F6FA),
    deep: Color(0xFFE9EBEF),
    surface: Color(0xFFFFFFFF),
    surfaceSub: Color(0xFFF1F2F4),
    tile: Color(0xFFFFFFFF),
    sheet: Color(0xFFF5F6FA),
    dock: Color(0xF5F5F6FA),
    field: Color(0xFFFFFFFF),
    line: Color(0xFFE4E6EB),
    lineSoft: Color(0xFFF0F1F4),
    chipLine: Color(0xFFDADCE1),
    fade: Color(0x4D80858F),
    title: Color(0xFF1C1C1E),
    text: Color(0xFF1C1C1E),
    textSoft: Color(0xFF4A4F57),
    textMuted: Color(
      0xFF676B72,
    ), // design #6B6F76, darkened for AA on tinted tiles
    paper: Color(0xFFFFFFFF),
    paperStrong: Color(0xFF1C1C1E),
    paperBody: Color(0xFF4A4F57),
    paperMuted: Color(0xFF6B6F76),
    paperLine: Color(0x14101828),
    paperTint: Color(0xFFE7F8F0),
    paperAccent: Color(0xFF047857),
    primary: Color(0xFF047857),
    onPrimary: Color(0xFFFFFFFF),
    primaryGradient: [Color(0xFF047857), Color(0xFF047857)],
    highlight: Color(0xFF047857),
    onHighlight: Color(0xFFFFFFFF),
    highlightSoft: Color(0xFFE7F8F0),
    link: Color(0xFF047857),
    focus: Color(0xFF047857),
    accent: Color(0xFF059669),
    iconChipBg: Color(0xFFE7F8F0),
    iconChipFg: Color(0xFF047857),
    iconChipVioletBg: Color(0xFFEEEAFD),
    iconChipVioletFg: Color(0xFF5B48B8),
    iconChipGreenBg: Color(0xFFE7F8F0),
    iconChipGreenFg: Color(0xFF047857),
    catBlueBg: Color(0xFFE3F2FD),
    catBlueFg: Color(0xFF2F86C8),
    catPinkBg: Color(0xFFFDE8EC),
    catPinkFg: Color(0xFFE0537A),
    catVioletBg: Color(0xFFEEEAFD),
    catVioletFg: Color(0xFF7C6BE0),
    familyFg: Color(0xFF3949AB),
    familyBg: Color(0xFFE8EAF9),
    familyBorder: Color(0xFFC5CAF0),
    familyDot: Color(0xFF4F5BD5),
    navBg: Color(0xFFFFFFFF),
    navBorder: Color(0x00000000),
    navFg: Color(0xFF6B6F76),
    navActiveFg: Color(0xFF047857),
    navActiveBg: Color(0xFFE7F8F0),
    fabBg: Color(0xFF047857),
    fabGradient: [Color(0xFF047857), Color(0xFF047857)],
    fabFg: Color(0xFFFFFFFF),
    toggleTrackOff: Color(0xFFDADCE1),
    toggleKnobOff: Color(0xFF6B6F76),
    toggleTrackOn: Color(0xFF047857),
    toggleKnobOn: Color(0xFFFFFFFF),
    highFg: Color(0xFFB42318),
    highBg: Color(0xFFFEECEA),
    highBorder: Color(0xFFF7C1BB),
    lowFg: Color(0xFF5B48B8),
    lowBg: Color(0xFFEFEBFF),
    reviewFg: Color(0xFF92400E),
    reviewBg: Color(0xFFFEF3C7),
    okFg: Color(0xFF047857),
    okBg: Color(0xFFE7F8F0),
    infoFg: Color(0xFF0369A1),
    infoBg: Color(0xFFE0F2FE),
    infoBorder: Color(0xFFBAE0F8),
    neutralFg: Color(0xFF3F4A5A),
    neutralBg: Color(0xFFEEF1F5),
    paperHighFg: Color(0xFFB42318),
    paperLowFg: Color(0xFF5B48B8),
    paperReviewFg: Color(0xFF92400E),
    paperOkFg: Color(0xFF047857),
    paperHighBg: Color(0xFFFEECEA),
    paperLowBg: Color(0xFFEFEBFF),
    paperReviewBg: Color(0xFFFEF3C7),
    paperOkBg: Color(0xFFE7F8F0),
    localFg: Color(0xFF047857),
    localBg: Color(0xFFE7F8F0),
    localBorder: Color(0xFFB7E8D2),
    cloudFg: Color(0xFF0369A1),
    cloudBg: Color(0xFFE0F2FE),
    cloudBorder: Color(0xFFBAE0F8),
    userBubble: Color(0xFF047857),
    onUserBubble: Color(0xFFFFFFFF),
    answerBg: Color(0xFFFFFFFF),
    answerBorder: Color(0x00000000),
    answerText: Color(0xFF1C1C1E),
    citeFg: Color(0xFF047857),
    citeBg: Color(0xFFE7F8F0),
    warnFg: Color(0xFF92400E),
    warnBg: Color(0xFFFEF3C7),
    warnBorder: Color(0xFFF5D58A),
    dangerFg: Color(0xFFB42318),
    dangerBg: Color(0xFFFEECEA),
    dangerBorder: Color(0xFFF7C1BB),
    scrim: Color(0x73101828),
    toastBg: Color(0xFF1C1C1E),
    toastFg: Color(0xFFF2F3F5),
    shadow: Color(0x1F101828),
    cardShadow: [
      BoxShadow(color: Color(0x0A101828), blurRadius: 2, offset: Offset(0, 1)),
      BoxShadow(color: Color(0x0F101828), blurRadius: 24, offset: Offset(0, 8)),
    ],
    fabShadow: [
      BoxShadow(
        color: Color(0x47047857),
        blurRadius: 24,
        offset: Offset(0, 10),
      ),
    ],
    heroGradient: [Color(0xFFFFFFFF), Color(0xFFFFFFFF), Color(0xFFF2FBF7)],
    heroBorder: Color(0x00000000),
    heroGlow: Color(0x2410B981),
    heroEm: Color(0xFF047857),
    heroEmUnderline: null,
    chartLine: Color(0xFF059669),
    chartFill: Color(0x2410B981),
    radiusHero: 12,
    radiusCard: 12,
    radiusTile: 10,
    radiusButton: 12,
    radiusSmall: 9,
    radiusSheet: 24,
  );

  /// Emerald dark: near-black ground, graphite cards, mint accent.
  static const dark = SwaivaColors(
    isLight: false,
    ground: Color(0xFF0F1115),
    deep: Color(0xFF22262D),
    surface: Color(0xFF1A1D23),
    surfaceSub: Color(0xFF262A31),
    tile: Color(0xFF1A1D23),
    sheet: Color(0xFF14171C),
    dock: Color(0xF50F1115),
    field: Color(0xFF1A1D23),
    line: Color(0xFF2C3038),
    lineSoft: Color(0xFF262A31),
    chipLine: Color(0xFF3A3F48),
    fade: Color(0x4D80858F),
    title: Color(0xFFF2F3F5),
    text: Color(0xFFF2F3F5),
    textSoft: Color(0xFFC3C7CE),
    textMuted: Color(0xFF9AA0A8),
    paper: Color(0xFFFFFFFF),
    paperStrong: Color(0xFF1C1C1E),
    paperBody: Color(0xFF4A4F57),
    paperMuted: Color(0xFF6B6F76),
    paperLine: Color(0x14101828),
    paperTint: Color(0xFFE7F8F0),
    paperAccent: Color(0xFF047857),
    primary: Color(0xFF34D399),
    onPrimary: Color(0xFF062E22),
    primaryGradient: [Color(0xFF34D399), Color(0xFF34D399)],
    highlight: Color(0xFF34D399),
    onHighlight: Color(0xFF062E22),
    highlightSoft: Color(0xFF0F2E24),
    link: Color(0xFF34D399),
    focus: Color(0xFF34D399),
    accent: Color(0xFF34D399),
    iconChipBg: Color(0xFF0F2E24),
    iconChipFg: Color(0xFF34D399),
    iconChipVioletBg: Color(0xFF241F40),
    iconChipVioletFg: Color(0xFFB9AAF5),
    iconChipGreenBg: Color(0xFF0F2E24),
    iconChipGreenFg: Color(0xFF34D399),
    catBlueBg: Color(0xFF13283A),
    catBlueFg: Color(0xFF3B9BE0),
    catPinkBg: Color(0xFF3A1C26),
    catPinkFg: Color(0xFFE0537A),
    catVioletBg: Color(0xFF241F40),
    catVioletFg: Color(0xFF7C6BE0),
    familyFg: Color(0xFFA5B0F5),
    familyBg: Color(0xFF1E2547),
    familyBorder: Color(0xFF36427A),
    familyDot: Color(0xFF6C78E8),
    navBg: Color(0xFF1A1D23),
    navBorder: Color(0x00000000),
    navFg: Color(0xFF8A9099),
    navActiveFg: Color(0xFF34D399),
    navActiveBg: Color(0xFF0F2E24),
    fabBg: Color(0xFF34D399),
    fabGradient: [Color(0xFF34D399), Color(0xFF34D399)],
    fabFg: Color(0xFF062E22),
    toggleTrackOff: Color(0xFF3A3F48),
    toggleKnobOff: Color(0xFF9AA0A8),
    toggleTrackOn: Color(0xFF34D399),
    toggleKnobOn: Color(0xFF062E22),
    highFg: Color(0xFFFF8A80),
    highBg: Color(0xFF3A1A18),
    highBorder: Color(0xFF6B2A24),
    lowFg: Color(0xFFB9AAF5),
    lowBg: Color(0xFF262040),
    reviewFg: Color(0xFFF5C451),
    reviewBg: Color(0xFF3A2F10),
    okFg: Color(0xFF34D399),
    okBg: Color(0xFF0F2E24),
    infoFg: Color(0xFF7CC4F2),
    infoBg: Color(0xFF0F2A3D),
    infoBorder: Color(0xFF1E4A66),
    neutralFg: Color(0xFFC3C7CE),
    neutralBg: Color(0xFF262A31),
    paperHighFg: Color(0xFFB42318),
    paperLowFg: Color(0xFF5B48B8),
    paperReviewFg: Color(0xFF92400E),
    paperOkFg: Color(0xFF047857),
    paperHighBg: Color(0xFFFEECEA),
    paperLowBg: Color(0xFFEFEBFF),
    paperReviewBg: Color(0xFFFEF3C7),
    paperOkBg: Color(0xFFE7F8F0),
    localFg: Color(0xFF34D399),
    localBg: Color(0xFF0F2E24),
    localBorder: Color(0xFF1E5A44),
    cloudFg: Color(0xFF7CC4F2),
    cloudBg: Color(0xFF0F2A3D),
    cloudBorder: Color(0xFF1E4A66),
    userBubble: Color(0xFF34D399),
    onUserBubble: Color(0xFF062E22),
    answerBg: Color(0xFF1A1D23),
    answerBorder: Color(0x00000000),
    answerText: Color(0xFFF2F3F5),
    citeFg: Color(0xFF34D399),
    citeBg: Color(0xFF0F2E24),
    warnFg: Color(0xFFF5C451),
    warnBg: Color(0xFF3A2F10),
    warnBorder: Color(0xFF6B5A1A),
    dangerFg: Color(0xFFFF8A80),
    dangerBg: Color(0xFF3A1A18),
    dangerBorder: Color(0xFF6B2A24),
    scrim: Color(0x99000000),
    toastBg: Color(0xFFF2F3F5),
    toastFg: Color(0xFF1C1C1E),
    shadow: Color(0x66000000),
    cardShadow: [
      BoxShadow(color: Color(0x4D000000), blurRadius: 2, offset: Offset(0, 1)),
      BoxShadow(color: Color(0x59000000), blurRadius: 24, offset: Offset(0, 8)),
    ],
    fabShadow: [
      BoxShadow(
        color: Color(0x66000000),
        blurRadius: 24,
        offset: Offset(0, 10),
      ),
    ],
    heroGradient: [Color(0xFF1A1D23), Color(0xFF1A1D23), Color(0xFF12241E)],
    heroBorder: Color(0x00000000),
    heroGlow: Color(0x1A34D399),
    heroEm: Color(0xFF34D399),
    heroEmUnderline: null,
    chartLine: Color(0xFF34D399),
    chartFill: Color(0x1A34D399),
    radiusHero: 12,
    radiusCard: 12,
    radiusTile: 10,
    radiusButton: 12,
    radiusSmall: 9,
    radiusSheet: 24,
  );

  /// Cards have no border in either theme; they sit on [cardShadow].
  BorderSide get cardSide => BorderSide.none;

  Border? get cardBorder => null;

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
      Theme.of(this).extension<SwaivaColors>() ?? SwaivaColors.light;
}
