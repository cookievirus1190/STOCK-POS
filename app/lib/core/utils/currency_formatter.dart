import 'package:intl/intl.dart';

/// Pure-integer money (centavos) and stock quantity (`qty_milli`) math & formatting.
/// Adapted from Tinda POS `currency_formatter.dart`.
///
/// Storage & Rounding Rules:
/// - Money is ALWAYS stored as integer centavos (`₱1.00` = `100`).
/// - Quantities are ALWAYS stored as integer `qty_milli`:
///   - `kg` items: integer grams (`1.000 kg` = `1000`, `12.500 kg` = `12500`).
///   - `pc` items: integer pieces × 1000 (`1 pc` = `1000`, `12 pcs` = `12000`).
/// - Line total formula:
///   `line_total_cents = round(unit_price_cents * qty_milli / 1000)`
///   computed with pure integer half-up arithmetic:
///   `((unitPriceCents * qtyMilli) + 500) ~/ 1000`.
/// - "₱ Worth" weight calculation (e.g. "₱200 worth" at ₱52.00/kg):
///   `qty_milli = round(target_peso_cents * 1000 / price_per_kg_cents)`
///   computed with pure integer half-up arithmetic:
///   `((targetPesoCents * 1000) + (pricePerKgCents ~/ 2)) ~/ pricePerKgCents`.
///   Because weights are quantized to 1 gram (`0.001 kg`), recomputing
///   `line_total_cents = round(price_per_kg_cents × kg)` can differ from the
///   target peso amount by up to ±₱0.01 (e.g. ₱200 at ₱52/kg → `3.846 kg` → `₱199.99`).
class MoneyStockFormatter {
  static final NumberFormat _phpFormat = NumberFormat.currency(
    locale: 'en_PH',
    symbol: '₱',
    decimalDigits: 2,
  );

  static final NumberFormat _plainMoneyFormat = NumberFormat('#,##0.00', 'en_PH');

  /// Formats integer [cents] as `₱1,234.50` (or `-₱12.00`).
  static String formatCents(int cents) {
    final isNeg = cents < 0;
    final absCents = cents.abs();
    final whole = absCents ~/ 100;
    final frac = (absCents % 100).toString().padLeft(2, '0');
    final wholeFormatted = NumberFormat('#,##0', 'en_PH').format(whole);
    return '${isNeg ? '-' : ''}₱$wholeFormatted.$frac';
  }

  /// Formats integer [cents] with ASCII `PHP ` prefix (safe for built-in PDF fonts).
  static String formatCentsAscii(int cents) {
    final isNeg = cents < 0;
    final absCents = cents.abs();
    final whole = absCents ~/ 100;
    final frac = (absCents % 100).toString().padLeft(2, '0');
    final wholeFormatted = NumberFormat('#,##0', 'en_PH').format(whole);
    return '${isNeg ? '-' : ''}PHP $wholeFormatted.$frac';
  }

  /// Formats integer [cents] without symbol, e.g. `650.00` (useful for inputs/CSV).
  static String formatCentsPlain(int cents, {bool grouping = false}) {
    final isNeg = cents < 0;
    final absCents = cents.abs();
    final whole = absCents ~/ 100;
    final frac = (absCents % 100).toString().padLeft(2, '0');
    final wholeStr = grouping
        ? NumberFormat('#,##0', 'en_PH').format(whole)
        : whole.toString();
    return '${isNeg ? '-' : ''}$wholeStr.$frac';
  }

  /// Legacy compatibility helper if a double display value is formatted.
  static String formatDouble(double amount) => _phpFormat.format(amount);
  static String formatNoSymbol(double amount) => _plainMoneyFormat.format(amount);

