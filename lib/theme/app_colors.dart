// lib/theme/app_colors.dart
// Paleta de Vibrant. Se mantiene la base verde de siempre; la "vida" viene de
// fondos oscuros con un leve tinte verde (en vez de negro puro), un acento
// turquesa en los degradados y un dorado cálido para calificaciones y detalles.

import 'package:flutter/material.dart';

class AppColors {
  AppColors._();

  // ── Verdes de marca (sin cambios) ───────────────────
  static const greenDark   = Color(0xFF047857);
  static const greenMid    = Color(0xFF16a34a);
  static const greenBright = Color(0xFF05c46b);
  static const greenLight  = Color(0xFF34d399);
  static const greenDeep   = Color(0xFF064E3B);

  // ── Acentos nuevos ──────────────────────────────────
  static const teal      = Color(0xFF0D9488);
  static const tealLight = Color(0xFF5EEAD4);
  static const gold      = Color(0xFFF5B942);

  // ── Tema oscuro ─────────────────────────────────────
  static const darkBg          = Color(0xFF08110E);
  static const darkSurface     = Color(0xFF111D18);
  static const darkSurfaceHigh = Color(0xFF17261F);
  static const darkText        = Color(0xFFE3EFE9);
  static const darkTextMuted   = Color(0xFF8FA89D);

  // ── Tema claro ──────────────────────────────────────
  static const lightBg          = Color(0xFFF4FAF6);
  static const lightSurface     = Color(0xFFE4F4EC);
  static const lightText        = Color(0xFF1A3C2E);
  static const lightTextMuted   = Color(0xFF5F7A6E);

  // ── Degradados ──────────────────────────────────────
  /// Burbuja del usuario, botón de enviar/micrófono.
  static const brandGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [greenDark, teal],
  );

  /// Barra de navegación inferior.
  static const navGradient = LinearGradient(
    colors: [greenDark, Color(0xFF057A6B)],
  );

  /// Títulos (texto "Vibrant App").
  static const titleGradient = LinearGradient(
    colors: [greenLight, tealLight],
  );
}
