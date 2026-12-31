/// Optional build-time cloud defaults supplied via `--dart-define`.
///
/// Allows building a zero-setup client APK where the backend URL, anon key,
/// and Owner Phone View link are already pre-configured, so the client never
/// has to enter technical connection settings.
///
/// Example:
/// ```
/// flutter build apk --release \
///   --dart-define=SUPABASE_URL=https://xxxx.supabase.co \
///   --dart-define=SUPABASE_ANON_KEY=eyJ... \
///   --dart-define=OWNER_VIEW_URL=https://your-shop-owner.netlify.app
/// ```
class CloudDefaults {
  static const String supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: '',
  );
  static const String supabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue: '',
  );
  static const String ownerViewUrl = String.fromEnvironment(
    'OWNER_VIEW_URL',
    defaultValue: '',
  );

  static bool get hasPreconfiguredBackend =>
      supabaseUrl.trim().isNotEmpty && supabaseAnonKey.trim().isNotEmpty;

  static String resolveSupabaseUrl(String? saved) =>
      (saved != null && saved.trim().isNotEmpty)
          ? saved.trim()
          : supabaseUrl.trim();

  static String resolveAnonKey(String? saved) =>
      (saved != null && saved.trim().isNotEmpty)
          ? saved.trim()
          : supabaseAnonKey.trim();

  static String resolveOwnerViewUrl(String? saved) =>
      (saved != null && saved.trim().isNotEmpty)
          ? saved.trim()
          : ownerViewUrl.trim();

  /// Auto-enables cloud sync on fresh installs ONLY when built with
  /// preconfigured cloud defaults AND the user has not explicitly turned
  /// sync off (`'0'`).
  static bool resolveEnabled(String? savedFlag) {
    if (savedFlag == '1') return true;
    if (savedFlag == '0') return false;
    return hasPreconfiguredBackend;
  }
}
