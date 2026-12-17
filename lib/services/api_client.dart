import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../config/app_config.dart';
import 'token_storage.dart';

enum _Refresh { ok, invalid, networkError }

/// Error de la API con un mensaje apto para mostrar al usuario.
class ApiException implements Exception {
  final String message;
  final int? statusCode;
  const ApiException(this.message, {this.statusCode});

  @override
  String toString() => message;
}

/// La sesión expiró y no se pudo renovar: hay que volver a iniciar sesión.
class SessionExpiredException extends ApiException {
  const SessionExpiredException()
      : super('Tu sesión expiró. Inicia sesión de nuevo.', statusCode: 401);
}

/// Cliente HTTP con token JWT, renovación automática de la sesión
/// (refresh token) y errores legibles.
class ApiClient {
  ApiClient._();
  static final ApiClient instance = ApiClient._();

  /// Se llama cuando la sesión expira definitivamente (lo usa AuthNotifier).
  static void Function()? onSessionExpired;

  final _tokens = TokenStorage.instance;
  Completer<_Refresh>? _refreshing;

  Uri uri(String path) => Uri.parse('${AppConfig.baseUrl}$path');

  // ── PETICIONES JSON ──────────────────────────────────
  Future<http.Response> get(String path) =>
      _withAuth((headers) => http.get(uri(path), headers: headers));

  Future<http.Response> post(String path, [Object? body]) => _withAuth(
        (headers) => http.post(uri(path), headers: headers, body: jsonEncode(body ?? {})),
      );

  Future<http.Response> delete(String path) =>
      _withAuth((headers) => http.delete(uri(path), headers: headers));

  /// Envía una petición armada por [build] (streaming o multipart).
  /// [build] se llama de nuevo si hay que reintentar tras renovar el token.
  /// El llamador debe cerrar [client] cuando termine de leer la respuesta.
  Future<http.StreamedResponse> send(
    http.Client client,
    http.BaseRequest Function(Map<String, String> authHeaders) build,
  ) async {
    Future<http.StreamedResponse> intento() async {
      final request = build(await _authHeaders());
      return client.send(request).timeout(AppConfig.requestTimeout);
    }

    try {
      var res = await intento();
      if (res.statusCode == 401) {
        await res.stream.drain<void>();
        if (await _refreshOrThrow()) {
          res = await intento();
        }
        if (res.statusCode == 401) {
          await res.stream.drain<void>();
          _sessionExpired();
          throw const SessionExpiredException();
        }
      }
      return res;
    } on ApiException {
      rethrow;
    } catch (e) {
      throw networkError(e);
    }
  }

  // ── INTERNOS ─────────────────────────────────────────
  Future<Map<String, String>> _authHeaders() async {
    final token = await _tokens.getAccessToken();
    return {
      'Content-Type': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
  }

  Future<http.Response> _withAuth(
    Future<http.Response> Function(Map<String, String> headers) call,
  ) async {
    try {
      var res = await call(await _authHeaders()).timeout(AppConfig.requestTimeout);
      if (res.statusCode == 401 && await _refreshOrThrow()) {
        res = await call(await _authHeaders()).timeout(AppConfig.requestTimeout);
      }
      if (res.statusCode == 401) {
        _sessionExpired();
        throw const SessionExpiredException();
      }
      return res;
    } on ApiException {
      rethrow;
    } catch (e) {
      throw networkError(e);
    }
  }

  /// true si se renovó; false si el refresh token ya no sirve.
  /// Si falla la red lanza [ApiException] (la sesión NO se da por expirada).
  Future<bool> _refreshOrThrow() async {
    final r = await _refresh();
    if (r == _Refresh.networkError) {
      throw const ApiException('Sin conexión con el servidor. Revisa tu internet.');
    }
    return r == _Refresh.ok;
  }

  /// Renueva el access token. Si varias peticiones fallan a la vez,
  /// solo se hace una renovación.
  Future<_Refresh> _refresh() async {
    if (_refreshing != null) return _refreshing!.future;
    final completer = Completer<_Refresh>();
    _refreshing = completer;
    try {
      final refresh = await _tokens.getRefreshToken();
      if (refresh == null || refresh.isEmpty) {
        completer.complete(_Refresh.invalid);
      } else {
        final res = await http
            .post(
              uri('/api/auth/refresh/'),
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode({'refresh': refresh}),
            )
            .timeout(AppConfig.requestTimeout);
        if (res.statusCode == 200) {
          final data = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
          await _tokens.saveTokens(
            access: data['access'] as String,
            refresh: data['refresh'] as String?, // ROTATE_REFRESH_TOKENS
          );
          completer.complete(_Refresh.ok);
        } else if (res.statusCode == 400 || res.statusCode == 401) {
          completer.complete(_Refresh.invalid);
        } else {
          completer.complete(_Refresh.networkError); // 5xx: problema temporal
        }
      }
    } catch (_) {
      completer.complete(_Refresh.networkError);
    } finally {
      _refreshing = null;
    }
    return completer.future;
  }

  void _sessionExpired() => onSessionExpired?.call();

  // ── UTILIDADES ───────────────────────────────────────

  /// Decodifica un JSON de respuesta o lanza [ApiException] con el error.
  static dynamic decode(http.Response res, {Set<int> ok = const {200, 201}}) {
    if (!ok.contains(res.statusCode)) {
      throw ApiException(
        parseError(res.bodyBytes, res.statusCode),
        statusCode: res.statusCode,
      );
    }
    if (res.bodyBytes.isEmpty) return null;
    try {
      return jsonDecode(utf8.decode(res.bodyBytes));
    } catch (_) {
      throw const ApiException('Respuesta inválida del servidor.');
    }
  }

  /// Extrae un mensaje legible del cuerpo de error (DRF o HTML de nginx).
  static String parseError(List<int> bodyBytes, int statusCode) {
    try {
      final data = jsonDecode(utf8.decode(bodyBytes, allowMalformed: true));
      if (data is Map) {
        final detail = data['detail'];
        if (detail is String && detail.isNotEmpty) return detail;
        // DRF devuelve errores por campo: {"email": ["ya existe"]}
        for (final val in data.values) {
          if (val is List && val.isNotEmpty) return val.first.toString();
          if (val is String && val.isNotEmpty) return val;
        }
      } else if (data is List && data.isNotEmpty) {
        return data.first.toString();
      }
    } catch (_) {
      // No era JSON (p. ej. página HTML de error del proxy)
    }
    return switch (statusCode) {
      400 => 'Datos inválidos.',
      401 => 'Credenciales inválidas.',
      403 => 'No tienes permiso para esta acción.',
      404 => 'No encontrado.',
      413 => 'El archivo es demasiado grande.',
      429 => 'Demasiados intentos. Espera un momento e intenta de nuevo.',
      >= 500 => 'El servidor no está disponible. Intenta más tarde.',
      _ => 'Error inesperado ($statusCode).',
    };
  }

  static ApiException networkError(Object e) {
    if (e is ApiException) return e;
    if (e is TimeoutException) {
      return const ApiException('El servidor tardó demasiado en responder.');
    }
    if (e is SocketException || e is http.ClientException || e is HandshakeException) {
      return const ApiException('Sin conexión con el servidor. Revisa tu internet.');
    }
    return ApiException('Error de conexión: $e');
  }
}
