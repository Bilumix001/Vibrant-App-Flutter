import 'dart:async';
import 'dart:convert';

/// Convierte un stream de bytes SSE (`data: {...}\n\n`) en los objetos JSON
/// de cada evento.
///
/// Decodifica UTF-8 de forma incremental: una "á" o "ñ" partida entre dos
/// paquetes TCP ya no provoca un FormatException.
Stream<Map<String, dynamic>> parseSse(Stream<List<int>> bytes) async* {
  final dataLines = <String>[];

  Map<String, dynamic>? flush() {
    if (dataLines.isEmpty) return null;
    final payload = dataLines.join('\n');
    dataLines.clear();
    final decoded = jsonDecode(payload);
    return decoded is Map<String, dynamic> ? decoded : null;
  }

  await for (final line in bytes.transform(utf8.decoder).transform(const LineSplitter())) {
    if (line.isEmpty) {
      // Línea vacía = fin del evento
      final event = flush();
      if (event != null) yield event;
    } else if (line.startsWith('data:')) {
      var value = line.substring(5);
      if (value.startsWith(' ')) value = value.substring(1);
      dataLines.add(value);
    }
    // Otras líneas (comentarios ":", "event:", "id:") se ignoran
  }

  // Evento final sin línea vacía de cierre
  final last = flush();
  if (last != null) yield last;
}
