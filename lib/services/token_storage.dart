import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Guarda los tokens JWT y el último perfil del usuario de forma segura.
class TokenStorage {
  TokenStorage._();
  static final TokenStorage instance = TokenStorage._();

  static final FlutterSecureStorage _storage = Platform.isMacOS
      ? const FlutterSecureStorage(
          mOptions: MacOsOptions(useDataProtectionKeyChain: false),
        )
      : const FlutterSecureStorage();

  static const _keyAccess  = 'access_token';
  static const _keyRefresh = 'refresh_token';
  static const _keyUser    = 'cached_user';

  Future<void> saveTokens({required String access, String? refresh}) async {
    await _storage.write(key: _keyAccess, value: access);
    if (refresh != null) await _storage.write(key: _keyRefresh, value: refresh);
  }

  Future<String?> getAccessToken()  => _storage.read(key: _keyAccess);
  Future<String?> getRefreshToken() => _storage.read(key: _keyRefresh);

  Future<void> saveUser(Map<String, dynamic> json) =>
      _storage.write(key: _keyUser, value: jsonEncode(json));

  Future<Map<String, dynamic>?> getUser() async {
    final raw = await _storage.read(key: _keyUser);
    if (raw == null) return null;
    try {
      return jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  Future<void> clear() async {
    await _storage.delete(key: _keyAccess);
    await _storage.delete(key: _keyRefresh);
    await _storage.delete(key: _keyUser);
  }
}
