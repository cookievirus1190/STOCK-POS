import 'dart:convert';
import 'dart:math';
import 'package:crypto/crypto.dart' as crypto;

/// Cryptographic helpers for salted Settings PIN hashing and Owner Phone Link
/// credentials. Adapted from Tinda POS `crypto_util.dart`.
class CryptoUtil {
  static final Random _secureRandom = Random.secure();

  /// Computes deterministic lowercase SHA-256 hex digest for [input].
  static String sha256Hex(String input) {
    final bytes = utf8.encode(input);
    return crypto.sha256.convert(bytes).toString().toLowerCase();
  }

  /// Generates cryptographically random hex bytes of [byteLength].
  static String generateRandomHex(int byteLength) {
    final bytes = List<int>.generate(byteLength, (_) => _secureRandom.nextInt(256));
    final buffer = StringBuffer();
    for (final b in bytes) {
      buffer.write(b.toRadixString(16).padLeft(2, '0'));
    }
    return buffer.toString();
  }

  /// Generates a human-friendly 6-character uppercase shop code
  /// (excluding ambiguous characters 0, O, 1, I).
  static String generateShopCode({int length = 6}) {
    const alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    return List.generate(
      length,
      (_) => alphabet[_secureRandom.nextInt(alphabet.length)],
    ).join();
  }

  /// Generates a 32-byte (64 hex chars) device secret for Supabase push auth.
  static String generateDeviceSecret() => generateRandomHex(32);

  /// Hashes a Settings PIN with a random (or supplied) salt in `$salt:$hash` format.
  static String hashPinWithSalt(String pin, {String? salt}) {
    final cleanPin = pin.trim();
    final effectiveSalt = salt ?? generateRandomHex(16);
    final digest = sha256Hex('$effectiveSalt:$cleanPin');
    return '$effectiveSalt:$digest';
  }

  /// Verifies [enteredPin] against a stored `$salt:$hash` string using
  /// constant-time character comparison.
  static bool verifyPin(String enteredPin, String? storedSaltedHash) {
    if (storedSaltedHash == null || storedSaltedHash.isEmpty) {
      return true;
    }
    final parts = storedSaltedHash.split(':');
    if (parts.length != 2) return false;
    final salt = parts[0];
    final expectedHash = parts[1].toLowerCase();
    final actualHash = sha256Hex('$salt:${enteredPin.trim()}');
    return _constantTimeEquals(actualHash, expectedHash);
  }

  /// Computes the owner PIN hash used by the Supabase `owner_summary` RPC:
  /// `sha256(UPPER(TRIM(shopCode)) + ':' + TRIM(ownerPin))`.
  static String hashOwnerPin({
    required String shopCode,
    required String ownerPin,
  }) {
    final normalizedShop = shopCode.trim().toUpperCase();
    final normalizedPin = ownerPin.trim();
    return sha256Hex('$normalizedShop:$normalizedPin');
  }

  static bool _constantTimeEquals(String a, String b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }
}

