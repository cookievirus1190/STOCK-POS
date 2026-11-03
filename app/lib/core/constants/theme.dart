import 'package:flutter/material.dart';

/// Simple POS Dark Industrial Touchscreen Theme
/// Adapted from the Tinda POS baseline for high-contrast readability on
/// wholesale shop counter tablets.
class PosTheme {
  static const Color bgDark = Color(0xFF0D0E15);
  static const Color headerDark = Color(0xFF161822);
  static const Color panelDark = Color(0xFF161822);
  static const Color panelDarkAlt = Color(0xFF1B1E2B);
  static const Color panelReceipt = Color(0xFF12141C);
  static const Color cardDark = Color(0xFF1E212D);
  static const Color tileDark = Color(0xFF252836);
  static const Color tileHoverDark = Color(0xFF2E3244);
  static const Color borderDark = Color(0xFF32374A);
  static const Color borderMid = Color(0xFF3F455C);
  static const Color borderLighter = Color(0xFF4A526D);

  // Status & Brand Accents
  static const Color accentAmber = Color(0xFFF59E0B);
  static const Color accentGreen = Color(0xFF15803D);
  static const Color borderGreen = Color(0xFF22C55E);
  static const Color accentBlue = Color(0xFF0284C7);
  static const Color borderBlue = Color(0xFF38BDF8);
  static const Color accentTeal = Color(0xFF0D9488);
  static const Color accentRed = Color(0xFF991B1B);
  static const Color borderRed = Color(0xFFEF4444);

  // Text Tones
  static const Color textWhite = Color(0xFFFFFFFF);
  static const Color textLight = Color(0xFFCBD5E1);
  static const Color textMuted = Color(0xFF94A3B8);
  static const Color textDim = Color(0xFF64748B);

  // Category Accent Colors for Wholesale Catalog
  static const Color catRiceBorder = Color(0xFF22C55E);
  static const Color catSugarBorder = Color(0xFFF59E0B);
  static const Color catFeedsBorder = Color(0xFF06B6D4);
  static const Color catMiscBorder = Color(0xFFA855F7);

  static Color getCategoryColor(String? category) {
    final c = (category ?? '').toLowerCase();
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
      brightness: Brightness.dark,
      scaffoldBackgroundColor: bgDark,
      colorScheme: const ColorScheme.dark(
        primary: borderGreen,
        secondary: accentAmber,
        surface: panelDark,
        error: borderRed,
        surfaceTint: Colors.transparent,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: headerDark,
        foregroundColor: textWhite,
        elevation: 0,
      ),
      dividerColor: borderDark,
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: bgDark,
        labelStyle: const TextStyle(color: textMuted, fontSize: 13),
        hintStyle: const TextStyle(color: textDim, fontSize: 13),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6),
          borderSide: const BorderSide(color: borderMid),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6),
          borderSide: const BorderSide(color: borderGreen, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6),
          borderSide: const BorderSide(color: borderRed),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6),
          borderSide: const BorderSide(color: borderRed, width: 1.5),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: accentGreen,
          foregroundColor: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(6),
            side: const BorderSide(color: borderGreen, width: 1),
          ),
          textStyle: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }
}

