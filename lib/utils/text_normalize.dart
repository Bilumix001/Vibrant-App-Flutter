// lib/utils/text_normalize.dart

const _acentos = {
  'á': 'a', 'à': 'a', 'ä': 'a', 'â': 'a',
  'é': 'e', 'è': 'e', 'ë': 'e', 'ê': 'e',
  'í': 'i', 'ì': 'i', 'ï': 'i', 'î': 'i',
  'ó': 'o', 'ò': 'o', 'ö': 'o', 'ô': 'o',
  'ú': 'u', 'ù': 'u', 'ü': 'u', 'û': 'u',
  'ñ': 'n', 'ç': 'c',
};

final _noAlfanumerico = RegExp(r'[^a-z0-9]+');

/// Minúsculas, sin tildes ni signos y con espacios simples
/// (igual que `normalize()` del backend).
String normalizar(String texto) {
  final buffer = StringBuffer();
  for (final c in texto.toLowerCase().split('')) {
    buffer.write(_acentos[c] ?? c);
  }
  return buffer.toString().replaceAll(_noAlfanumerico, ' ').trim();
}

/// true si [nombre] aparece como frase completa dentro de [texto].
bool mencionaNombre(String texto, String nombre) {
  final n = normalizar(nombre);
  if (n.isEmpty) return false;
  return ' ${normalizar(texto)} '.contains(' $n ');
}
