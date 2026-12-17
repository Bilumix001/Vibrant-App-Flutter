// Detección de comandos de voz del modo conversacional.

const _exitWords = {'salir', 'terminar', 'termina', 'adios', 'chao', 'chau', 'finalizar'};

const _relleno = {
  'por', 'favor', 'ya', 'bueno', 'gracias', 'muchas', 'ok', 'okay', 'vale',
  'eso', 'es', 'todo', 'la', 'el', 'conversacion', 'modo', 'del', 'de', 'y',
  'hasta', 'luego', 'pronto',
};

String _normalizar(String texto) {
  const con = 'áéíóúüñ';
  const sin = 'aeiouun';
  var t = texto.toLowerCase();
  for (var i = 0; i < con.length; i++) {
    t = t.replaceAll(con[i], sin[i]);
  }
  return t.replaceAll(RegExp(r'[^a-z\s]'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
}

/// True si la frase es una orden para salir ("adiós", "salir por favor",
/// "terminar la conversación"), pero no si es una pregunta que solo
/// contiene la palabra ("¿a qué hora debo salir para Machu Picchu?").
bool isExitCommand(String transcripcion) {
  final palabras = _normalizar(transcripcion).split(' ').where((p) => p.isNotEmpty).toList();
  if (palabras.isEmpty || palabras.length > 5) return false;
  final tieneSalida = palabras.any(_exitWords.contains);
  final soloRelleno = palabras.every((p) => _exitWords.contains(p) || _relleno.contains(p));
  return tieneSalida && soloRelleno;
}
