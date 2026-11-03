import 'package:intl/intl.dart';

/// Business date helper using Asia/Manila (UTC+8).
/// Adapted from Tinda POS `business_date.dart`.
///
/// Receipt numbers follow `YYYYMMDD-0001` and reset daily according to the
/// Asia/Manila business date.
class BusinessDateUtil {
  static const int manilaOffsetHours = 8;

  /// Converts [now] (UTC or local) into Asia/Manila wall-clock components
  /// represented as a UTC DateTime so formatting is immune to host OS timezone.
  static DateTime toManilaDateTime(DateTime now) {
    return now.toUtc().add(const Duration(hours: manilaOffsetHours));
  }

  /// Returns `YYYY-MM-DD` in Asia/Manila (stored in `sales.business_date`).
  static String getBusinessDateString(DateTime now) {
    final manila = toManilaDateTime(now);
    return DateFormat('yyyy-MM-dd').format(manila);
  }

  /// Returns Today's `YYYY-MM-DD` business date in Asia/Manila.
  static String todayManila([DateTime? now]) {
    return getBusinessDateString(now ?? DateTime.now().toUtc());
  }

  /// Returns `YYYYMMDD` in Asia/Manila (used as prefix for `YYYYMMDD-0001`).
  static String getReceiptDatePrefix(DateTime now) {
    final manila = toManilaDateTime(now);
    return DateFormat('yyyyMMdd').format(manila);
  }

  /// Converts a `YYYY-MM-DD` business date string into `YYYYMMDD`.
  static String compactFromBusinessDate(String businessDate) {
    return businessDate.replaceAll('-', '');
  }

  /// Formats areceipt sequence number (1-based) for [businessDate] as `YYYYMMDD-0001`.
  static String formatReceiptNumber(String businessDate, int sequence) {
    final prefix = compactFromBusinessDate(businessDate);
    final seqStr = sequence.toString().padLeft(4, '0');
    return '$prefix-$seqStr';
  }

  /// Formats an ISO-8601 timestamp string in Asia/Manila for human display.
  static String formatDisplayDateTime(String isoString) {
    final parsed = DateTime.tryParse(isoString);
    if (parsed == null) return isoString;
    final manila = toManilaDateTime(parsed);
    return DateFormat('MMM dd, yyyy hh:mm a').format(manila);
  }

  /// Formats an ISO-8601 timestamp string as `HH:mm` in Asia/Manila.
  static String formatTimeHm(String isoString) {
    final parsed = DateTime.tryParse(isoString);
    if (parsed == null) return isoString;
    final manila = toManilaDateTime(parsed);
    return DateFormat('HH:mm').format(manila);
  }
}

