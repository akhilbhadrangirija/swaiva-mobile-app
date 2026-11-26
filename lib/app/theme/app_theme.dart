import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_typography.dart';
import 'swaiva_colors.dart';

/// Material 3 themes built from [SwaivaColors] (D-038, Emerald D-052): one
/// layout in both themes, only the colours differ.
class AppTheme {
  AppTheme._();

  static ThemeData get darkTheme => build(SwaivaColors.dark);
  static ThemeData get lightTheme => build(SwaivaColors.light);

  static ThemeData build(SwaivaColors c) {
    final brightness = c.isLight ? Brightness.light : Brightness.dark;
    final colorScheme = ColorScheme(
      brightness: brightness,
      primary: c.primary,
      onPrimary: c.onPrimary,
      primaryContainer: c.highlightSoft,
      onPrimaryContainer: c.text,
      secondary: c.link,
      onSecondary: c.onPrimary,
      secondaryContainer: c.surfaceSub,
      onSecondaryContainer: c.text,
      surface: c.surface,
      onSurface: c.text,
      onSurfaceVariant: c.textMuted,
      surfaceContainerHighest: c.tile,
      outline: c.line,
      outlineVariant: c.lineSoft,
      error: c.dangerFg,
      onError: c.ground,
    );
    final field = OutlineInputBorder(
      borderRadius: BorderRadius.circular(c.radiusButton),
      borderSide: BorderSide(color: c.line),
    );
    const buttonText = TextStyle(
      fontFamily: AppTypography.fontSans,
      fontSize: 15,
      fontWeight: FontWeight.w600,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: colorScheme,
      extensions: [c],
      fontFamily: AppTypography.fontSans,
      // Swaiva Sans has no arrows (→ ↗ ↑); Swaiva Display does (D-052).
      fontFamilyFallback: const [AppTypography.fontDisplay],
      scaffoldBackgroundColor: c.ground,
      canvasColor: c.ground,
      cardColor: c.surface,
      textTheme: AppTypography.textTheme(c),
      iconTheme: IconThemeData(color: c.textSoft),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        foregroundColor: c.title,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        systemOverlayStyle: c.isLight
            ? SystemUiOverlayStyle.dark
            : SystemUiOverlayStyle.light,
        iconTheme: IconThemeData(color: c.textSoft),
        titleTextStyle: AppTypography.h3.copyWith(fontSize: 17, color: c.title),
      ),
      cardTheme: CardThemeData(
        color: c.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(c.radiusCard),
        ),
      ),
      dividerTheme: DividerThemeData(color: c.lineSoft, thickness: 1, space: 1),
      listTileTheme: ListTileThemeData(
        iconColor: c.textSoft,
        textColor: c.text,
        subtitleTextStyle: AppTypography.cardSub.copyWith(color: c.textMuted),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: c.field,
        hintStyle: TextStyle(
          fontFamily: AppTypography.fontSans,
          fontSize: 14,
          color: c.textMuted,
        ),
        labelStyle: TextStyle(color: c.textMuted),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 12,
        ),
        border: field,
        enabledBorder: field,
        focusedBorder: field.copyWith(
          borderSide: BorderSide(color: c.focus, width: 1.5),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: c.primary,
          foregroundColor: c.onPrimary,
          minimumSize: const Size(0, 52),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          textStyle: buttonText,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(c.radiusButton),
          ),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          elevation: 0,
          backgroundColor: c.primary,
          foregroundColor: c.onPrimary,
          minimumSize: const Size(0, 52),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          textStyle: buttonText,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(c.radiusButton),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: c.text,
          backgroundColor: c.surface,
          minimumSize: const Size(0, 52),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          side: BorderSide(color: c.chipLine),
          textStyle: buttonText,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(c.radiusButton),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: c.link,
          minimumSize: const Size(48, 44),
          textStyle: const TextStyle(
            fontFamily: AppTypography.fontSans,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? c.toggleKnobOn
              : c.toggleKnobOff,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? c.toggleTrackOn
              : c.toggleTrackOff,
        ),
        trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
      ),
      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? c.link : c.textMuted,
        ),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? c.primary : null,
        ),
        checkColor: WidgetStateProperty.all(c.onPrimary),
        side: BorderSide(color: c.textMuted, width: 1.4),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: c.link,
        linearTrackColor: c.lineSoft,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: c.sheet,
        modalBackgroundColor: c.sheet,
        surfaceTintColor: Colors.transparent,
        showDragHandle: false,
        modalBarrierColor: c.scrim,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(c.radiusSheet),
          ),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: c.sheet,
        surfaceTintColor: Colors.transparent,
        barrierColor: c.scrim,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(c.radiusCard),
        ),
        titleTextStyle: AppTypography.sheetTitle.copyWith(color: c.title),
        contentTextStyle: AppTypography.bodyMedium.copyWith(color: c.textSoft),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: c.toastBg,
        contentTextStyle: TextStyle(
          fontFamily: AppTypography.fontSans,
          fontSize: 13,
          fontWeight: FontWeight.w500,
          color: c.toastFg,
        ),
        actionTextColor: c.isLight ? c.highlightSoft : c.onPrimary,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(c.radiusButton),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: c.surface,
        selectedColor: c.highlightSoft,
        labelStyle: TextStyle(
          fontFamily: AppTypography.fontSans,
          fontSize: 12,
          fontWeight: FontWeight.w500,
          color: c.text,
        ),
        secondaryLabelStyle: TextStyle(
          fontFamily: AppTypography.fontSans,
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: c.link,
        ),
        side: BorderSide(color: c.chipLine),
        shape: const StadiumBorder(),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: c.sheet,
        surfaceTintColor: Colors.transparent,
        textStyle: TextStyle(color: c.text),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: c.toastBg,
          borderRadius: BorderRadius.circular(c.radiusSmall),
        ),
        textStyle: TextStyle(color: c.toastFg, fontSize: 12),
      ),
    );
  }
}
