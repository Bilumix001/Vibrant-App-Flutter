// lib/services/tts_service.dart

import 'dart:io';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../config/app_config.dart';
import 'api_client.dart';

/// Descarga el audio MP3 de una respuesta. Instancia única: la caché se
/// comparte en toda la app.
class TtsService {
  TtsService._();
  static final TtsService instance = TtsService._();

  /// Máximo de audios guardados en caché.
  static const _maxCached = 30;

  final _api = ApiClient.instance;
  // LinkedHashMap mantiene el orden de inserción → el primero es el más antiguo
  final Map<String, String> _cache = {};
  final Map<String, Future<String>> _inFlight = {};
  int _counter = 0;

  /// Ruta local del MP3 para [texto]. Reutiliza la caché y evita descargas
  /// duplicadas si se pide el mismo texto dos veces a la vez.
  Future<String> getAudioPath(String texto) async {
    final cached = _cache[texto];
    if (cached != null) {
      if (await File(cached).exists()) return cached;
      _cache.remove(texto);
    }
    final pending = _inFlight[texto];
    if (pending != null) return pending;

    final future = _download(texto);
    _inFlight[texto] = future;
    try {
      return await future;
    } finally {
      _inFlight.remove(texto);
    }
  }

  Future<String> _download(String texto) async {
    final dir  = await getTemporaryDirectory();
    // Nombre único: hashCode puede repetirse entre textos distintos
    final path = '${dir.path}/tts_${DateTime.now().microsecondsSinceEpoch}_${_counter++}.mp3';
    final file = File(path);
    final client = http.Client();
    IOSink? sink;

    try {
      final streamed = await _api.send(client, (headers) {
        return http.Request('POST', _api.uri('/api/tts/?stream=true'))
          ..headers.addAll(headers)
          ..headers['Accept'] = 'audio/mpeg'
          ..body = jsonEncode({'texto': texto});
      });

      if (streamed.statusCode != 200) {
        final bytes = await streamed.stream.toBytes();
        throw ApiException(
          ApiClient.parseError(bytes, streamed.statusCode),
          statusCode: streamed.statusCode,
        );
      }

      sink = file.openWrite();
      var total = 0;
      await for (final chunk in streamed.stream.timeout(AppConfig.streamIdleTimeout)) {
        total += chunk.length;
        sink.add(chunk);
      }
      await sink.flush();
      await sink.close();
      sink = null;

      // Si el servidor falló a mitad, el stream llega vacío
      if (total == 0) {
        throw const ApiException('No se pudo generar el audio.');
      }

      _cache[texto] = path;
      _trimCache();
      return path;
    } catch (e) {
      await sink?.close();
      if (await file.exists()) await file.delete();
      debugPrint('[TTS] Error: $e');
      throw ApiClient.networkError(e);
    } finally {
      client.close();
    }
  }

  void _trimCache() {
    while (_cache.length > _maxCached) {
      final oldest = _cache.keys.first;
      final path = _cache.remove(oldest);
      if (path != null) {
        File(path).delete().catchError((_) => File(path));
      }
    }
  }

  Future<void> clearCache() async {
    final paths = _cache.values.toList();
    _cache.clear();
    for (final path in paths) {
      try {
        final f = File(path);
        if (await f.exists()) await f.delete();
      } catch (_) {}
    }
  }
}
