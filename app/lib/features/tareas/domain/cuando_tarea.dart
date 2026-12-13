/// Atajos de "Cuándo" del formulario de tarea: Hoy, Mañana, el próximo
/// viernes (o sábado si hoy es viernes) y Sin fecha. Trabajan con la hora de
/// pared de Lima: el formulario les pasa horaLima() (contenedor UTC, ver
/// echas_es.dart), así un teléfono en otra zona igual propone las 9:00 de
/// Lima. Devuelven fechas con la misma marca (UTC o local) que reciben.

const _dias = [
  'Lunes',
  'Martes',
  'Miércoles',
  'Jueves',
  'Viernes',
  'Sábado',
  'Domingo',
];

/// El día de la semana que ofrece el tercer chip: el próximo viernes; si
/// hoy es viernes o sábado, el próximo lunes.
DateTime diaAtajo(DateTime ahora) {
  final hoy = _como(ahora, ahora.year, ahora.month, ahora.day);
  final finde =
      ahora.weekday == DateTime.friday || ahora.weekday == DateTime.saturday;
  final destino = finde ? DateTime.monday : DateTime.friday;
  var d = (destino - ahora.weekday) % 7;
  if (d == 0) d = 7;
  return _como(ahora, hoy.year, hoy.month, hoy.day + d);
}

String nombreDia(DateTime d) => _dias[d.weekday - 1];

/// La fecha con hora para el día [dia]: conserva la hora de [previa] o usa
/// las 9:00. Si así quedaría en el pasado (hoy ya pasó esa hora), la deja
/// para la próxima hora en punto, sin pasar de las 23:59.
DateTime fechaCuando(DateTime dia, DateTime ahora, {DateTime? previa}) {
  final h = previa?.hour ?? 9;
  final m = previa?.minute ?? 0;
  final f = _como(ahora, dia.year, dia.month, dia.day, h, m);
  if (f.isAfter(ahora)) return f;
  final siguiente = _como(
    ahora,
    ahora.year,
    ahora.month,
    ahora.day,
    ahora.hour + 1,
  );
  if (siguiente.day != dia.day) {
    return _como(ahora, dia.year, dia.month, dia.day, 23, 59);
  }
  return siguiente;
}

/// Una fecha con la misma marca que [ref] (UTC para la pared de Lima).
DateTime _como(DateTime ref, int y, int mo, int d, [int h = 0, int mi = 0]) =>
    ref.isUtc ? DateTime.utc(y, mo, d, h, mi) : DateTime(y, mo, d, h, mi);
