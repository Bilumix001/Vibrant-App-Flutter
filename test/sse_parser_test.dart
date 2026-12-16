import 'dart:convert';

import 'package:demo/services/sse_parser.dart';
import 'package:flutter_test/flutter_test.dart';

Stream<List<int>> _chunks(List<List<int>> parts) => Stream.fromIterable(parts);

void main() {
  test('decodifica tildes partidas entre dos paquetes', () async {
    final bytes = utf8.encode('data: {"type":"chunk","text":"Cañón en Áncash"}\n\n');
    // Corta en medio de la "ñ" (2 bytes en UTF-8)
    final corte = utf8.encode('data: {"type":"chunk","text":"Ca').length + 1;
    final eventos = await parseSse(
      _chunks([bytes.sublist(0, corte), bytes.sublist(corte)]),
    ).toList();
    expect(eventos.single['text'], 'Cañón en Áncash');
  });

  test('varios eventos en un paquete y uno repartido en varios', () async {
    final eventos = await parseSse(_chunks([
      utf8.encode('data: {"type":"meta","conversation_id":7}\n\ndata: {"type":"chu'),
      utf8.encode('nk","text":"Hola"}\n'),
      utf8.encode('\ndata: {"type":"done","full_text":"Hola"}\n\n'),
    ])).toList();
    expect(eventos.map((e) => e['type']), ['meta', 'chunk', 'done']);
    expect(eventos[0]['conversation_id'], 7);
  });

  test('acepta el último evento sin línea vacía final y CRLF', () async {
    final eventos = await parseSse(_chunks([
      utf8.encode('data: {"type":"chunk","text":"a"}\r\n\r\ndata: {"type":"done","full_text":"a"}'),
    ])).toList();
    expect(eventos.map((e) => e['type']), ['chunk', 'done']);
  });

  test('ignora comentarios y otras líneas SSE', () async {
    final eventos = await parseSse(_chunks([
      utf8.encode(': ping\nevent: message\ndata: {"type":"chunk","text":"x"}\n\n'),
    ])).toList();
    expect(eventos.single['text'], 'x');
  });
}
