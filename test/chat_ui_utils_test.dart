import 'package:demo/models/destination_model.dart';
import 'package:demo/utils/date_labels.dart';
import 'package:demo/utils/text_normalize.dart';
import 'package:demo/widgets/chat/destination_card.dart';
import 'package:demo/widgets/destination_actions.dart';
import 'package:flutter_test/flutter_test.dart';

DestinationModel _dest(int id, String name) => DestinationModel.fromJson({
      'id': id,
      'name': name,
      'latitude': -13.16,
      'longitude': -72.54,
    });

void main() {
  group('normalizar', () {
    test('quita tildes, signos y mayúsculas', () {
      expect(normalizar('¡Kuélap, Amazonas!'), 'kuelap amazonas');
      expect(normalizar('Ñaña'), 'nana');
    });

    test('mencionaNombre busca la frase completa', () {
      expect(mencionaNombre('Visita Machu Picchu.', 'Machu Picchu'), isTrue);
      expect(mencionaNombre('Visita Machupicchito', 'Machu Picchu'), isFalse);
      expect(mencionaNombre('El Kuélap es...', 'Kuelap'), isTrue);
    });
  });

  group('fechas', () {
    final ahora = DateTime(2026, 12, 16, 10);
    test('Hoy, Ayer y fecha', () {
      expect(etiquetaDia(DateTime(2026, 12, 16, 1), ahora: ahora), 'Hoy');
      expect(etiquetaDia(DateTime(2026, 12, 15, 23), ahora: ahora), 'Ayer');
      expect(etiquetaDia(DateTime(2026, 3, 2), ahora: ahora), '2 mar');
      expect(etiquetaDia(DateTime(2025, 3, 2), ahora: ahora), '2 mar 2025');
    });
    test('hora corta', () {
      expect(horaCorta(DateTime(2026, 1, 1, 9, 5)), '09:05');
    });
  });

  group('lugaresMencionados', () {
    final porNombre = {
      normalizar('Machu Picchu'): _dest(1, 'Machu Picchu'),
      normalizar('Kuélap'): _dest(2, 'Kuélap'),
      normalizar('Choquequirao'): _dest(3, 'Choquequirao'),
    };

    test('solo los lugares que el texto menciona', () {
      final r = lugaresMencionados(
        texto: 'Te recomiendo Machu Picchu y también Kuelap.',
        fuentes: ['Machu Picchu', 'Choquequirao', 'Kuélap', 'No existe'],
        porNombre: porNombre,
      );
      expect(r.map((d) => d.id), [1, 2]);
    });

    test('sin fuentes no hay tarjetas', () {
      expect(
        lugaresMencionados(texto: 'Machu Picchu', fuentes: const [], porNombre: porNombre),
        isEmpty,
      );
    });
  });

  group('acciones de destino', () {
    test('coordenadas y enlace de Google Maps', () {
      final d = _dest(1, 'Machu Picchu');
      expect(coordenadasDe(d), '-13.160000, -72.540000');
      final uri = googleMapsUri(d);
      expect(uri.host, 'www.google.com');
      expect(uri.queryParameters['query'], '-13.16,-72.54');
      expect(uri.queryParameters.containsKey('query_place_id'), isFalse);
    });
  });
}
