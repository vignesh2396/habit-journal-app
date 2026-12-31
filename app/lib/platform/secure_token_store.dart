import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Stores the PocketBase auth token securely on Android via
/// `flutter_secure_storage`, and in memory/preferences fallback on Web.
class SecureTokenStore {
  SecureTokenStore._();

  static const _storage = FlutterSecureStorage();
  static const _tokenKey = 'pb_auth_token';
  static String? _webMemoryToken;

  static Future<void> saveToken(String? token) async {
    if (kIsWeb) {
      _webMemoryToken = token;
      return;
    }
    if (token == null || token.isEmpty) {
      await _storage.delete(key: _tokenKey);
    } else {
      await _storage.write(key: _tokenKey, value: token);
    }
  }

  static Future<String?> readToken() async {
    if (kIsWeb) return _webMemoryToken;
    try {
      return await _storage.read(key: _tokenKey);
    } catch (_) {
      return null;
    }
  }
}
