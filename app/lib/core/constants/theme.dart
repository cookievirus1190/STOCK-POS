import 'package:flutter/material.dart';

/// Simple POS — Clean Commercial Daylight & Royal Blue Theme
/// Inspired by modern Android tablet & mobile POS systems (Loyverse / FinPOS).
class PosTheme {
  // Primary Commercial Royal Blue Palette
  static const Color brandBlue = Color(0xFF0056B3);
  static const Color brandBlueDark = Color(0xFF004085);
  static const Color brandBlueLight = Color(0xFFEFF6FF);

  // Surfaces (Clean Daylight White & Soft Slate Gray)
  static const Color bgDark = Color(0xFFF1F5F9);
  static const Color headerDark = Color(0xFFFFFFFF);
  static const Color panelDark = Color(0xFFFFFFFF);
  static const Color panelDarkAlt = Color(0xFFF8FAFC);
  static const Color panelReceipt = Color(0xFFFFFFFF);
  static const Color cardDark = Color(0xFFFFFFFF);
  static const Color tileDark = Color(0xFFF8FAFC);
  static const Color tileHoverDark = Color(0xFFEFF6FF);

  // Crisp 1px Commercial Borders
  static const Color borderDark = Color(0xFFE2E8F0);
  static const Color borderMid = Color(0xFFCBD5E1);
  static const Color borderLighter = Color(0xFF94A3B8);

  // Status & Brand Accents
  static const Color accentAmber = Color(0xFFD97706);
  static const Color accentGreen = Color(0xFF0056B3);
  static const Color borderGreen = Color(0xFF0056B3);
  static const Color accentBlue = Color(0xFF0284C7);
  static const Color borderBlue = Color(0xFF0284C7);
  static const Color accentTeal = Color(0xFF0D9488);
  static const Color accentRed = Color(0xFFB91C1C);
  static const Color borderRed = Color(0xFFDC2626);

  // Text Tones (Deep Slate on White Surfaces)
  static const Color textWhite = Color(0xFF0F172A);
  static const Color textLight = Color(0xFF334155);
  static const Color textMuted = Color(0xFF64748B);
  static const Color textDim = Color(0xFF94A3B8);

  // Category Accent Colors for Catalog
  static const Color catChickenBorder = Color(0xFFD97706); // Warm amber for poultry cuts
  static const Color catProductBorder = Color(0xFFB91C1C); // Crimson / red for chicken parts & organs
  static const Color catHotdogBorder = Color(0xFF0284C7);  // Vivid blue for hotdog & processed meats
  static const Color catFrozenBorder = Color(0xFF0D9488);  // Teal for frozen foods
  static const Color catGroceryBorder = Color(0xFF15803D); // Green for grocery & condiments
  static const Color catRiceBorder = Color(0xFF0056B3);
  static const Color catSugarBorder = Color(0xFFD97706);
  static const Color catFeedsBorder = Color(0xFF0284C7);
  static const Color catMiscBorder = Color(0xFF4F46E5);

  static Color getCategoryColor(String? category) {
    final c = (category ?? '').toLowerCase();
    if (c.contains('chicken') || c.contains('manok')) {
      return catChickenBorder;
    }
    if (c.contains('product') ||
        c.contains('part') ||
        c.contains('tinae') ||
        c.contains('atay') ||
        c.contains('liver') ||
        c.contains('feet') ||
        c.contains('head') ||
        c.contains('gizzard')) {
      return catProductBorder;
    }
    if (c.contains('hotdog') ||
        c.contains('sausage') ||
        c.contains('meat') ||
        c.contains('loaf') ||
        c.contains('roll') ||
        c.contains('balls')) {
      return catHotdogBorder;
    }
    if (c.contains('frozen')) {
      return catFrozenBorder;
    }
    if (c.contains('grocery')) {
      return catGroceryBorder;
    }
    if (c.contains('rice') || c.contains('bigas') || c.contains('grain')) {
      return catRiceBorder;
    }
    if (c.contains('sugar') || c.contains('asukal') || c.contains('oil')) {
      return catSugarBorder;
    }
    if (c.contains('feed') || c.contains('corn') || c.contains('patuka')) {
      return catFeedsBorder;
    }
    return catMiscBorder;
  }

  static ThemeData get themeData {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      scaffoldBackgroundColor: bgDark,
      colorScheme: const ColorScheme.light(
        primary: brandBlue,
        secondary: accentBlue,
        surface: panelDark,
        error: borderRed,
        surfaceTint: Colors.transparent,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: brandBlue,
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      dividerColor: borderDark,
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        labelStyle: const TextStyle(color: textMuted, fontSize: 13),
        hintStyle: const TextStyle(color: textDim, fontSize: 13),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6),
          borderSide: const BorderSide(color: borderMid),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6),
          borderSide: const BorderSide(color: brandBlue, width: 1.8),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6),
          borderSide: const BorderSide(color: borderRed),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6),
          borderSide: const BorderSide(color: borderRed, width: 1.8),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: brandBlue,
          foregroundColor: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(6),
          ),
          textStyle: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: textLight,
          side: const BorderSide(color: borderMid),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(6),
          ),
          textStyle: const TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

