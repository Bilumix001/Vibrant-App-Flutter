import 'dart:io';

import 'package:http/http.dart' as http;

import 'api_client.dart';

class SttService {
  final _api = ApiClient.instance;

  /// Transcribe un WAV. Lanza [ApiException] (400 si no se entendió el audio).
  Future<String> transcribe(String audioPath) async {
    // Se lee una vez: si hay que reintentar tras renovar el token,
    // se arma otra petición con los mismos bytes.
    final bytes  = await File(audioPath).readAsBytes();
    final client = http.Client();
    try {
      final streamed = await _api.send(client, (headers) {
        final request = http.MultipartRequest('POST', _api.uri('/api/stt/'));
        final auth = headers['Authorization'];
        if (auth != null) request.headers['Authorization'] = auth;
        request.files.add(
          http.MultipartFile.fromBytes('audio', bytes, filename: 'audio.wav'),
        );
        return request;
      });

      final res  = await http.Response.fromStream(streamed);
      final data = ApiClient.decode(res) as Map<String, dynamic>;
      return (data['texto'] as String? ?? '').trim();
    } finally {
      client.close();
    }
  }
}
