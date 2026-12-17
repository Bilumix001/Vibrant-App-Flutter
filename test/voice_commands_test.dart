import 'package:demo/features/conversational/voice_commands.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('reconoce órdenes de salida', () {
    for (final frase in [
      'Salir', 'adiós', 'Adiós, gracias', 'terminar la conversación',
      'chao', 'ya, salir por favor', 'Hasta luego, adiós',
    ]) {
      expect(isExitCommand(frase), isTrue, reason: frase);
    }
  });

  test('no corta preguntas que contienen esas palabras', () {
    for (final frase in [
      '¿A qué hora debo salir para Machu Picchu?',
      'cómo determinar el mejor mes para viajar',
      'quiero salir de Lima el fin de semana',
      '¿Cuándo termina la temporada de lluvias?',
      'hola',
      '',
    ]) {
      expect(isExitCommand(frase), isFalse, reason: frase);
    }
  });
}
