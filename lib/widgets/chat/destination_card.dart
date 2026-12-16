// lib/widgets/chat/destination_card.dart
// Tarjeta compacta de un lugar mencionado por el bot, con acceso al mapa.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/destination_model.dart';
import '../../providers/map_focus_provider.dart';
import '../../providers/navigation_provider.dart';
import '../../theme/app_colors.dart';
import '../../utils/text_normalize.dart';
import '../destination_actions.dart';

/// Lugares de [fuentes] que existen en la BD y que el texto menciona.
List<DestinationModel> lugaresMencionados({
  required String texto,
  required List<String> fuentes,
  required Map<String, DestinationModel> porNombre,
  int maximo = 3,
}) {
  final resultado = <DestinationModel>[];
  for (final fuente in fuentes) {
    final d = porNombre[normalizar(fuente)];
    if (d == null || resultado.any((r) => r.id == d.id)) continue;
    if (mencionaNombre(texto, d.name)) resultado.add(d);
    if (resultado.length >= maximo) break;
  }
  return resultado;
}

/// Cierra el chat y muestra [destino] en la pestaña del mapa.
void abrirEnMapa(BuildContext context, WidgetRef ref, DestinationModel destino) {
  ref.read(mapFocusProvider.notifier).state = destino.id;
  ref.read(mainTabProvider.notifier).state = 1;
  Navigator.of(context).popUntil((route) => route.isFirst);
}

class DestinationCard extends ConsumerWidget {
  final DestinationModel destino;
  final bool isDark;

  const DestinationCard({super.key, required this.destino, required this.isDark});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fondo = isDark ? AppColors.darkSurfaceHigh : AppColors.lightBg;
    final texto = isDark ? AppColors.darkText : AppColors.lightText;
    final tenue = isDark ? AppColors.darkTextMuted : AppColors.lightTextMuted;
    final ubicacion = [destino.province, destino.department]
        .where((p) => p.isNotEmpty)
        .toSet()
        .join(', ');

    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Material(
        color: fondo,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => abrirEnMapa(context, ref, destino),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: AppColors.greenLight.withValues(alpha: isDark ? 0.18 : 0.35),
                width: 0.8,
              ),
            ),
            padding: const EdgeInsets.all(8),
            child: Row(
              children: [
                _Miniatura(url: destino.imageUrl),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        destino.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: texto,
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                        ),
                      ),
                      if (ubicacion.isNotEmpty)
                        Text(
                          ubicacion,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: tenue, fontSize: 12),
                        ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          if (destino.googleRating != null) ...[
                            const Icon(Icons.star_rounded,
                                size: 15, color: AppColors.gold),
                            const SizedBox(width: 2),
                            Text(
                              destino.googleRating!.toStringAsFixed(1),
                              style: TextStyle(
                                color: texto,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(width: 10),
                          ],
                          Icon(Icons.map_outlined,
                              size: 14,
                              color: isDark ? AppColors.tealLight : AppColors.teal),
                          const SizedBox(width: 3),
                          Text(
                            'Ver en el mapa',
                            style: TextStyle(
                              color: isDark ? AppColors.tealLight : AppColors.teal,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                DestinationActionIcons(destination: destino, size: 30),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Miniatura extends StatelessWidget {
  final String url;
  const _Miniatura({required this.url});

  @override
  Widget build(BuildContext context) {
    const size = 52.0;
    final placeholder = Container(
      width: size,
      height: size,
      decoration: const BoxDecoration(gradient: AppColors.brandGradient),
      child: const Icon(Icons.landscape_rounded, color: Colors.white, size: 24),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: url.isEmpty
          ? placeholder
          : Image.network(
              url,
              width: size,
              height: size,
              fit: BoxFit.cover,
              cacheWidth: 156,
              errorBuilder: (_, _, _) => placeholder,
              loadingBuilder: (_, child, progress) =>
                  progress == null ? child : placeholder,
            ),
    );
  }
}