  /// Parses a peso string (e.g. `"52"`, `"52.5"`, `"1,250.75"`) into integer centavos
  /// using exact string decimal parsing (no IEEE-754 float drift).
  /// Returns `null` if invalid or negative when [allowNegative] is false.
  static int? parsePesosToCents(String raw, {bool allowNegative = false}) {
    var cleaned = raw.trim().replaceAll('₱', '').replaceAll(',', '').trim();
    if (cleaned.isEmpty) return null;

    var isNegative = false;
    if (cleaned.startsWith('-')) {
      if (!allowNegative) return null;
      isNegative = true;
      cleaned = cleaned.substring(1).trim();
    } else if (cleaned.startsWith('+')) {
      cleaned = cleaned.substring(1).trim();
    }

    if (cleaned.isEmpty || cleaned == '.') return null;
    final parts = cleaned.split('.');
    if (parts.length > 2) return null;

    final wholePart = parts[0].isEmpty ? '0' : parts[0];
    if (!RegExp(r'^\d+$').hasMatch(wholePart)) return null;

    var fracPart = parts.length == 2 ? parts[1] : '';
    if (fracPart.isNotEmpty && !RegExp(r'^\d+$').hasMatch(fracPart)) {
      return null;
    }

    int extraWhole = 0;
    int fracCents = 0;
    if (fracPart.isEmpty) {
      fracCents = 0;
    } else if (fracPart.length == 1) {
      fracCents = int.parse(fracPart) * 10;
    } else if (fracPart.length == 2) {
      fracCents = int.parse(fracPart);
    } else {
      final twoDigits = int.parse(fracPart.substring(0, 2));
      final thirdDigit = int.parse(fracPart[2]);
      fracCents = twoDigits + (thirdDigit >= 5 ? 1 : 0);
      if (fracCents >= 100) {
        extraWhole = 1;
        fracCents -= 100;
      }
    }

    final total = (int.parse(wholePart) + extraWhole) * 100 + fracCents;
    return isNegative ? -total : total;
  }

  /// Parses a human quantity string into `qty_milli`:
  /// - For `'kg'`: accepts up to 3 decimals (e.g. `"12.5"` -> `12500`, `"0.25"` -> `250`).
  /// - For `'pc'`: accepts whole integer pieces (e.g. `"3"` -> `3000`).
  static int? parseQtyToMilli(
    String raw,
    String unitType, {
    bool allowNegative = false,
    bool allowZero = false,
  }) {
    var cleaned = raw.trim().replaceAll(',', '');
    if (cleaned.isEmpty) return null;

    var isNegative = false;
    if (cleaned.startsWith('-')) {
      if (!allowNegative) return null;
      isNegative = true;
      cleaned = cleaned.substring(1).trim();
    } else if (cleaned.startsWith('+')) {
      cleaned = cleaned.substring(1).trim();
    }

    if (cleaned.isEmpty || cleaned == '.') return null;

    int milli;
    if (unitType == 'pc') {
      // Piece items must be integer pieces
      if (!RegExp(r'^\d+$').hasMatch(cleaned)) return null;
      milli = int.parse(cleaned) * 1000;
    } else {
      final parts = cleaned.split('.');
      if (parts.length > 2) return null;
      final wholePart = parts[0].isEmpty ? '0' : parts[0];
      if (!RegExp(r'^\d+$').hasMatch(wholePart)) return null;
      final fracPart = parts.length == 2 ? parts[1] : '';
      if (fracPart.isNotEmpty && !RegExp(r'^\d+$').hasMatch(fracPart)) {
        return null;
      }
      if (fracPart.length > 3) {
        return null; // Reject > 3 decimals for kg
      }
      final paddedFrac = fracPart.padRight(3, '0');
      milli = int.parse(wholePart) * 1000 + int.parse(paddedFrac);
    }

    final signed = isNegative ? -milli : milli;
    if (!allowZero && signed == 0) return null;
    return signed;
  }

  /// Parses a grams string (e.g. `"250"`, `"500"`, `"1250"`) directly into `qty_milli`
  /// (`1 gram == 1 qty_milli`).
  static int? parseGramsToMilli(
    String raw, {
    bool allowNegative = false,
    bool allowZero = false,
  }) {
    var cleaned =
        raw.trim().replaceAll(',', '').replaceAll(RegExp(r'[gG]$'), '').trim();
    if (cleaned.isEmpty) return null;

    var isNegative = false;
    if (cleaned.startsWith('-')) {
      if (!allowNegative) return null;
      isNegative = true;
      cleaned = cleaned.substring(1).trim();
    } else if (cleaned.startsWith('+')) {
      cleaned = cleaned.substring(1).trim();
    }

    if (cleaned.isEmpty || cleaned == '.') return null;
    final parts = cleaned.split('.');
    if (parts.length > 2) return null;

    final wholePart = parts[0].isEmpty ? '0' : parts[0];
    if (!RegExp(r'^\d+$').hasMatch(wholePart)) return null;

    int grams = int.parse(wholePart);
    if (parts.length == 2 && parts[1].isNotEmpty) {
      if (!RegExp(r'^\d+$').hasMatch(parts[1])) return null;
      if (int.parse(parts[1][0]) >= 5) {
        grams += 1;
      }
    }

    final signed = isNegative ? -grams : grams;
    if (!allowZero && signed == 0) return null;
    return signed;
  }

