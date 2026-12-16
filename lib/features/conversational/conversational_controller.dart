// lib/features/conversational/conversational_controller.dart

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:record/record.dart';

import '../../providers/chat_provider.dart';
import '../../services/api_client.dart';
import '../../services/audio_focus.dart';
import '../../services/stt_service.dart';
import '../../services/tts_service.dart';
import 'conversational_state.dart';
import 'voice_commands.dart';

/// Resultado de una ronda de escucha.
class _Escucha {
  final String path;
  final bool huboVoz;
  const _Escucha(this.path, this.huboVoz);
}

class ConversationalController extends StateNotifier<ConversationalState> {
  final Ref _ref;
  final _ttsService  = TtsService.instance;
  final _sttService  = SttService();
  final _audioPlayer = AudioPlayer();
  final _recorder    = AudioRecorder();

  bool _running       = false;
  bool _stopRequested = false;
  Completer<void>? _interrupcion;

  // ── CONFIGURACIÓN DE SILENCIO ─────────────────────────
  // silenceThresholdDb: nivel por debajo del cual se considera silencio.
  //   Ambiente silencioso → -45.0 · Ambiente con ruido → -35.0
  // silenceDuration: cuánto silencio continuo (tras hablar) para parar.
  // maxRecordingSeconds: límite absoluto de una grabación.
  static const double _silenceThresholdDb  = -40.0;
  static const int    _silenceDurationMs   = 2000;
  static const int    _maxRecordingSeconds = 20;
  // Tiempo mínimo antes de detectar silencio (para empezar a hablar)
  static const int    _minRecordingMs      = 1500;
  // Rondas seguidas sin voz antes de cerrar el modo por inactividad
  static const int    _maxRondasSinVoz     = 3;
  // Errores seguidos (red/servidor) antes de cerrar el modo
  static const int    _maxFallos           = 3;

  ConversationalController(this._ref) : super(const ConversationalState());

  // ── API PÚBLICA ───────────────────────────────────────

  Future<void> start() async {
    if (_running) return;
    _running       = true;
    _stopRequested = false;
    try {
      // El botón de micrófono del chat y este modo no pueden grabar a la vez
      final chat = _ref.read(chatProvider.notifier);
      await chat.cancelRecording();
      await chat.stopAudio();
      state = const ConversationalState(status: ConversationalStatus.listening);
      await _loop();
    } catch (e) {
      debugPrint('Modo conversacional: $e');
      await _finalizar(error: 'El modo conversación se detuvo por un error.');
    } finally {
      _running = false;
    }
  }

  Future<void> stop() => _finalizar();

  /// Botón de micrófono del overlay:
  ///   - mientras el asistente habla → lo interrumpe y vuelve a escuchar
  ///   - mientras escucha → silencia / reactiva el micrófono
  Future<void> onMicPressed() async {
    switch (state.status) {
      case ConversationalStatus.speaking:
        _interrumpir();
      case ConversationalStatus.listening:
        try {
          if (state.muted) {
            await _recorder.resume();
            state = state.copyWith(muted: false);
          } else {
            await _recorder.pause();
            state = state.copyWith(muted: true);
          }
        } catch (e) {
          debugPrint('Mute error: $e');
        }
      case ConversationalStatus.processing:
      case ConversationalStatus.idle:
        break;
    }
  }

  void clearError() => state = state.copyWith(error: null);

  // ── LOOP PRINCIPAL ────────────────────────────────────

  Future<void> _loop() async {
    var rondasSinVoz = 0;
    var fallos = 0;

    while (!_stopRequested) {
      final escucha = await _listen();
      if (_stopRequested) return;
      if (escucha == null) {
        // Sin permiso o micrófono no disponible (el error ya está en el estado)
        await _finalizar(error: state.error ?? 'No se pudo usar el micrófono.');
        return;
      }

      if (!escucha.huboVoz) {
        if (++rondasSinVoz >= _maxRondasSinVoz) {
          await _finalizar(error: 'Modo conversación finalizado por inactividad.');
          return;
        }
        continue;
      }
      rondasSinVoz = 0;

      state = state.copyWith(status: ConversationalStatus.processing);

      // 1. Voz → texto
      final String transcripcion;
      try {
        transcripcion = await _sttService.transcribe(escucha.path);
      } on ApiException catch (e) {
        if (_stopRequested) return;
        if (e.statusCode == 400) {
          // No se entendió: se vuelve a escuchar sin contar como fallo
          state = state.copyWith(error: 'No te entendí, ¿puedes repetirlo?');
          continue;
        }
        if (++fallos >= _maxFallos) {
          await _finalizar(error: e.message);
          return;
        }
        continue;
      }
      if (_stopRequested) return;
      if (transcripcion.isEmpty) continue;
      state = state.copyWith(error: null);

      // 2. Comando de salida por voz ("adiós", "salir", ...)
      if (isExitCommand(transcripcion)) {
        await _finalizar();
        return;
      }

      // 3. Texto → respuesta (se muestra en el chat)
      final respuesta = await _ref
          .read(chatProvider.notifier)
          .sendMessage(transcripcion, playTts: false);
      if (_stopRequested) return;

      if (respuesta == null || respuesta.isEmpty) {
        // El error se muestra en el chat; NO se repite una respuesta vieja
        if (++fallos >= _maxFallos) {
          await _finalizar(error: 'No se pudo obtener respuesta del servidor.');
          return;
        }
        continue;
      }
      fallos = 0;

      // 4. Respuesta → voz
      final interrumpido = await _speak(respuesta);
      if (_stopRequested) return;
      if (!interrumpido) {
        await Future.delayed(const Duration(milliseconds: 350));
      }
    }
  }

