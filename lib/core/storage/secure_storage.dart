import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Thin wrapper around [FlutterSecureStorage] for persisting JWT tokens.
/// Keep all token read/write/delete calls going through this class so the
/// storage keys stay in one place.
class SecureStorage {
  SecureStorage._();

  static const _storage = FlutterSecureStorage();

  static const _accessTokenKey = 'access_token';
  static const _refreshTokenKey = 'refresh_token';

  static Future<void> saveAccessToken(String token) {
    return _storage.write(key: _accessTokenKey, value: token);
  }

  static Future<String?> readAccessToken() {
    return _storage.read(key: _accessTokenKey);
  }

  static Future<void> deleteAccessToken() {
    return _storage.delete(key: _accessTokenKey);
  }

  static Future<void> saveRefreshToken(String token) {
    return _storage.write(key: _refreshTokenKey, value: token);
  }

  static Future<String?> readRefreshToken() {
    return _storage.read(key: _refreshTokenKey);
  }

  static Future<void> deleteRefreshToken() {
    return _storage.delete(key: _refreshTokenKey);
  }

  /// Clears both tokens. Call on logout, or when a session can't be
  /// restored (access token invalid and refresh also failed/absent).
  static Future<void> clearAll() async {
    await Future.wait([deleteAccessToken(), deleteRefreshToken()]);
  }
}
