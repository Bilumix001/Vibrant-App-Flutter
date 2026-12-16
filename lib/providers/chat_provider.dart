import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:record/record.dart';

import '../models/message.dart';
import '../services/api_client.dart';
import '../services/audio_focus.dart';
import '../services/chat_service.dart';
import '../services/conversation_service.dart';
import '../services/stt_service.dart';
import '../services/tts_service.dart';
import '../utils/request_timer.dart';

class ChatState {
  final List<Message> messages;
  final bool isLoading;
  final bool isRecording;
  final bool isPlayingAudio;
  final String? error;
  final int? conversationId;

  const ChatState({
    this.messages       = const [],
    this.isLoading      = false,
    this.isRecording    = false,
    this.isPlayingAudio = false,
    this.error,
    this.conversationId,
  });

  ChatState copyWith({
    List<Message>? messages,
    bool? isLoading,
    bool? isRecording,
    bool? isPlayingAudio,
    Object? error          = _keep,
    Object? conversationId = _keep,
  }) {
    return ChatState(
      messages:       messages       ?? this.messages,
      isLoading:      isLoading      ?? this.isLoading,
      isRecording:    isRecording    ?? this.isRecording,
      isPlayingAudio: isPlayingAudio ?? this.isPlayingAudio,
      error:          error          == _keep ? this.error          : error          as String?,
      conversationId: conversationId == _keep ? this.conversationId : conversationId as int?,
    );
  }
}

const _keep = Object();

String _mensajeError(Object e) =>
    e is ApiException ? e.message : e.toString().replaceFirst('Exception: ', '');

class ChatNotifier extends StateNotifier<ChatState> {
  final _chatService  = ChatService();
  final _ttsService   = TtsService.instance;
  final _sttService   = SttService();
  final _convService  = ConversationService();
  final _audioPlayer  = AudioPlayer();
  final _recorder     = AudioRecorder();

  /// Cambia cada vez que se abre otra conversación: las respuestas que
  /// sigan llegando de la conversación anterior se descartan.
  int _generation = 0;
  /// Cambia cada vez que se detiene el audio: un TTS que todavía se estaba
  /// descargando ya no se reproduce (p. ej. si el usuario salió del chat).
  int _audioGen = 0;
  bool _recorderBusy = false;

  ChatNotifier() : super(const ChatState());

  // ── Carga conversación existente con sus mensajes ──
  Future<void> loadConversation(int id) async {
    final gen = ++_generation;
    await _stopAudio();
    state = ChatState(conversationId: id, isLoading: true);
    try {
      final messages = await _convService.getMessages(id);
      if (gen != _generation || !mounted) return;
      state = ChatState(conversationId: id, messages: messages);
    } catch (e) {
      if (gen != _generation || !mounted) return;
      state = ChatState(conversationId: id, error: _mensajeError(e));
    }
  }

  // ── Nueva conversación vacía ───────────────────────
  void newConversation() {
    _generation++;
    _stopAudio();
    state = const ChatState();
  }

  // ── Enviar mensaje con streaming ──────────────────────
  /// Envía [texto] y devuelve la respuesta completa del asistente,
  /// o null si falló (el error queda en `state.error`).
  Future<String?> sendMessage(String texto, {bool playTts = true}) async {
    texto = texto.trim();
    if (texto.isEmpty) {
      state = state.copyWith(isLoading: false);
      return null;
    }
    if (state.isLoading && state.messages.isNotEmpty &&
        state.messages.last.role == MessageRole.assistant &&
        state.messages.last.text.isEmpty) {
      return null; // ya hay una respuesta en curso
    }

    await _stopAudio();
    final gen = _generation;
    final timer = RequestTimer('chat_send');
    final previousConvId = state.conversationId;

    final userIndex = state.messages.length;
    state = state.copyWith(
      messages: [
        ...state.messages,
        Message(text: texto, role: MessageRole.user),
        Message(text: '', role: MessageRole.assistant),
      ],
      isLoading: true,
      error: null,
    );
    final placeholderIndex = userIndex + 1;

    final buffer = StringBuffer();
    var usarRag = false;
    var fuentes = <String>[];
    String? respuesta;

    void actualizarRespuesta(String text) {
      final updated = List<Message>.from(state.messages);
      if (placeholderIndex >= updated.length) return;
      updated[placeholderIndex] = Message(
        text:      text,
        role:      MessageRole.assistant,
        usedRag:   usarRag,
        sources:   fuentes,
        // Conserva la hora en que se hizo la pregunta
        timestamp: updated[placeholderIndex].timestamp,
      );
      state = state.copyWith(messages: updated);
    }

    try {
      await for (final event in _chatService.sendMessageStream(
        mensaje:        texto,
        conversationId: previousConvId,
      )) {
        // Otra conversación se abrió mientras llegaba la respuesta
        if (gen != _generation || !mounted) return null;

        switch (event) {
          case StreamEventMeta():
            usarRag = event.usarRag;
            fuentes = event.fuentes;
            state   = state.copyWith(conversationId: event.conversationId);
            timer.mark('meta_recibido');

          case StreamEventChunk():
            if (buffer.isEmpty) timer.mark('primer_chunk_texto');
            buffer.write(event.text);
            actualizarRespuesta(buffer.toString());

          case StreamEventDone():
            timer.mark('texto_completo');
            respuesta = event.fullText.isNotEmpty ? event.fullText : buffer.toString();
            actualizarRespuesta(respuesta);
        }
      }
    } catch (e) {
      if (gen != _generation || !mounted) return null;
      // El servidor no guarda nada si falla: se quitan pregunta y respuesta
      // y, si la conversación era nueva, se vuelve a "sin conversación".
      final msgs = List<Message>.from(state.messages);
      if (msgs.length > placeholderIndex) msgs.removeAt(placeholderIndex);
      if (msgs.length > userIndex) msgs.removeAt(userIndex);
      state = state.copyWith(
        messages:       msgs,
        isLoading:      false,
        conversationId: previousConvId,
        error:          'No se pudo enviar el mensaje: ${_mensajeError(e)}',
      );
      timer.done();
      return null;
    }

    if (!mounted) return respuesta;
    state = state.copyWith(isLoading: false);

    if (respuesta != null && playTts) {
      _playTts(respuesta, timer: timer);
    } else {
      timer.done();
    }
    return respuesta;
  }

