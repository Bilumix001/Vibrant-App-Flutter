// lib/screens/chat_screen_new.dart

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_chat_ui/flutter_chat_ui.dart';
import 'package:flutter_chat_core/flutter_chat_core.dart';

import '../providers/chat_provider.dart';
import '../models/message.dart' as app_models;
import '../features/conversational/conversational_controller.dart' as conv_ctrl;
import '../features/conversational/conversational_overlay.dart';
import '../features/conversational/message_audio_button.dart';
import '../providers/theme_provider.dart';
import '../providers/onboarding_provider.dart';
import '../providers/map_focus_provider.dart';
import '../theme/app_colors.dart';
import '../utils/date_labels.dart';
import '../widgets/chat/chat_composer.dart';
import '../widgets/chat/chat_welcome.dart';
import '../widgets/chat/destination_card.dart';
import '../widgets/conversational_tooltip.dart';

// ── PALETA ────────────────────────────────────────────
const _bg           = AppColors.darkBg;
const _surface      = AppColors.darkSurface;
const _greenDark    = AppColors.greenDark;
const _greenMid     = AppColors.greenMid;
const _greenBright  = AppColors.greenBright;
const _greenLight   = AppColors.greenLight;
const _bgLight      = AppColors.lightBg;
const _surfaceLight = AppColors.lightSurface;

// ── TEMAS ─────────────────────────────────────────────
ChatTheme _chatTheme(bool isDark) => ChatTheme(
  colors: isDark
      ? ChatColors.dark().copyWith(
          primary:              _greenDark,
          surface:              _bg,
          surfaceContainer:     _surface,
          surfaceContainerHigh: Colors.transparent,
          surfaceContainerLow:  _greenDark.withValues(alpha: 0.25),
          onPrimary:            Colors.white,
          onSurface:            AppColors.darkText,
        )
      : ChatColors.light().copyWith(
          primary:              _greenMid,
          surface:              _bgLight,
          surfaceContainer:     _surfaceLight,
          surfaceContainerHigh: const Color(0xFFBBF7D0),
          onPrimary:            Colors.white,
          onSurface:            AppColors.lightText,
        ),
  typography: ChatTypography.standard(),
  shape: const BorderRadius.all(Radius.circular(18)),
);

ThemeData _appTheme(bool isDark) => isDark
    ? ThemeData.dark().copyWith(
        scaffoldBackgroundColor: _bg,
        appBarTheme: const AppBarTheme(
          backgroundColor: _bg,
          foregroundColor: Colors.white,
          elevation: 0,
          systemOverlayStyle: SystemUiOverlayStyle(
            statusBarColor:          Colors.transparent,
            statusBarBrightness:     Brightness.dark,
            statusBarIconBrightness: Brightness.light,
          ),
        ),
      )
    : ThemeData.light().copyWith(
        scaffoldBackgroundColor: _bgLight,
        appBarTheme: const AppBarTheme(
          backgroundColor: AppColors.greenDark,
          foregroundColor: Colors.white,
          elevation: 0,
          systemOverlayStyle: SystemUiOverlayStyle(
            statusBarColor:          Colors.transparent,
            statusBarBrightness:     Brightness.light,
            statusBarIconBrightness: Brightness.dark,
          ),
        ),
      );

// ── PANTALLA ──────────────────────────────────────────
class ChatScreenNew extends ConsumerStatefulWidget {
  const ChatScreenNew({super.key});

  @override
  ConsumerState<ChatScreenNew> createState() => _ChatScreenNewState();
}

class _ChatScreenNewState extends ConsumerState<ChatScreenNew> {
  late final InMemoryChatController _chatController;
  late final conv_ctrl.ConversationalController _convCtrl;
  late final ChatNotifier _chatNotifier;
  static const _currentUserId = 'user';

  int _syncedCount = 0;
  Future<void> _syncQueue = Future.value();
  ProviderSubscription<ChatState>? _chatSub;

