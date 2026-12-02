import 'package:flutter/material.dart';

class AppTheme {
  // Brand Color Palette - Premium Purple Theme
  static const Color primaryPurple = Color(0xFF581478);
  static const Color deepPurple = Color(0xFF43105E);
  static const Color secondaryPurple = Color(0xFF8E24AA);
  static const Color lightLavender = Color(0xFFF5F0FC);
  static const Color cardBackground = Color(0xFFFFFFFF);

  // Text Colors
  static const Color primaryText = Color(0xFF210D30);
  static const Color secondaryText = Color(0xFF6B6478);
  static const Color textMuted = Color(0xFF9E95A8);

  // Backward-compatible aliases for legacy imports
  static const Color primaryGreen = primaryPurple;
  static const Color primaryGreenLight = secondaryPurple;
  static const Color primaryGreenDark = deepPurple;
  static const Color textPrimary = primaryText;

  // Dashboard Category Accent Colors
  static const Color pendingOrange = Color(0xFFF59E0B);
  static const Color acceptedGreen = Color(0xFF2E7D32);
  static const Color ongoingBlue = Color(0xFF1976D2);
  static const Color rejectedRed = Color(0xFFDC2626);

  // Category Pastel Card Backgrounds
  static const Color pendingBg = Color(0xFFFFFBEB);
  static const Color acceptedBg = Color(0xFFF0FDF4);
  static const Color ongoingBg = Color(0xFFEFF6FF);
  static const Color rejectedBg = Color(0xFFFEF2F2);

  // Surfaces & Backgrounds
  static const Color background = Color(0xFFFBF9FD);
  static const Color surface = Colors.white;
  static const Color surfaceMuted = Color(0xFFF7F3FB);

  // Borders & Dividers
  static const Color borderLight = Color(0xFFEDE7F6);
  static const Color dividerColor = Color(0xFFF0EBF8);

  static ThemeData get lightTheme {
    return ThemeData(
      useMaterial3: true,
      scaffoldBackgroundColor: background,
      colorScheme: ColorScheme.fromSeed(
        seedColor: primaryPurple,
        primary: primaryPurple,
        secondary: secondaryPurple,
        surface: surface,
      ),
      fontFamily: null, // Clean sans-serif
      appBarTheme: const AppBarTheme(
        backgroundColor: deepPurple,
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.bold,
          color: Colors.white,
          letterSpacing: -0.2,
        ),
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 1.5,
        shadowColor: deepPurple.withValues(alpha: 0.06),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: borderLight, width: 1),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: primaryPurple,
          foregroundColor: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          textStyle: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.2,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: primaryPurple,
          side: const BorderSide(color: borderLight, width: 1.5),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          textStyle: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surfaceMuted,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: borderLight, width: 1),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: borderLight, width: 1),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: primaryPurple, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: rejectedRed, width: 1),
        ),
        labelStyle: const TextStyle(color: secondaryText, fontSize: 14),
        hintStyle: const TextStyle(color: textMuted, fontSize: 14),
      ),
    );
  }
}
