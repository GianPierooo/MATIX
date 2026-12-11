/// El párrafo del resumen de la mañana, armado sin IA con lo que hay hoy.
String parrafoManana({
  required int eventos,
  required int tareas,
  String? importante,
  String? pago,
}) {
  String n(int x, String uno, String varios) =>
      x == 1 ? '1 $uno' : '$x $varios';
  final partes = <String>[];
  if (eventos == 0 && tareas == 0) {
    partes.add('Hoy tienes el día libre en la agenda.');
  } else if (eventos == 0) {
    partes.add('Hoy tienes ${n(tareas, 'tarea', 'tareas')}.');
  } else if (tareas == 0) {
    partes.add('Hoy tienes ${n(eventos, 'evento', 'eventos')}.');
  } else {
    partes.add(
      'Hoy tienes ${n(eventos, 'evento', 'eventos')} y '
      '${n(tareas, 'tarea', 'tareas')}.',
    );
  }
  if (importante != null) partes.add('Lo más importante: $importante.');
  if (pago != null) partes.add('Y no olvides: $pago.');
  return partes.join(' ');
}

/// Tareas que cerraste el día anterior (fecha de Lima).
int cerradasAyer(Iterable<DateTime?> completadasEn, DateTime hoyLima) {
  final ayer = DateTime(hoyLima.year, hoyLima.month, hoyLima.day - 1);
  return completadasEn.where((c) {
    if (c == null) return false;
    final l = c.toUtc().subtract(const Duration(hours: 5));
    return l.year == ayer.year && l.month == ayer.month && l.day == ayer.day;
  }).length;
}
