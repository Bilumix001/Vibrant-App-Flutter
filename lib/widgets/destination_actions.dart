// lib/widgets/destination_actions.dart
// Acciones de un destino: copiar coordenadas y abrir en Google Maps.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/destination_model.dart';
import '../theme/app_colors.dart';

/// "-13.163100, -72.545000"
String coordenadasDe(DestinationModel d) =>
    '${d.latitude.toStringAsFixed(6)}, ${d.longitude.toStringAsFixed(6)}';

/// Enlace universal de Google Maps (abre la app si está instalada).
Uri googleMapsUri(DestinationModel d) {
  final params = <String, String>{
    'api': '1',
    'query': '${d.latitude},${d.longitude}',
  };
  final placeId = d.googlePlaceId?.trim();
  if (placeId != null && placeId.isNotEmpty) params['query_place_id'] = placeId;
  return Uri.https('www.google.com', '/maps/search/', params);
}

Future<void> copiarCoordenadas(BuildContext context, DestinationModel d) async {
  final texto = coordenadasDe(d);
  await Clipboard.setData(ClipboardData(text: texto));
  if (!context.mounted) return;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text('Coordenadas copiadas: $texto'),
      behavior: SnackBarBehavior.floating,
      duration: const Duration(seconds: 2),
    ));
}

Future<void> abrirEnGoogleMaps(BuildContext context, DestinationModel d) async {
  var ok = false;
  try {
    ok = await launchUrl(googleMapsUri(d), mode: LaunchMode.externalApplication);
  } catch (_) {}
  if (!ok && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
      content: Text('No se pudo abrir Google Maps'),
      behavior: SnackBarBehavior.floating,
    ));
  }
}

/// Dos botones con texto, para la tarjeta de detalle.
class DestinationActionButtons extends StatelessWidget {
  final DestinationModel destination;
  final bool isDark;

  const DestinationActionButtons({
    super.key,
    required this.destination,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _Boton(
            icon: Icons.copy_rounded,
            label: 'Copiar coordenadas',
            isDark: isDark,
            onTap: () => copiarCoordenadas(context, destination),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _Boton(
            icon: Icons.directions_rounded,
            label: 'Google Maps',
            isDark: isDark,
            onTap: () => abrirEnGoogleMaps(context, destination),
          ),
        ),
      ],
    );
  }
}

class _Boton extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool isDark;
  final VoidCallback onTap;

  const _Boton({
    required this.icon,
    required this.label,
    required this.isDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = isDark ? AppColors.tealLight : AppColors.teal;
    return Material(
      color: color.withValues(alpha: isDark ? 0.10 : 0.08),
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: color.withValues(alpha: 0.45), width: 0.8),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 16, color: color),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: color,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Dos íconos redondos, para tarjetas pequeñas (sobre la foto).
class DestinationActionIcons extends StatelessWidget {
  final DestinationModel destination;
  final double size;

  const DestinationActionIcons({
    super.key,
    required this.destination,
    this.size = 30,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _Icono(
          icon: Icons.copy_rounded,
          tooltip: 'Copiar coordenadas',
          size: size,
          onTap: () => copiarCoordenadas(context, destination),
        ),
        const SizedBox(width: 6),
        _Icono(
          icon: Icons.directions_rounded,
          tooltip: 'Abrir en Google Maps',
          size: size,
          onTap: () => abrirEnGoogleMaps(context, destination),
        ),
      ],
    );
  }
}

class _Icono extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final double size;
  final VoidCallback onTap;

  const _Icono({
    required this.icon,
    required this.tooltip,
    required this.size,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.black.withValues(alpha: 0.45),
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: size,
            height: size,
            child: Icon(icon, color: Colors.white, size: size * 0.53),
          ),
        ),
      ),
    );
  }
}