  Future<void> _playTts(String texto, {RequestTimer? timer}) async {
    final gen = _audioGen;
    try {
      state = state.copyWith(isPlayingAudio: true);
      final path = await _ttsService.getAudioPath(texto);
      timer?.mark('tts_archivo_listo');
      if (!mounted || gen != _audioGen) return;
      await AudioFocus.claim(_audioPlayer);
      await _audioPlayer.setFilePath(path);
      timer?.mark('tts_reproduccion_iniciada');
      timer?.done();
      await _audioPlayer.play(); // termina cuando acaba o se detiene el audio
    } catch (e) {
      timer?.done();
      debugPrint('Audio no disponible: $e');
    } finally {
      if (mounted) state = state.copyWith(isPlayingAudio: false);
    }
  }

  Future<void> speakLastResponse() async {
    final ultima = state.messages
        .where((m) => m.role == MessageRole.assistant && m.text.isNotEmpty)
        .lastOrNull;
    if (ultima == null) return;
    await _playTts(ultima.text);
  }

  Future<void> stopAudio() => _stopAudio();

  Future<void> _stopAudio() async {
    _audioGen++;
    try {
      await _audioPlayer.stop();
    } catch (_) {}
    if (mounted && state.isPlayingAudio) {
      state = state.copyWith(isPlayingAudio: false);
    }
  }

  // ── Grabación (botón de micrófono) ──────────────────
  Future<void> startRecording() async {
    if (_recorderBusy || state.isRecording || state.isLoading) return;
    _recorderBusy = true;
    try {
      final status = await Permission.microphone.request();
      if (!status.isGranted) {
        state = state.copyWith(
          error: status.isPermanentlyDenied
              ? 'Permiso de micrófono denegado. Actívalo en los ajustes del teléfono.'
              : 'Permiso de micrófono denegado',
        );
        return;
      }
      await _stopAudio();
      final dir  = await getTemporaryDirectory();
      final path = '${dir.path}/recording.wav';
      await _recorder.start(
        const RecordConfig(
          encoder:     AudioEncoder.wav,
          sampleRate:  16000,
          numChannels: 1,
        ),
        path: path,
      );
      state = state.copyWith(isRecording: true, error: null);
    } catch (e) {
      state = state.copyWith(isRecording: false, error: 'No se pudo usar el micrófono');
      debugPrint('Recorder error: $e');
    } finally {
      _recorderBusy = false;
    }
  }

  Future<void> stopRecordingAndSend() async {
    if (_recorderBusy || !state.isRecording) return;
    _recorderBusy = true;
    final timer = RequestTimer('stt_flow');
    String? path;
    try {
      path = await _recorder.stop();
    } catch (e) {
      debugPrint('Recorder stop error: $e');
    } finally {
      _recorderBusy = false;
      state = state.copyWith(isRecording: false);
    }
    if (path == null) return;
    timer.mark('grabacion_detenida');

    state = state.copyWith(isLoading: true, error: null);
    final String texto;
    try {
      texto = await _sttService.transcribe(path);
      timer.mark('stt_transcripcion');
    } catch (e) {
      timer.done();
      final msg = e is ApiException && e.statusCode == 400
          ? 'No se entendió el audio. Intenta hablar más cerca del micrófono.'
          : _mensajeError(e);
      state = state.copyWith(isLoading: false, error: msg);
      return;
    }

    if (texto.isEmpty) {
      timer.done();
      state = state.copyWith(isLoading: false, error: 'No se entendió el audio.');
      return;
    }
    // sendMessage siempre deja isLoading en false al terminar
    await sendMessage(texto);
    timer.done();
  }

  /// Cancela una grabación en curso sin enviarla.
  Future<void> cancelRecording() async {
    if (!state.isRecording) return;
    try {
      await _recorder.stop(); // record 5.0 no tiene cancel(); se descarta el audio
    } catch (_) {}
    state = state.copyWith(isRecording: false);
  }

  void clearError() => state = state.copyWith(error: null);

  @override
  void dispose() {
    _generation++;
    AudioFocus.release(_audioPlayer);
    _audioPlayer.dispose();
    _recorder.dispose();
    super.dispose();
  }
}

final chatProvider = StateNotifierProvider<ChatNotifier, ChatState>(
  (ref) => ChatNotifier(),
);
