// lib/utils/date_labels.dart

const _meses = [
  'ene', 'feb', 'mar', 'abr', 'may', 'jun',
  'jul', 'ago', 'sep', 'oct', 'nov', 'dic',
];

/// "14:05"
String horaCorta(DateTime t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

bool mismoDia(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// "Hoy", "Ayer", "12 dic" o "12 dic 2025".
String etiquetaDia(DateTime t, {DateTime? ahora}) {
  final n = ahora ?? DateTime.now();
  final dia = DateTime.utc(t.year, t.month, t.day);
  final hoy = DateTime.utc(n.year, n.month, n.day);
  final diff = hoy.difference(dia).inDays;
  if (diff == 0) return 'Hoy';
  if (diff == 1) return 'Ayer';
  final base = '${t.day} ${_meses[t.month - 1]}';
  return t.year == n.year ? base : '$base ${t.year}';
}
