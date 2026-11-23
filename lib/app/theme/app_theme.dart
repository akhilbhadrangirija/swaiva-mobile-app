import 'package:flutter/material.dart';

import 'app_colors.dart';
import 'app_typography.dart';

/// Dark Cosmic & Slate Material 3 Theme matching the Swaiva HTML reference.
class AppTheme {
  AppTheme._();

  static ThemeData get darkTheme {
    const colorScheme = ColorScheme(
      brightness: Brightness.dark,
      primary: AppColors.blue,
      onPrimary: AppColors.ink,
      primaryContainer: AppColors.borderElectric,
      onPrimaryContainer: AppColors.blue,
      secondary: AppColors.electric,
      onSecondary: AppColors.ink,
      secondaryContainer: AppColors.soft,
      onSecondaryContainer: AppColors.bright,
      surface: AppColors.soft,
      onSurface: AppColors.bright,
      error: AppColors.high,
      onError: AppColors.ink,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: AppColors.ink,
      cardColor: AppColors.soft,
      textTheme: AppTypography.darkTextTheme,
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        iconTheme: IconThemeData(color: Color(0xFFBFD3E3)),
        titleTextStyle: TextStyle(
          fontFamily: AppTypography.fontSans,
          fontSize: 20,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.8,
          color: Color(0xFFEEF7FF),
        ),
      ),
      cardTheme: CardThemeData(
        color: AppColors.soft,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: AppColors.borderCard, width: 1),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: AppColors.borderLight,
        thickness: 1,
        space: 1,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: const Color(0x0AFFFFFF),
        hintStyle: const TextStyle(
          fontFamily: AppTypography.fontSans,
          fontSize: 14,
          color: AppColors.muted,
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 11,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: AppColors.borderLight),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: AppColors.borderLight),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: AppColors.electric),
        ),
      ),
    );
  }

  // Alias lightTheme to darkTheme to ensure the reference dark styling is universally applied
  static ThemeData get lightTheme => darkTheme;
}
