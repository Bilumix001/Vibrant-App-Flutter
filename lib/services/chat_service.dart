import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config/app_config.dart';
import '../models/chat_response.dart';
import 'api_client.dart';
import 'sse_parser.dart';

class ChatService {
  final _api = ApiClient.instance;

  // ── RESPUESTA COMPLETA ──────────────────────────────
  Future<ChatResponse> sendMessage({
    required String mensaje,
    int? conversationId,
  }) async {
    final body = <String, dynamic>{'mensaje': mensaje};
    if (conversationId != null) body['conversation_id'] = conversationId;

    final res = await _api.post('/api/chat/', body);
    return ChatResponse.fromJson(ApiClient.decode(res) as Map<String, dynamic>);
  }

  // ── STREAMING ─────────────────────────────────────────
  /// Devuelve un Stream de eventos SSE:
  ///   - StreamEventMeta  → conversation_id, fuentes, usar_rag
  ///   - StreamEventChunk → fragmento de texto
  ///   - StreamEventDone  → texto completo final
  ///
  /// Lanza [ApiException] si el servidor informa un error o si la conexión
  /// se corta antes del evento `done`.
  Stream<StreamEvent> sendMessageStream({
    required String mensaje,
    int? conversationId,
  }) async* {
    final body = <String, dynamic>{'mensaje': mensaje};
    if (conversationId != null) body['conversation_id'] = conversationId;

    final client = http.Client();
    try {
      final streamed = await _api.send(client, (headers) {
        return http.Request('POST', _api.uri('/api/chat/stream/'))
          ..headers.addAll(headers)
          ..headers['Accept'] = 'text/event-stream'
          ..body = jsonEncode(body);
      });

      if (streamed.statusCode != 200) {
        final bytes = await streamed.stream.toBytes();
        throw ApiException(
          ApiClient.parseError(bytes, streamed.statusCode),
          statusCode: streamed.statusCode,
        );
      }

      var terminado = false;
      final eventos = parseSse(
        streamed.stream.timeout(AppConfig.streamIdleTimeout),
      );

      await for (final data in eventos) {
        switch (data['type']) {
          case 'meta':
            yield StreamEventMeta(
              conversationId: (data['conversation_id'] as num).toInt(),
              usarRag:        data['usar_rag'] == true,
              fuentes: (data['fuentes'] as List?)
                      ?.map((e) => e.toString())
                      .toList() ??
                  const [],
            );
          case 'chunk':
            yield StreamEventChunk(text: data['text'] as String? ?? '');
          case 'done':
            terminado = true;
            yield StreamEventDone(fullText: data['full_text'] as String? ?? '');
          case 'error':
            throw ApiException(
              data['detail']?.toString() ?? 'Error al generar la respuesta.',
            );
        }
      }

      if (!terminado) {
        throw const ApiException('La conexión se interrumpió antes de terminar la respuesta.');
      }
    } on ApiException {
      rethrow;
    } on FormatException {
      throw const ApiException('Respuesta inválida del servidor.');
    } catch (e) {
      throw ApiClient.networkError(e);
    } finally {
      client.close();
    }
  }
}

// ── MODELOS DE EVENTOS ────────────────────────────────
sealed class StreamEvent {}

class StreamEventMeta extends StreamEvent {
  final int conversationId;
  final bool usarRag;
  final List<String> fuentes;
  StreamEventMeta({
    required this.conversationId,
    required this.usarRag,
    required this.fuentes,
  });
}

class StreamEventChunk extends StreamEvent {
  final String text;
  StreamEventChunk({required this.text});
}

class StreamEventDone extends StreamEvent {
  final String fullText;
  StreamEventDone({required this.fullText});
}
