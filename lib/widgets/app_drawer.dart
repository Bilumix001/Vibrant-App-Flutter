// lib/widgets/app_drawer.dart  (NUEVO)
// Drawer lateral compartido por todas las pantallas post-login.
// Incluye: info de usuario, acceso rápido a las últimas 5 conversaciones,
// acceso al mapa, toggle de tema, cerrar sesión y eliminar cuenta.

import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/auth_provider.dart';
import '../providers/conversation_provider.dart';
import '../providers/chat_provider.dart';
import '../providers/theme_provider.dart';
import '../providers/navigation_provider.dart';
import '../models/conversation_model.dart';
import '../screens/chat_screen_new.dart';
import '../theme/app_colors.dart';

// ── PALETA ────────────────────────────────────────────
const _greenDark   = Color(0xFF047857);
const _greenMid    = Color(0xFF16a34a);
const _greenBright = Color(0xFF05c46b);
const _greenLight  = Color(0xFF34d399);

// Colores del drawer, uno por tema (basados en la paleta de la app)
class _DrawerColors {
  final Color bg;            // fondo (con desenfoque detrás)
  final double bgAlpha;
  final Color shadow;
  final Color title;         // nombre del usuario
  final Color subtitle;      // "Usuario Vibrant"
  final Color section;       // títulos de sección
  final Color pillBg;        // píldoras de conversación
  final Color pillBorder;
  final Color pillText;
  final Color muted;         // "Sin conversaciones aún"
  final Color danger;        // cerrar sesión / eliminar cuenta
  final List<Color> avatar;

  const _DrawerColors({
    required this.bg,
    required this.bgAlpha,
    required this.shadow,
    required this.title,
    required this.subtitle,
    required this.section,
    required this.pillBg,
    required this.pillBorder,
    required this.pillText,
    required this.muted,
    required this.danger,
    required this.avatar,
  });

  static const dark = _DrawerColors(
    bg:         AppColors.darkBg,
    bgAlpha:    0.88,
    shadow:     Color(0xFF000000),
    title:      AppColors.darkText,
    subtitle:   AppColors.darkTextMuted,
    section:    AppColors.greenLight,
    pillBg:     AppColors.darkSurfaceHigh,
    pillBorder: Color(0x3334D399), // greenLight 20 %
    pillText:   AppColors.darkText,
    muted:      AppColors.darkTextMuted,
    danger:     Color(0xFFFF6B6B),
    avatar:     [AppColors.greenLight, AppColors.teal],
  );

  static const light = _DrawerColors(
    bg:         AppColors.lightBg,
    bgAlpha:    0.93,
    shadow:     Color(0xFF0F3B2C),
    title:      AppColors.greenDeep,
    subtitle:   AppColors.lightTextMuted,
    section:    AppColors.greenDark,
    pillBg:     Colors.white,
    pillBorder: Color(0x8034D399), // greenLight 50 %
    pillText:   AppColors.lightText,
    muted:      AppColors.lightTextMuted,
    danger:     Color(0xFFD32F2F),
    avatar:     [AppColors.greenDark, AppColors.teal],
  );
}

class AppDrawer extends ConsumerStatefulWidget {
  const AppDrawer({super.key});

  @override
  ConsumerState<AppDrawer> createState() => _AppDrawerState();
}