  /// Formats `qty_milli` in grams (e.g. `250` -> `"250 g"`, `1250` -> `"1,250 g"`).
  static String formatGramsMilli(
    int milli, {
    bool includeUnit = true,
    bool grouping = true,
  }) {
    final isNeg = milli < 0;
    final absMilli = milli.abs();
    final formatted = grouping
        ? NumberFormat('#,##0', 'en_PH').format(absMilli)
        : absMilli.toString();
    final sign = isNeg ? '-' : '';
    return includeUnit ? '$sign$formatted g' : '$sign$formatted';
  }

  /// Computes `line_total_cents = round(unit_price_cents * qty_milli / 1000)`
  /// using pure integer half-up arithmetic.
  static int computeLineTotalCents({
    required int unitPriceCents,
    required int qtyMilli,
  }) {
    if (qtyMilli == 0 || unitPriceCents == 0) return 0;
    final product = unitPriceCents * qtyMilli;
    if (product >= 0) {
      return (product + 500) ~/ 1000;
    } else {
      return -((product.abs() + 500) ~/ 1000);
    }
  }

  /// Computes `qty_milli` (grams) from a target peso amount in centavos:
  /// `qty_milli = round(target_peso_cents * 1000 / price_per_kg_cents)`.
  static int computeKgMilliFromPesoCents({
    required int targetPesoCents,
    required int pricePerKgCents,
  }) {
    if (targetPesoCents <= 0 || pricePerKgCents <= 0) return 0;
    return ((targetPesoCents * 1000) + (pricePerKgCents ~/ 2)) ~/ pricePerKgCents;
  }

  /// Formats `qty_milli` for display:
  /// - `kg` with [fixedDecimals] = true -> `"12.500 kg"` (for receipts & count dialogs)
  /// - `kg` with [fixedDecimals] = false -> `"48.5 kg"` / `"50 kg"` / `"3.846 kg"`
  /// - `pc` -> `"12 pcs"` / `"1 pc"`
  static String formatQtyMilli(
    int milli,
    String unitType, {
    bool fixedDecimals = false,
    bool includeUnit = true,
    bool showPlusSign = false,
  }) {
    final isNeg = milli < 0;
    final absMilli = milli.abs();
    final sign = isNeg ? '-' : (showPlusSign && milli > 0 ? '+' : '');

    if (unitType == 'pc') {
      final pcs = absMilli ~/ 1000;
      final rem = absMilli % 1000;
      String numStr;
      if (rem == 0) {
        numStr = '$sign$pcs';
      } else {
        final frac = rem.toString().padLeft(3, '0').replaceAll(RegExp(r'0+$'), '');
        numStr = '$sign$pcs.$frac';
      }
      if (!includeUnit) return numStr;
      final unit = (absMilli == 1000) ? 'pc' : 'pcs';
      return '$numStr $unit';
    } else {
      final wholeKg = absMilli ~/ 1000;
      final grams = absMilli % 1000;
      String numStr;
      if (fixedDecimals) {
        numStr = '$sign$wholeKg.${grams.toString().padLeft(3, '0')}';
      } else if (grams == 0) {
        numStr = '$sign$wholeKg';
      } else {
        final trimmed = grams
            .toString()
            .padLeft(3, '0')
            .replaceAll(RegExp(r'0+$'), '');
        numStr = '$sign$wholeKg.$trimmed';
      }
      return includeUnit ? '$numStr kg' : numStr;
    }
  }

  /// Formats the stock badge label shown on every POS item tile:
  /// - `stock_milli > 0`: `"48.5 kg left"` or `"12 pcs left"`
  /// - `stock_milli == 0`: `"Out"`
  /// - `stock_milli < 0`: `"Out (-2.5 kg)"` or `"Out (-3 pcs)"`
  static String formatTileStockBadge(int stockMilli, String unitType) {
    if (stockMilli > 0) {
      return '${formatQtyMilli(stockMilli, unitType)} left';
    }
    if (stockMilli == 0) {
      return 'Out';
    }
    return 'Out (${formatQtyMilli(stockMilli, unitType)})';
  }
}

