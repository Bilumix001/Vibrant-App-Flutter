// lib/widgets/chat/chat_composer.dart
// Barra para escribir. El botón de la derecha cambia según el estado:
//   - hay texto       → enviar
//   - sin texto       → micrófono (toque: grabar; mantener: modo conversación)
//   - grabando        → detener y enviar

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_chat_ui/flutter_chat_ui.dart';
import 'package:provider/provider.dart';

import '../../theme/app_colors.dart';

class ChatComposer extends StatefulWidget {
  final bool isDark;
  final bool isRecording;
  final bool isBusy;
  final void Function(String text) onSend;
  final VoidCallback onMicTap;
  final VoidCallback onMicLongPress;

  const ChatComposer({
    super.key,
    required this.isDark,
    required this.isRecording,
    required this.isBusy,
    required this.onSend,
    required this.onMicTap,
    required this.onMicLongPress,
  });

  @override
  State<ChatComposer> createState() => _ChatComposerState();
}

class _ChatComposerState extends State<ChatComposer> {
  final _key = GlobalKey();
  final _controller = TextEditingController();
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    _controller.addListener(() {
      final hasText = _controller.text.trim().isNotEmpty;
      if (hasText != _hasText) setState(() => _hasText = hasText);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
  }

  @override
  void didUpdateWidget(covariant ChatComposer oldWidget) {
    super.didUpdateWidget(oldWidget);
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// La lista de mensajes deja espacio según la altura de esta barra.
  void _measure() {
    if (!mounted) return;
    final box = _key.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) return;
    final safe = MediaQuery.of(context).padding.bottom;
    context.read<ComposerHeightNotifier>().setHeight(box.size.height - safe);
  }

  void _send() {
    final text = _controller.text.trim();
    if (text.isEmpty || widget.isBusy) return;
    widget.onSend(text);
    _controller.clear();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;
    final safe = MediaQuery.of(context).padding.bottom;
    final fill = isDark ? AppColors.darkSurfaceHigh : Colors.white;
    final textColor = isDark ? AppColors.darkText : AppColors.lightText;
    final hint = widget.isRecording
        ? 'Escuchando… toca ■ para enviar'
        : 'Escribe tu pregunta…';

    return Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      child: Container(
        key: _key,
        padding: EdgeInsets.fromLTRB(12, 8, 10, 8 + safe),
        decoration: BoxDecoration(
          color: isDark ? AppColors.darkBg : AppColors.lightBg,
          border: Border(
            top: BorderSide(
              color: AppColors.greenLight.withValues(alpha: isDark ? 0.12 : 0.25),
              width: 0.8,
            ),
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: TextField(
                controller: _controller,
                enabled: !widget.isRecording,
                minLines: 1,
                maxLines: 4,
                textCapitalization: TextCapitalization.sentences,
                keyboardAppearance: isDark ? Brightness.dark : Brightness.light,
                style: TextStyle(color: textColor, fontSize: 15),
                cursorColor: AppColors.greenBright,
                decoration: InputDecoration(
                  hintText: hint,
                  hintStyle: TextStyle(
                    color: widget.isRecording
                        ? Colors.redAccent.shade100
                        : (isDark ? AppColors.darkTextMuted : AppColors.lightTextMuted),
                    fontSize: 15,
                  ),
                  filled: true,
                  fillColor: fill,
                  isDense: true,
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                    borderSide: BorderSide.none,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                    borderSide: BorderSide(
                      color: AppColors.greenLight
                          .withValues(alpha: isDark ? 0.15 : 0.35),
                      width: 0.8,
                    ),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                    borderSide: const BorderSide(
                        color: AppColors.greenBright, width: 1.2),
                  ),
                  disabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                    borderSide: BorderSide(
                        color: Colors.redAccent.withValues(alpha: 0.5)),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            _ActionButton(
              mode: widget.isRecording
                  ? _Mode.stop
                  : (_hasText ? _Mode.send : _Mode.mic),
              enabled: widget.isRecording || !widget.isBusy,
              onTap: () {
                if (widget.isRecording || !_hasText) {
                  widget.onMicTap();
                } else {
                  _send();
                }
              },
              onLongPress: (!_hasText && !widget.isRecording && !widget.isBusy)
                  ? () {
                      HapticFeedback.mediumImpact();
                      widget.onMicLongPress();
                    }
                  : null,
            ),
          ],
        ),
      ),
    );
  }
}

enum _Mode { send, mic, stop }

class _ActionButton extends StatelessWidget {
  final _Mode mode;
  final bool enabled;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  const _ActionButton({
    required this.mode,
    required this.enabled,
    required this.onTap,
    required this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final isStop = mode == _Mode.stop;
    final icon = switch (mode) {
      _Mode.send => Icons.send_rounded,
      _Mode.mic  => Icons.mic_rounded,
      _Mode.stop => Icons.stop_rounded,
    };

    return Opacity(
      opacity: enabled ? 1 : 0.45,
      child: GestureDetector(
        onTap: enabled ? onTap : null,
        onLongPress: onLongPress,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: isStop
                ? LinearGradient(
                    colors: [Colors.red.shade700, Colors.red.shade400])
                : AppColors.brandGradient,
            boxShadow: [
              BoxShadow(
                color: (isStop ? Colors.red : AppColors.greenBright)
                    .withValues(alpha: 0.35),
                blurRadius: 12,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 180),
            transitionBuilder: (child, anim) =>
                ScaleTransition(scale: anim, child: child),
            child: Icon(icon,
                key: ValueKey(mode), color: Colors.white, size: 24),
          ),
        ),
      ),
    );
  }
}