class _AppDrawerState extends ConsumerState<AppDrawer> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (ref.read(conversationProvider).conversations.isEmpty) {
        ref.read(conversationProvider.notifier).load();
      }
    });
  }

  // Cierra el drawer y va a la pestaña de Conversaciones del shell principal.
  void _goToConversations(BuildContext context) {
    Navigator.pop(context); // cierra el drawer
    ref.read(mainTabProvider.notifier).state = 0;
    Navigator.of(context, rootNavigator: true)
        .popUntil((route) => route.isFirst);
  }

  // Cierra el drawer y va a la pestaña de Mapa del shell principal.
  void _goToMap(BuildContext context) {
    Navigator.pop(context);
    ref.read(mainTabProvider.notifier).state = 1;
    Navigator.of(context, rootNavigator: true)
        .popUntil((route) => route.isFirst);
  }

  // Cierra el drawer y abre una conversación específica.
  void _openConversation(BuildContext context, ConversationModel conv) {
    Navigator.pop(context);
    ref.read(chatProvider.notifier).loadConversation(conv.id);
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const ChatScreenNew()),
    ).then((_) => ref.read(conversationProvider.notifier).load());
  }

  Future<void> _confirmLogout(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Cerrar sesión'),
        content: const Text('¿Seguro que quieres cerrar sesión?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: Colors.redAccent),
            child: const Text('Cerrar sesión'),
          ),
        ],
      ),
    );
    if (confirmed == true && context.mounted) {
      await ref.read(authProvider.notifier).logout();
    }
  }

  // ── ELIMINAR CUENTA ─────────────────────────────────
  // Paso 1: advertencia. Paso 2: confirmar con la contraseña.
  Future<void> _confirmDeleteAccount(BuildContext context) async {
    final continuar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Eliminar cuenta'),
        content: const Text(
          'Se eliminarán para siempre tu cuenta, tus conversaciones y todos '
          'tus mensajes. Esta acción no se puede deshacer.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: Colors.redAccent),
            child: const Text('Continuar'),
          ),
        ],
      ),
    );
    if (continuar != true || !context.mounted) return;

    // Si se elimina, AuthNotifier cierra la sesión y main.dart vuelve al login
    await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const _DeleteAccountDialog(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark    = ref.watch(themeProvider);
    final user      = ref.watch(authProvider).user;
    final convState = ref.watch(conversationProvider);
    final last5     = convState.conversations.take(5).toList();

    final c = isDark ? _DrawerColors.dark : _DrawerColors.light;

    const drawerRadius = BorderRadius.only(
      topRight: Radius.circular(40),
      bottomRight: Radius.circular(40),
    );

    return Drawer(
      backgroundColor: Colors.transparent,
      elevation: 0,
      shape: const RoundedRectangleBorder(borderRadius: drawerRadius),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // ── SOMBRA ────────────────────────────────────
          Positioned.fill(
            child: Container(
              decoration: BoxDecoration(
                borderRadius: drawerRadius,
                boxShadow: [
                  BoxShadow(
                    color: c.shadow.withValues(alpha: isDark ? 0.45 : 0.18),
                    offset: const Offset(4, 4),
                    blurRadius: 10,
                    spreadRadius: 5,
                  ),
                ],
              ),
            ),
          ),

          // ── FONDO CON BLUR ────────────────────────────
          ClipRRect(
            borderRadius: drawerRadius,
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 32, sigmaY: 32),
              child: Container(
                color: c.bg.withValues(alpha: c.bgAlpha),
                child: SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [

                        // ── HEADER: AVATAR + NOMBRE ───────────────────
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Container(
                              width: 64,
                              height: 64,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: LinearGradient(colors: c.avatar),
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                user?.name.isNotEmpty == true
                                    ? user!.name[0].toUpperCase()
                                    : '?',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 26,
                                ),
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Usuario Vibrant',
                                    style: TextStyle(
                                      color: c.subtitle,
                                      fontSize: 13,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    user?.name ?? '',
                                    style: TextStyle(
                                      color: c.title,
                                      fontSize: 17,
                                      fontWeight: FontWeight.w700,
                                      height: 1.25,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),

                        const SizedBox(height: 32),

                        // ── NAVEGACIÓN PRINCIPAL ──────────────────────
                        Text(
                          'Navegación principal',
                          style: TextStyle(
                            color: c.section,
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 16),

                        // Conversaciones (título → tab de conversaciones)
                        GestureDetector(
                          onTap: () => _goToConversations(context),
                          child: Text(
                            'Conversaciones',
                            style: TextStyle(
                              color: c.title,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),

                        // Últimas 5 conversaciones
                        if (last5.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Text(
                              'Sin conversaciones aún',
                              style: TextStyle(
                                  color: c.muted,
                                  fontSize: 12),
                            ),
                          )
                        else
                          ...last5.map((conv) => Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: _DrawerPill(
                                  label: conv.title.isNotEmpty
                                      ? conv.title
                                      : 'Sin título',
                                  background: c.pillBg,
                                  borderColor: c.pillBorder,
                                  textColor: c.pillText,
                                  onTap: () => _openConversation(context, conv),
                                ),
                              )),

                        const SizedBox(height: 16),
                        Text(
                          'Mapa Geográfico',
                          style: TextStyle(
                            color: c.title,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 8),
                        _DrawerPill(
                          label: '¡Conoce el Perú como nunca antes!',
                          gradient: AppColors.brandGradient,
                          textColor: Colors.white,
                          onTap: () => _goToMap(context),
                        ),

                        const Spacer(),

                        // ── TEMA ───────────────────────────────────────
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Tema',
                              style: TextStyle(
                                color: isDark ? _greenLight : _greenDark,
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            // Switch reutilizado de conversations_screen.dart
                            GestureDetector(
                              onTap: () => ref
                                  .read(themeProvider.notifier)
                                  .state = !isDark,
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 300),
                                curve: Curves.easeInOut,
                                width: 50, height: 26,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(13),
                                  color: isDark
                                      ? _greenDark.withValues(alpha: 0.4)
                                      : _greenMid.withValues(alpha: 0.15),
                                  border: Border.all(
                                    color: isDark
                                        ? _greenBright.withValues(alpha: 0.5)
                                        : _greenDark.withValues(alpha: 0.4),
                                    width: 1,
                                  ),
                                ),
                                child: AnimatedAlign(
                                  duration: const Duration(milliseconds: 300),
                                  curve: Curves.easeInOut,
                                  alignment: isDark
                                      ? Alignment.centerRight
                                      : Alignment.centerLeft,
                                  child: Container(
                                    margin: const EdgeInsets.all(3),
                                    width: 20, height: 20,
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        colors: isDark
                                            ? [_greenDark, _greenBright]
                                            : [_greenLight, _greenMid],
                                      ),
                                      shape: BoxShape.circle,
                                    ),
                                    child: Icon(
                                      isDark
                                          ? Icons.dark_mode
                                          : Icons.light_mode,
                                      size: 12, color: Colors.white,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),

                        const SizedBox(height: 20),

                        // ── CERRAR SESIÓN ────────────────────────────
                        GestureDetector(
                          onTap: () => _confirmLogout(context),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'Cerrar Sesión',
                                style: TextStyle(
                                  color: c.danger,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Icon(Icons.logout, color: c.danger, size: 18),
                            ],
                          ),
                        ),

                        const SizedBox(height: 14),

                        // ── ELIMINAR CUENTA ──────────────────────────
                        GestureDetector(
                          onTap: () => _confirmDeleteAccount(context),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'Eliminar cuenta',
                                style: TextStyle(
                                  color: c.danger,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Icon(Icons.delete_forever_outlined,
                                  color: c.danger.withValues(alpha: 0.8),
                                  size: 17),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── PÍLDORA REUTILIZABLE (items de conversación / botón de mapa) ─────
class _DrawerPill extends StatelessWidget {
  final String label;
  final Color? background;
  final Gradient? gradient;
  final Color? borderColor;
  final Color textColor;
  final VoidCallback onTap;

  const _DrawerPill({
    required this.label,
    required this.textColor,
    required this.onTap,
    this.background,
    this.gradient,
    this.borderColor,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: gradient == null ? background : null,
          gradient: gradient,
          borderRadius: BorderRadius.circular(10),
          border: borderColor != null
              ? Border.all(color: borderColor!)
              : null,
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: textColor,
            fontSize: 13,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    );
  }
}

// ── DIÁLOGO: CONFIRMAR CON CONTRASEÑA ─────────────────
class _DeleteAccountDialog extends ConsumerStatefulWidget {
  const _DeleteAccountDialog();

  @override
  ConsumerState<_DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends ConsumerState<_DeleteAccountDialog> {
  final _passwordCtrl = TextEditingController();
  bool _obscure = true;
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final password = _passwordCtrl.text;
    if (password.isEmpty) {
      setState(() => _error = 'Escribe tu contraseña.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    final error = await ref.read(authProvider.notifier).deleteAccount(password);
    if (!mounted) return;
    if (error == null) {
      Navigator.pop(context, true);
    } else {
      setState(() {
        _loading = false;
        _error = error;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: const Text('Confirma con tu contraseña'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Para eliminar tu cuenta escribe tu contraseña.'),
          const SizedBox(height: 14),
          TextField(
            controller: _passwordCtrl,
            obscureText: _obscure,
            autofocus: true,
            enabled: !_loading,
            onSubmitted: (_) => _submit(),
            decoration: InputDecoration(
              labelText: 'Contraseña',
              errorText: _error,
              errorMaxLines: 3,
              suffixIcon: IconButton(
                icon: Icon(_obscure ? Icons.visibility_off : Icons.visibility),
                onPressed: () => setState(() => _obscure = !_obscure),
              ),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _loading ? null : () => Navigator.pop(context, false),
          child: const Text('Cancelar'),
        ),
        TextButton(
          onPressed: _loading ? null : _submit,
          style: TextButton.styleFrom(foregroundColor: Colors.redAccent),
          child: _loading
              ? const SizedBox(
                  width: 18, height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Eliminar definitivamente'),
        ),
      ],
    );
  }
}
