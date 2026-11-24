import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

/// One-time pairing code (pairing demo plan, phase 3). The code travels only
/// on the screen, inside the QR; Firebase sees its SHA-256 hash, which is the
/// invite id and later the pair id.
class PairCode {
  PairCode._();

  static const String scheme = 'swaiva';
  static const String host = 'pair';

  /// How long an invite lives. The security rules allow at most 15 minutes.
  static const Duration lifetime = Duration(minutes: 10);

  /// 32 random bytes, base64url without padding (43 characters).
  static String generate([Random? random]) {
    final r = random ?? Random.secure();
    final bytes = List<int>.generate(32, (_) => r.nextInt(256));
    return base64Url.encode(bytes).replaceAll('=', '');
  }

  /// The invite id: SHA-256 of the code, lowercase hex (64 characters).
  static String hash(String code) =>
      sha256.convert(utf8.encode(code)).toString();

  static String toUri(String code) => '$scheme://$host?c=$code';

  /// The code inside a scanned QR, or null if it is not a Swaiva invite.
  static String? parse(String? scanned) {
    if (scanned == null) return null;
    final uri = Uri.tryParse(scanned.trim());
    if (uri == null || uri.scheme != scheme || uri.host != host) return null;
    final code = uri.queryParameters['c'];
    if (code == null || !RegExp(r'^[A-Za-z0-9_-]{43}$').hasMatch(code)) {
      return null;
    }
    return code;
  }
}
