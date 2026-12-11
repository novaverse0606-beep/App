/// Etiquetas de fecha en español, sin depender de datos de localización
/// cargados en tiempo de ejecución (son funciones puras y fáciles de probar).
abstract final class DateLabels {
  static const _weekdays = [
    'lunes',
    'martes',
    'miércoles',
    'jueves',
    'viernes',
    'sábado',
    'domingo',
  ];
  static const _months = [
    'enero',
    'febrero',
    'marzo',
    'abril',
    'mayo',
    'junio',
    'julio',
    'agosto',
    'septiembre',
    'octubre',
    'noviembre',
    'diciembre',
  ];

  static String _two(int v) => v.toString().padLeft(2, '0');

  static DateTime _day(DateTime t) => DateTime(t.year, t.month, t.day);

  /// Días de calendario entre [t] y [now] (0 = hoy, 1 = ayer).
  static int daysAgo(DateTime t, DateTime now) =>
      (_day(now).difference(_day(t)).inHours / 24)
          .round(); // tolera cambios de horario

  /// `14:05`
  static String time(DateTime t) => '${_two(t.hour)}:${_two(t.minute)}';

  /// Hora en la lista de chats: `14:05`, `Ayer`, `martes`, `03/02/26`.
  static String chatListTime(DateTime t, DateTime now) {
    final days = daysAgo(t, now);
    if (days <= 0) return time(t);
    if (days == 1) return 'Ayer';
    if (days < 7) return _weekdays[t.weekday - 1];
    return '${_two(t.day)}/${_two(t.month)}/${_two(t.year % 100)}';
  }

  /// Separador de días en una conversación.
  static String daySeparator(DateTime t, DateTime now) {
    final days = daysAgo(t, now);
    if (days <= 0) return 'Hoy';
    if (days == 1) return 'Ayer';
    if (days < 7) {
      final name = _weekdays[t.weekday - 1];
      return name[0].toUpperCase() + name.substring(1);
    }
    final base = '${t.day} de ${_months[t.month - 1]}';
    return t.year == now.year ? base : '$base de ${t.year}';
  }

  /// Subtítulo de presencia: `últ. vez hoy a las 14:05`.
  static String lastSeen(DateTime t, DateTime now) {
    final days = daysAgo(t, now);
    final at = 'a las ${time(t)}';
    if (days <= 0) return 'últ. vez hoy $at';
    if (days == 1) return 'últ. vez ayer $at';
    return 'últ. vez el ${_two(t.day)}/${_two(t.month)} $at';
  }

  /// Tiempo relativo corto: "ahora", "hace 5 min", "hace 3 h", "ayer".
  static String ago(DateTime t, DateTime now) {
    final d = now.difference(t);
    if (d.inMinutes < 1) return 'ahora';
    if (d.inHours < 1) return 'hace ${d.inMinutes} min';
    if (d.inHours < 24) return 'hace ${d.inHours} h';
    return daysAgo(t, now) == 1 ? 'ayer' : 'hace ${daysAgo(t, now)} días';
  }

  static bool sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;
}

/// Tamaño legible: `1,2 MB`.
String formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  const units = ['KB', 'MB', 'GB'];
  var value = bytes / 1024;
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  final text = value >= 10
      ? value.round().toString()
      : value.toStringAsFixed(1).replaceAll('.', ',');
  return '$text ${units[unit]}';
}
