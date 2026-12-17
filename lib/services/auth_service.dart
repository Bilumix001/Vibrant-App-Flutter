import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config/app_config.dart';
import '../models/user_model.dart';
import 'api_client.dart';
import 'token_storage.dart';

class AuthService {
  final _tokens = TokenStorage.instance;
  final _api    = ApiClient.instance;

  Future<bool> hasSession() async {
    final token = await _tokens.getAccessToken();
    return token != null && token.isNotEmpty;
  }

  /// Último perfil guardado (para abrir la app sin conexión).
  Future<UserModel?> cachedUser() async {
    final json = await _tokens.getUser();
    return json == null ? null : UserModel.fromJson(json);
  }

  // ── REGISTER ────────────────────────────────────────
  Future<UserModel> register({
    required String email,
    required String name,
    required String password,
  }) async {
    final data = await _postPublic('/api/auth/register/', {
      'email': email.trim(),
      'name': name.trim(),
      'password': password,
    }, ok: 201) as Map<String, dynamic>;

    await _tokens.saveTokens(
      access: data['access'] as String,
      refresh: data['refresh'] as String,
    );
    final userJson = data['user'] as Map<String, dynamic>;
    await _tokens.saveUser(userJson);
    return UserModel.fromJson(userJson);
  }

  // ── LOGIN ───────────────────────────────────────────
  Future<UserModel> login({
    required String email,
    required String password,
  }) async {
    final data = await _postPublic('/api/auth/login/', {
      'email': email.trim(),
      'password': password,
    }) as Map<String, dynamic>;

    await _tokens.saveTokens(
      access: data['access'] as String,
      refresh: data['refresh'] as String,
    );
    return getMe();
  }

  // ── ME ──────────────────────────────────────────────
  Future<UserModel> getMe() async {
    final res  = await _api.get('/api/auth/me/');
    final json = ApiClient.decode(res) as Map<String, dynamic>;
    await _tokens.saveUser(json);
    return UserModel.fromJson(json);
  }

  // ── ELIMINAR CUENTA ─────────────────────────────────
  /// Borra la cuenta y todos sus datos en el servidor. Requiere la contraseña.
  Future<void> deleteAccount(String password) async {
    final res = await _api.post('/api/auth/me/delete/', {'password': password});
    ApiClient.decode(res, ok: const {204});
    await _tokens.clear();
  }

  // ── LOGOUT ──────────────────────────────────────────
  Future<void> logout() => _tokens.clear();

  Future<void> clearTokens() => _tokens.clear();

  // ── HELPER ──────────────────────────────────────────
  Future<dynamic> _postPublic(String path, Map<String, dynamic> body, {int ok = 200}) async {
    final http.Response res;
    try {
      res = await http
          .post(
            Uri.parse('${AppConfig.baseUrl}$path'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode(body),
          )
          .timeout(AppConfig.requestTimeout);
    } catch (e) {
      throw ApiClient.networkError(e);
    }
    if (res.statusCode == 401 && path.endsWith('login/')) {
      throw const ApiException('Correo o contraseña incorrectos.', statusCode: 401);
    }
    return ApiClient.decode(res, ok: {ok});
  }
}
