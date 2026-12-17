// lib/widgets/chat/chat_welcome.dart
// Pantalla de un chat vacío con preguntas sugeridas.

import 'package:flutter/material.dart';

import '../../theme/app_colors.dart';

const sugerenciasIniciales = [
  ('🏔️', '¿Qué ver en Cusco en 3 días?'),
  ('🏖️', 'Playas bonitas del norte del Perú'),
  ('🏛️', 'Háblame de Machu Picchu'),
  ('🍲', '¿Qué comida típica pruebo en Arequipa?'),
  ('🌿', 'Planes de naturaleza cerca de Lima'),
];

class ChatWelcome extends StatelessWidget {
  final bool isDark;
  final bool enabled;
  final void Function(String text) onSuggestion;

  const ChatWelcome({
    super.key,
    required this.isDark,
    required this.onSuggestion,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    final titulo = isDark ? AppColors.darkText : AppColors.greenDeep;
    final tenue = isDark ? AppColors.darkTextMuted : AppColors.lightTextMuted;

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 110),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: AppColors.brandGradient,
                boxShadow: [
                  BoxShadow(
                    color: AppColors.greenBright.withValues(alpha: 0.3),
                    blurRadius: 20,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: const Icon(Icons.travel_explore_rounded,
                  color: Colors.white, size: 30),
            ),
            const SizedBox(height: 18),
            Text(
              '¡Hola! Soy tu guía del Perú',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: titulo,
                fontSize: 19,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Pregúntame lo que quieras o prueba con una de estas ideas:',
              textAlign: TextAlign.center,
              style: TextStyle(color: tenue, fontSize: 13.5, height: 1.4),
            ),
            const SizedBox(height: 20),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (emoji, texto) in sugerenciasIniciales)
                  _SuggestionChip(
                    emoji: emoji,
                    text: texto,
                    isDark: isDark,
                    onTap: enabled ? () => onSuggestion(texto) : null,
                  ),
              ],
            ),
            const SizedBox(height: 22),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.mic_rounded, size: 14, color: tenue),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    'Mantén presionado el micrófono para conversar por voz',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: tenue, fontSize: 12),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SuggestionChip extends StatelessWidget {
  final String emoji;
  final String text;
  final bool isDark;
  final VoidCallback? onTap;

  const _SuggestionChip({
    required this.emoji,
    required this.text,
    required this.isDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: isDark ? AppColors.darkSurface : Colors.white,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: AppColors.greenLight.withValues(alpha: isDark ? 0.25 : 0.45),
              width: 0.8,
            ),
          ),
          child: Text(
            '$emoji  $text',
            style: TextStyle(
              color: isDark ? AppColors.darkText : AppColors.lightText,
              fontSize: 13.5,
            ),
          ),
        ),
      ),
    );
  }
}
