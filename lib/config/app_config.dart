class AppConfig {
  // Emulador Android con backend local:
  //   static const String baseUrl = 'http://10.0.2.2:8000';
  // Teléfono en la misma red que el backend local:
  //   static const String baseUrl = 'http://192.168.x.x:8000';
  //
  // Producción. El servidor aún no tiene dominio ni HTTPS: el tráfico va sin
  // cifrar. Android lo permite solo para esta IP (ver
  // android/app/src/main/res/xml/network_security_config.xml).
  // Cuando haya dominio, cambiar a https://dominio y quitar esa excepción.
  static const String baseUrl = 'http://54.90.138.139';

  /// Tiempo máximo para peticiones normales.
  static const Duration requestTimeout = Duration(seconds: 25);

  /// Tiempo máximo sin recibir datos en un streaming (chat o audio).
  static const Duration streamIdleTimeout = Duration(seconds: 60);
}
