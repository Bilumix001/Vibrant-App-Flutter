// lib/providers/map_focus_provider.dart
// Destino que el mapa debe mostrar al abrirse (p. ej. desde una tarjeta del
// chat). El mapa lo selecciona y vuelve a dejarlo en null.

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/destination_model.dart';
import '../utils/text_normalize.dart';
import 'destination_provider.dart';

final mapFocusProvider = StateProvider<int?>((ref) => null);

/// Destinos indexados por nombre normalizado, para encontrar los lugares
/// que menciona el bot.
final destinationsByNameProvider = Provider<Map<String, DestinationModel>>((ref) {
  final lista = ref.watch(destinationProvider.select((s) => s.destinations));
  final mapa = <String, DestinationModel>{};
  for (final d in lista) {
    final clave = normalizar(d.name);
    final actual = mapa[clave];
    // Si hay nombres repetidos, gana el mejor calificado
    if (clave.isNotEmpty &&
        (actual == null || (d.googleRating ?? 0) > (actual.googleRating ?? 0))) {
      mapa[clave] = d;
    }
  }
  return mapa;
});
