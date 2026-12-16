import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'providers/auth_provider.dart';
import 'providers/theme_provider.dart';
import 'screens/auth_screen.dart';
import 'screens/main_shell.dart';
import 'screens/splash_screen.dart';

void main() {
  runApp(const ProviderScope(child: MyApp()));
}

final _navigatorKey = GlobalKey<NavigatorState>();

class MyApp extends ConsumerWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authProvider);
    final isDark    = ref.watch(themeProvider);

    // Al cerrar sesión, expirar o eliminar la cuenta se cierran las pantallas
    // y diálogos abiertos encima (chat, drawer...) para mostrar el login.
    ref.listen<AuthState>(authProvider, (prev, next) {
      if (prev?.isAuthenticated == true && !next.isAuthenticated) {
        _navigatorKey.currentState?.popUntil((route) => route.isFirst);
      }
    });

    return MaterialApp(
      navigatorKey: _navigatorKey,
      debugShowCheckedModeBanner: false,
      theme:     _buildTheme(false), // light
      darkTheme: _buildTheme(true),  // dark
      themeMode: isDark ? ThemeMode.dark : ThemeMode.light,
      home: authState.isChecking
          ? const SplashScreen()
          : authState.isAuthenticated
              ? const MainShell()
              : const AuthScreen(),
    );
  }

  ThemeData _buildTheme(bool isDark) {
    return isDark
        ? ThemeData.dark().copyWith(
            scaffoldBackgroundColor: const Color(0xFF08110E),
            appBarTheme: const AppBarTheme(
              backgroundColor: Color(0xFF08110E),
              foregroundColor: Colors.white,
              elevation: 0,
            ),
          )
        : ThemeData.light().copyWith(
            scaffoldBackgroundColor: const Color(0xFFF4FAF6),
            appBarTheme: const AppBarTheme(
              backgroundColor: Color(0xFF047857),
              foregroundColor: Colors.white,
              elevation: 0,
            ),
          );
  }
}