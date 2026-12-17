import 'dart:convert';

import 'package:demo/services/api_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

void main() {
  group('parseError', () {
    test('usa detail de DRF', () {
      final body = utf8.encode('{"detail":"La contraseña es incorrecta."}');
      expect(ApiClient.parseError(body, 400), 'La contraseña es incorrecta.');
    });

    test('usa el primer error por campo', () {
      final body = utf8.encode('{"password":["Esta contraseña es demasiado común."]}');
      expect(ApiClient.parseError(body, 400), 'Esta contraseña es demasiado común.');
    });

    test('no falla con páginas HTML del proxy', () {
      final body = utf8.encode('<html><body>502 Bad Gateway</body></html>');
      expect(ApiClient.parseError(body, 502), contains('servidor no está disponible'));
    });
  });

  test('decode lanza ApiException con el mensaje del servidor', () {
    final res = http.Response.bytes(utf8.encode('{"detail":"No encontrado."}'), 404);
    expect(
      () => ApiClient.decode(res),
      throwsA(isA<ApiException>()
          .having((e) => e.message, 'message', 'No encontrado.')
          .having((e) => e.statusCode, 'statusCode', 404)),
    );
  });

  test('decode acepta 204 sin cuerpo', () {
    expect(ApiClient.decode(http.Response('', 204), ok: const {204}), isNull);
  });
}