  // ── ESCUCHAR CON DETECCIÓN DE SILENCIO ───────────────

  Future<_Escucha?> _listen() async {
    final permission = await Permission.microphone.request();
    if (!permission.isGranted) {
      state = state.copyWith(
        error: permission.isPermanentlyDenied
            ? 'Permiso de micrófono denegado. Actívalo en los ajustes del teléfono.'
            : 'Permiso de micrófono denegado',
      );
      return null;
    }

    await _audioPlayer.stop();
    state = state.copyWith(status: ConversationalStatus.listening, muted: false);

    final dir  = await getTemporaryDirectory();
    final path = '${dir.path}/conv_recording.wav';

    try {
      await _recorder.start(
        const RecordConfig(
          encoder:     AudioEncoder.wav,
          sampleRate:  16000,
          numChannels: 1,
        ),
        path: path,
      );
      final huboVoz = await _recordUntilSilence();
      await _recorder.stop();
      return _Escucha(path, huboVoz);
    } catch (e) {
      debugPrint('Recorder error: $e');
      state = state.copyWith(error: 'No se pudo usar el micrófono.');
      return null;
    }
  }

  /// Graba hasta detectar silencio sostenido después de que el usuario habló.
  /// Devuelve si se detectó voz. Mientras el micrófono está silenciado no
  /// corre el tiempo límite.
  Future<bool> _recordUntilSilence() async {
    const checkInterval = Duration(milliseconds: 100);
    const silenceChecks = _silenceDurationMs ~/ 100;
    var deadline = DateTime.now().add(const Duration(seconds: _maxRecordingSeconds));

    var silenceCount  = 0;
    var voiceDetected = false;

    // Fase 1: tiempo para empezar a hablar
    await Future.delayed(const Duration(milliseconds: _minRecordingMs));

    // Fase 2: detección activa
    while (!_stopRequested && DateTime.now().isBefore(deadline)) {
      await Future.delayed(checkInterval);

      if (state.muted) {
        silenceCount = 0;
        deadline = DateTime.now().add(const Duration(seconds: _maxRecordingSeconds));
        continue;
      }

      final double db;
      try {
        db = (await _recorder.getAmplitude()).current;
      } catch (e) {
        // Sin lectura de amplitud: se graba hasta el límite y se envía
        debugPrint('Amplitude error: $e');
        while (!_stopRequested && DateTime.now().isBefore(deadline)) {
          await Future.delayed(checkInterval);
        }
        return true;
      }

      if (db > _silenceThresholdDb) {
        voiceDetected = true;
        silenceCount  = 0;
      } else if (voiceDetected && ++silenceCount >= silenceChecks) {
        break; // silencio sostenido después de hablar
      }
    }
    return voiceDetected;
  }

  // ── HABLAR ────────────────────────────────────────────

  /// Reproduce la respuesta. Devuelve true si el usuario la interrumpió.
  Future<bool> _speak(String texto) async {
    state = state.copyWith(status: ConversationalStatus.speaking);
    final interrupcion = Completer<void>();
    _interrupcion = interrupcion;
    try {
      final path = await _ttsService.getAudioPath(texto);
      if (_stopRequested || interrupcion.isCompleted) return true;

      await AudioFocus.claim(_audioPlayer);
      await _audioPlayer.setFilePath(path);
      unawaited(_audioPlayer.play());

      await Future.any([
        _audioPlayer.playerStateStream.firstWhere(
          (s) =>
              s.processingState == ProcessingState.completed ||
              s.processingState == ProcessingState.idle,
        ),
        interrupcion.future,
      ]);
      await _audioPlayer.stop();
      return interrupcion.isCompleted;
    } catch (e) {
      debugPrint('TTS error: $e');
      return false;
    } finally {
      _interrupcion = null;
    }
  }

  void _interrumpir() {
    final c = _interrupcion;
    if (c != null && !c.isCompleted) c.complete();
  }

  // ── FIN ───────────────────────────────────────────────

  Future<void> _finalizar({String? error}) async {
    _stopRequested = true;
    _interrumpir();
    try {
      await _audioPlayer.stop();
    } catch (_) {}
    try {
      if (await _recorder.isRecording() || await _recorder.isPaused()) {
        await _recorder.stop();
      }
    } catch (_) {}
    if (mounted) state = ConversationalState(error: error);
  }

  @override
  void dispose() {
    _stopRequested = true;
    _interrumpir();
    AudioFocus.release(_audioPlayer);
    _audioPlayer.dispose();
    _recorder.dispose();
    super.dispose();
  }
}

// ── PROVIDER ──────────────────────────────────────────
final conversationalProvider =
    StateNotifierProvider<ConversationalController, ConversationalState>(
  (ref) => ConversationalController(ref),
);
