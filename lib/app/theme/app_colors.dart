import 'package:flutter/material.dart';

/// Clinical and zero-trust dark design tokens matching the Swaiva HTML reference.
class AppColors {
  AppColors._();

  // Root Palette Tokens from HTML Reference
  static const Color ink = Color(0xFF0B0E12); // Primary background
  static const Color deep = Color(
    0xFF070A0E,
  ); // Deep background / gradient base
  static const Color soft = Color(
    0xFF131B25,
  ); // Settings groups / secondary dark
  static const Color paper = Color(0xFFEDF3F8); // Paper card surfaces
  static const Color bright = Color(0xFFDCE7EF); // Primary light text
  static const Color muted = Color(0xFF708596); // Secondary muted text
  static const Color softText = Color(0xFF9DB5C8); // Soft slate blue text
  static const Color paperStrong = Color(
    0xFF1F3447,
  ); // Dark contrast text on paper
  static const Color paperBody = Color(0xFF526A7E); // Body text on paper
  static const Color blue = Color(0xFFB4D7FF); // Light pastel blue
  static const Color electric = Color(0xFF6FB1FF); // Glowing electric blue
  static const Color violet = Color(0xFFB6A2FF); // Soft violet accent
  static const Color accent = Color(0xFF155E9F); // Deep blue accent on paper
  static const Color high = Color(0xFFD9773F); // High out-of-range flag
  static const Color low = Color(0xFF8B7CF0); // Low out-of-range flag
  static const Color review = Color(0xFFD3A21C); // Needs review amber
  static const Color ok = Color(0xFF3D9A7A); // Normal / OK green

  // Component Specific Gradients & Borders
  static const Color borderLight = Color(
    0x21CADDEF,
  ); // rgba(202, 221, 239, 0.13)
  static const Color borderCard = Color(
    0x1CCADDEF,
  ); // rgba(202, 221, 239, 0.11)
  static const Color borderElectric = Color(
    0x336FB1FF,
  ); // rgba(111, 177, 255, 0.20)
  static const Color surfaceGlass = Color(
    0x09FFFFFF,
  ); // rgba(255, 255, 255, 0.035)

  // Backward-compatibility aliases for existing code
  static const Color primaryTeal = electric;
  static const Color primaryLight = blue;
  static const Color primaryDark = accent;
  static const Color primaryContainer = Color(0x266FB1FF); // 15% electric
  static const Color secondarySage = muted;
  static const Color secondaryContainer = soft;
  static const Color normalGreen = ok;
  static const Color normalGreenBg = Color(0x243D9A7A);
  static const Color abnormalAmber = review;
  static const Color abnormalAmberBg = Color(0x29D3A21C);
  static const Color criticalRed = high;
  static const Color criticalRedBg = Color(0x26D9773F);
  static const Color reviewBadge = review;
  static const Color reviewBadgeBg = Color(0x29D3A21C);
  static const Color privacyShield = electric;
  static const Color privacyShieldBg = Color(0x26155E9F);
  static const Color lightBackground = ink;
  static const Color lightSurface = paper;
  static const Color lightBorder = borderLight;
  static const Color textPrimary = bright;
  static const Color textSecondary = muted;
  static const Color textTertiary = softText;
  static const Color darkBackground = ink;
  static const Color darkSurface = soft;
  static const Color darkBorder = borderLight;
  static const Color darkTextPrimary = bright;
  static const Color darkTextSecondary = muted;
}
