import 'package:just_audio/just_audio.dart';

/// Garantiza que solo suene un audio a la vez en la app
/// (chat, modo conversacional y botones de cada mensaje).
class AudioFocus {
  AudioFocus._();

  static AudioPlayer? _current;

  /// Detiene el audio que esté sonando en otro reproductor.
  static Future<void> claim(AudioPlayer player) async {
    final previous = _current;
    _current = player;
    if (previous != null && !identical(previous, player)) {
      try {
        await previous.stop();
      } catch (_) {
        // El reproductor anterior pudo haberse liberado
      }
    }
  }

  static void release(AudioPlayer player) {
    if (identical(_current, player)) _current = null;
  }
}
