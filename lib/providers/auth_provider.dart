import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/conversational/conversational_controller.dart';
import '../models/user_model.dart';
import '../services/api_client.dart';
import '../services/auth_service.dart';
import '../services/tts_service.dart';
import 'chat_provider.dart';
import 'conversation_provider.dart';
import 'destination_provider.dart';

// ── ESTADO ───────────────────────────────────────────
class AuthState {
  final UserModel? user;
  final bool isLoading;
  final bool isChecking; // verificando sesión al arrancar
  final String? error;
  final String? notice;  // mensaje informativo (p. ej. cuenta eliminada)

  const AuthState({
    this.user,
    this.isLoading  = false,
    this.isChecking = true,
    this.error,
    this.notice,
  });

  bool get isAuthenticated => user != null;

  AuthState copyWith({
    UserModel? user,
    bool? isLoading,
    bool? isChecking,
    Object? error = _keep,
    bool clearUser = false,
  }) {
    return AuthState(
      user:       clearUser ? null : (user ?? this.user),
      isLoading:  isLoading  ?? this.isLoading,
      isChecking: isChecking ?? this.isChecking,
      error:      error == _keep ? this.error : error as String?,
      notice:     null,
    );
  }
}

const _keep = Object();

String _mensaje(Object e) =>
    e is ApiException ? e.message : e.toString().replaceFirst('Exception: ', '');

// ── NOTIFIER ─────────────────────────────────────────
class AuthNotifier extends StateNotifier<AuthState> {
  final Ref _ref;
  final _authService = AuthService();

  AuthNotifier(this._ref) : super(const AuthState()) {
    ApiClient.onSessionExpired = _onSessionExpired;
    _checkSession();
  }

  // Verifica si hay token guardado al arrancar la app
  Future<void> _checkSession() async {
    try {
      if (!await _authService.hasSession()) {
        state = state.copyWith(isChecking: false);
        return;
      }
    } catch (_) {
      // Almacenamiento seguro no disponible
      state = state.copyWith(isChecking: false);
      return;
    }
    try {
      final user = await _authService.getMe();
      state = state.copyWith(user: user, isChecking: false);
    } on SessionExpiredException {
      await _authService.clearTokens();
      state = state.copyWith(isChecking: false);
    } catch (_) {
      // Sin conexión o servidor caído: NO se cierra la sesión.
      // Se entra con el último perfil guardado; las peticiones mostrarán el error.
      UserModel? cached;
      try {
        cached = await _authService.cachedUser();
      } catch (_) {}
      state = state.copyWith(user: cached, isChecking: false);
    }
  }

  Future<void> login({
    required String email,
    required String password,
  }) async {
    state = state.copyWith(isLoading: true, error: null);
    try {
      final user = await _authService.login(email: email, password: password);
      _resetUserData();
      state = state.copyWith(user: user, isLoading: false);
    } catch (e) {
      state = state.copyWith(isLoading: false, error: _mensaje(e));
    }
  }

  Future<void> register({
    required String email,
    required String name,
    required String password,
  }) async {
    state = state.copyWith(isLoading: true, error: null);
    try {
      final user = await _authService.register(
        email: email, name: name, password: password,
      );
      _resetUserData();
      state = state.copyWith(user: user, isLoading: false);
    } catch (e) {
      state = state.copyWith(isLoading: false, error: _mensaje(e));
    }
  }

  Future<void> logout() async {
    await _ref.read(conversationalProvider.notifier).stop();
    await _authService.logout();
    _resetUserData();
    state = const AuthState(isChecking: false);
  }

  /// Elimina la cuenta y todos sus datos. Devuelve el mensaje de error,
  /// o null si se eliminó correctamente (y la sesión queda cerrada).
  Future<String?> deleteAccount(String password) async {
    try {
      await _ref.read(conversationalProvider.notifier).stop();
      await _authService.deleteAccount(password);
    } catch (e) {
      return _mensaje(e);
    }
    _resetUserData();
    state = const AuthState(
      isChecking: false,
      notice: 'Tu cuenta y todos tus datos fueron eliminados.',
    );
    return null;
  }

  void clearError() => state = state.copyWith(error: null);

  void _onSessionExpired() {
    if (!mounted || state.user == null) return;
    _authService.clearTokens();
    _resetUserData();
    state = const AuthState(
      isChecking: false,
      error: 'Tu sesión expiró. Inicia sesión de nuevo.',
    );
  }

  /// Borra de memoria los datos del usuario anterior (chat, lista, mapa, audio).
  void _resetUserData() {
    _ref.invalidate(conversationalProvider);
    _ref.invalidate(chatProvider);
    _ref.invalidate(conversationProvider);
    _ref.invalidate(destinationProvider);
    TtsService.instance.clearCache();
  }

  @override
  void dispose() {
    if (ApiClient.onSessionExpired == _onSessionExpired) {
      ApiClient.onSessionExpired = null;
    }
    super.dispose();
  }
}

// ── PROVIDER ─────────────────────────────────────────
final authProvider = StateNotifierProvider<AuthNotifier, AuthState>(
  (ref) => AuthNotifier(ref),
);