  final Map<int, String> _msgIdByIndex = {};

  @override
  void initState() {
    super.initState();
    _chatController = InMemoryChatController();
    _convCtrl     = ref.read(conv_ctrl.conversationalProvider.notifier);
    _chatNotifier = ref.read(chatProvider.notifier);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      final initial = ref.read(chatProvider).messages;
      if (initial.isNotEmpty) _syncMessages(initial);

      _chatSub = ref.listenManual<ChatState>(chatProvider, (prev, next) {
        // La lista se redujo o se reinició: reconstruir todo
        if (next.messages.length < _syncedCount) {
          _resetAndSync(next.messages);
          return;
        }

        if (next.messages.length > _syncedCount) {
          _syncMessages(next.messages);
        } else if (prev != null &&
            next.messages.isNotEmpty &&
            prev.messages.isNotEmpty &&
            next.messages.last.role == app_models.MessageRole.assistant &&
            next.messages.last.text != prev.messages.last.text) {
          final text = next.messages.last.text;
          // En la misma cola que las inserciones: nunca se actualiza una
          // burbuja que todavía no se insertó (antes podía pisar la del usuario)
          _enqueue(() => _updateLastAssistantMessage(text));
        }
      });
    });
  }

  @override
  void dispose() {
    _chatSub?.close();
    // Al salir del chat no se sigue escuchando el micrófono en segundo plano
    _convCtrl.stop();
    _chatNotifier.cancelRecording();
    // Ni la respuesta en curso ni un audio pendiente siguen sonando fuera del chat
    _chatNotifier.stopAudio();
    _chatController.dispose();
    super.dispose();
  }

  /// Encola una tarea sobre el controlador del chat. Un error en una tarea
  /// no bloquea las siguientes.
  Future<void> _enqueue(Future<void> Function() task) {
    _syncQueue = _syncQueue.then((_) async {
      if (!mounted) return;
      try {
        await task();
      } catch (e) {
        debugPrint('Chat sync error: $e');
      }
    });
    return _syncQueue;
  }

  void _syncMessages(List<app_models.Message> messages) {
    _enqueue(() => _doSync(messages));
  }

  Future<void> _doSync(List<app_models.Message> messages) async {
    final pending = messages.skip(_syncedCount).toList();
    for (final msg in pending) {
      if (!mounted) break;
      final id = 'msg_${_syncedCount}_${DateTime.now().microsecondsSinceEpoch}';
      await _chatController.insertMessage(
        Message.text(
          id:        id,
          authorId:  msg.role == app_models.MessageRole.user ? 'user' : 'assistant',
          text:      msg.text,
          createdAt: msg.timestamp,
        ),
      );
      _msgIdByIndex[_syncedCount] = id;
      _syncedCount++;
    }
  }

  Future<void> _resetAndSync(List<app_models.Message> messages) {
    return _enqueue(() async {
      await _chatController.setMessages([]);
      _msgIdByIndex.clear();
      _syncedCount = 0;
      await _doSync(messages);
    });
  }

  Future<void> _updateLastAssistantMessage(String text) async {
    if (_syncedCount == 0) return;

    final lastIndex = _syncedCount - 1;
    final id = _msgIdByIndex[lastIndex];
    if (id == null) return;

    try {
      final currentMessages = _chatController.messages;
      if (lastIndex >= currentMessages.length) return;

      final oldMessage = currentMessages[lastIndex];

      final updatedMessage = Message.text(
        id:        id,
        authorId:  'assistant',
        text:      text,
        createdAt: DateTime.now(),
      );

      await _chatController.updateMessage(oldMessage, updatedMessage);
    } catch (e) {
      debugPrint('updateMessage error: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final chatState      = ref.watch(chatProvider);
    final notifier       = ref.read(chatProvider.notifier);
    final isDark         = ref.watch(themeProvider);
    final convState      = ref.watch(conv_ctrl.conversationalProvider);
    final convCtrl       = ref.read(conv_ctrl.conversationalProvider.notifier);
    final onboardingSeen = ref.watch(onboardingProvider);
    final isConvActive   = convState.isActive;
    // Errores del chat o del modo conversación (p. ej. permiso de micrófono)
    final errorMsg       = chatState.error ?? convState.error;
    final porNombre      = ref.watch(destinationsByNameProvider);
    final bottomSafe     = MediaQuery.of(context).padding.bottom;

    return Theme(
      data: _appTheme(isDark),
      child: Scaffold(

        // ── APP BAR ──────────────────────────────────────
        appBar: PreferredSize(
          preferredSize: const Size.fromHeight(kToolbarHeight),
          child: Container(
            decoration: isDark
                ? BoxDecoration(
                    color: _bg,
                    border: Border(
                      bottom: BorderSide(
                        color: _greenDark.withValues(alpha: 0.35),
                        width: 0.8,
                      ),
                    ),
                  )
                : const BoxDecoration(gradient: AppColors.brandGradient),
            child: AppBar(
              backgroundColor: Colors.transparent,
              elevation: 0,
              title: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 7, height: 7,
                    margin: const EdgeInsets.only(right: 8),
                    decoration: BoxDecoration(
                      color: _greenBright,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: _greenBright.withValues(alpha: 0.7),
                          blurRadius: 6, spreadRadius: 1,
                        ),
                      ],
                    ),
                  ),
                  ShaderMask(
                    shaderCallback: (b) => (isDark
                            ? AppColors.titleGradient
                            : const LinearGradient(
                                colors: [Colors.white, Color(0xFFD1FAE5)]))
                        .createShader(b),
                    child: const Text(
                      'Vibrant App',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 19,
                        color: Colors.white,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                ],
              ),
              centerTitle: true,
              actions: [
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 300),
                  child: chatState.isPlayingAudio
                      ? Padding(
                          key: const ValueKey('audio'),
                          padding: const EdgeInsets.only(right: 6),
                          child: Icon(Icons.graphic_eq_rounded,
                              color: _greenLight, size: 20),
                        )
                      : const SizedBox.shrink(key: ValueKey('no-audio')),
                ),
              ],
            ),
          ),
        ),

        // ── BODY ─────────────────────────────────────────
        body: Stack(
          children: [

            // ── CHAT ───────────────────────────────────────
            Chat(
              currentUserId: _currentUserId,
              chatController: _chatController,
              resolveUser: (id) async => id == 'user'
                  ? const User(id: 'user',      name: 'Tú')
                  : const User(id: 'assistant', name: 'Asistente'),
              onMessageSend: (text) => notifier.sendMessage(text),
              theme: _chatTheme(isDark),
              backgroundColor: isDark ? _bg : _bgLight,
              builders: Builders(
                composerBuilder: (context) => ChatComposer(
                  isDark:      isDark,
                  isRecording: chatState.isRecording,
                  isBusy:      chatState.isLoading,
                  onSend:      (text) => notifier.sendMessage(text),
                  onMicTap: () async {
                    if (chatState.isRecording) {
                      await notifier.stopRecordingAndSend();
                    } else {
                      await notifier.startRecording();
                    }
                  },
                  onMicLongPress: () => convCtrl.start(),
                ),
                emptyChatListBuilder: (context) => ChatWelcome(
                  isDark:       isDark,
                  enabled:      !chatState.isLoading,
                  onSuggestion: (text) => notifier.sendMessage(text),
                ),
                textMessageBuilder: (
                  context,
                  message,
                  messageIndex, {
                  required bool isSentByMe,
                  MessageGroupStatus? groupStatus,
                }) {
                  final isAssistant = !isSentByMe;
                  final parts = message.id.split('_');
                  final idx   = parts.length >= 2 ? int.tryParse(parts[1]) : null;
                  final appMsg = (idx != null && idx < chatState.messages.length)
                      ? chatState.messages[idx]
                      : null;
                  final hora = appMsg?.timestamp ?? message.createdAt;

                  // Separador "Hoy" / "Ayer" / fecha al cambiar de día
                  final anterior = (idx != null && idx > 0 &&
                          idx - 1 < chatState.messages.length)
                      ? chatState.messages[idx - 1].timestamp
                      : null;
                  final mostrarDia = hora != null &&
                      (idx == 0 || (anterior != null && !mismoDia(anterior, hora)));

                  final enCurso = chatState.isLoading &&
                      idx == chatState.messages.length - 1;

                  final lugares = (isAssistant && appMsg != null && !enCurso)
                      ? lugaresMencionados(
                          texto:     appMsg.text,
                          fuentes:   appMsg.sources,
                          porNombre: porNombre,
                        )
                      : const [];

                  final textColor = isSentByMe
                      ? Colors.white
                      : (isDark ? AppColors.darkText : AppColors.lightText);
                  final horaColor = isSentByMe
                      ? Colors.white.withValues(alpha: 0.7)
                      : (isDark ? AppColors.darkTextMuted : AppColors.lightTextMuted);

                  final bubbleRadius = BorderRadius.only(
                    topLeft:     const Radius.circular(18),
                    topRight:    const Radius.circular(18),
                    bottomLeft:  Radius.circular(isSentByMe ? 18 : 4),
                    bottomRight: Radius.circular(isSentByMe ? 4 : 18),
                  );

                  final horaText = hora == null
                      ? const SizedBox.shrink()
                      : Text(
                          horaCorta(hora),
                          style: TextStyle(color: horaColor, fontSize: 11),
                        );

                  final bubble = Align(
                    alignment: isSentByMe
                        ? Alignment.centerRight
                        : Alignment.centerLeft,
                    child: Container(
                      constraints: BoxConstraints(
                        maxWidth: MediaQuery.of(context).size.width *
                            (lugares.isEmpty ? 0.75 : 0.82),
                      ),
                      margin: EdgeInsets.only(
                        top:    3,
                        bottom: 3,
                        left:   isSentByMe ? 56 : 10,
                        right:  isSentByMe ? 10 : 40,
                      ),
                      decoration: BoxDecoration(
                        gradient: isSentByMe ? AppColors.brandGradient : null,
                        color: isSentByMe
                            ? null
                            : (isDark ? _surface : Colors.white),
                        borderRadius: bubbleRadius,
                        boxShadow: [
                          BoxShadow(
                            color: (isSentByMe ? _greenBright : Colors.black)
                                .withValues(alpha: isDark ? 0.22 : 0.08),
                            blurRadius: 10,
                            offset: const Offset(0, 3),
                          ),
                        ],
                        border: isSentByMe
                            ? null
                            : Border.all(
                                color: _greenLight.withValues(
                                    alpha: isDark ? 0.14 : 0.30),
                                width: 0.8,
                              ),
                      ),
                      padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
                      child: Column(
                        crossAxisAlignment: isSentByMe
                            ? CrossAxisAlignment.end
                            : CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            message.text,
                            style: TextStyle(
                              color: textColor,
                              fontSize: 15,
                              height: 1.45,
                            ),
                          ),
                          for (final lugar in lugares)
                            DestinationCard(destino: lugar, isDark: isDark),
                          const SizedBox(height: 6),
                          if (isAssistant)
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (appMsg != null &&
                                    appMsg.text.isNotEmpty &&
                                    !chatState.isLoading) ...[
                                  MessageAudioButton(
                                    text:   appMsg.text,
                                    isDark: isDark,
                                  ),
                                  const SizedBox(width: 10),
                                ],
                                horaText,
                              ],
                            )
                          else
                            horaText,
                        ],
                      ),
                    ),
                  );

                  if (!mostrarDia) return bubble;
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _DaySeparator(label: etiquetaDia(hora), isDark: isDark),
                      bubble,
                    ],
                  );
                },
              ),
            ),

            // ── INDICADOR "ESCRIBIENDO" ─────────────────────
            if (chatState.isLoading)
              Positioned(
                bottom: 80 + bottomSafe,
                left: 0, right: 0,
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0.0, end: 1.0),
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOut,
                  builder: (context, value, child) => Opacity(
                    opacity: value,
                    child: Transform.translate(
                      offset: Offset(0, 8 * (1 - value)),
                      child: child,
                    ),
                  ),
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 9),
                      decoration: BoxDecoration(
                        color: isDark ? _surface : Colors.white,
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(
                          color: _greenDark.withValues(alpha: 0.45),
                          width: 0.8,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: _greenBright.withValues(alpha: 0.18),
                            blurRadius: 16, offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _TypingDots(isDark: isDark),
                          const SizedBox(width: 10),
                          Text(
                            'Escribiendo',
                            style: TextStyle(
                              color: isDark
                                  ? _greenLight.withValues(alpha: 0.9)
                                  : const Color(0xFF047857),
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 0.3,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),

            // ── TOOLTIP ONBOARDING ──────────────────────────
            if (!onboardingSeen && !isConvActive)
              Positioned(
                bottom: 74 + bottomSafe,
                right: 0,
                child: ConversationalTooltip(isDark: isDark),
              ),

            // ── OVERLAY CONVERSACIONAL ──────────────────────
            const ConversationalOverlay(),

            // ── BANNER DE ERROR ─────────────────────────────
            AnimatedPositioned(
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeOutCubic,
              top: errorMsg != null ? 10 : -80,
              left: 16, right: 16,
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 250),
                opacity: errorMsg != null ? 1.0 : 0.0,
                child: Material(
                  color: Colors.transparent,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 11),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1A0000),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: Colors.red.shade800.withValues(alpha: 0.7),
                        width: 0.8,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.red.withValues(alpha: 0.15),
                          blurRadius: 12,
                        ),
                      ],
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.error_outline,
                            color: Colors.redAccent, size: 16),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            errorMsg ?? '',
                            style: const TextStyle(
                              color: Colors.white70, fontSize: 13,
                            ),
                          ),
                        ),
                        GestureDetector(
                          onTap: () {
                            notifier.clearError();
                            convCtrl.clearError();
                          },
                          child: const Icon(Icons.close,
                              color: Colors.white38, size: 17),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── SEPARADOR DE DÍA ──────────────────────────────────
class _DaySeparator extends StatelessWidget {
  final String label;
  final bool isDark;
  const _DaySeparator({required this.label, required this.isDark});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          decoration: BoxDecoration(
            color: isDark ? AppColors.darkSurfaceHigh : AppColors.lightSurface,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: isDark ? AppColors.darkTextMuted : AppColors.lightTextMuted,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

// ── PUNTOS "ESCRIBIENDO" ──────────────────────────────
class _TypingDots extends StatefulWidget {
  final bool isDark;
  const _TypingDots({required this.isDark});

  @override
  State<_TypingDots> createState() => _TypingDotsState();
}

class _TypingDotsState extends State<_TypingDots>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final List<Animation<double>> _anims;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat();
    _anims = List.generate(3, (i) {
      final start = i * 0.2;
      return Tween<double>(begin: 0.3, end: 1.0).animate(
        CurvedAnimation(
          parent: _ctrl,
          curve: Interval(start, start + 0.4, curve: Curves.easeInOut),
        ),
      );
    });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, child) => Row(
        mainAxisSize: MainAxisSize.min,
        children: List.generate(3, (i) {
          final op = _anims[i].value;
          return Container(
            margin: const EdgeInsets.symmetric(horizontal: 2),
            width: 5, height: 5,
            decoration: BoxDecoration(
              color: _greenBright.withValues(alpha: op),
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: _greenBright.withValues(alpha: op * 0.6),
                  blurRadius: 6,
                ),
              ],
            ),
          );
        }),
      ),
    );
  }
}