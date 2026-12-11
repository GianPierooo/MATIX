/// Atajos de "Cuándo" del formulario de tarea: Hoy, Mañana, el próximo
/// viernes (o sábado si hoy es viernes) y Sin fecha. Trabajan con la hora de
/// pared del teléfono (Lima).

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
  final hoy = DateTime(ahora.year, ahora.month, ahora.day);
  final finde =
      ahora.weekday == DateTime.friday || ahora.weekday == DateTime.saturday;
  final destino = finde ? DateTime.monday : DateTime.friday;
  var d = (destino - ahora.weekday) % 7;
  if (d == 0) d = 7;
  return DateTime(hoy.year, hoy.month, hoy.day + d);
}

String nombreDia(DateTime d) => _dias[d.weekday - 1];

/// La fecha con hora para el día [dia]: conserva la hora de [previa] o usa
/// las 9:00. Si así quedaría en el pasado (hoy ya pasó esa hora), la deja
/// para la próxima hora en punto, sin pasar de las 23:59.
DateTime fechaCuando(DateTime dia, DateTime ahora, {DateTime? previa}) {
  final h = previa?.hour ?? 9;
  final m = previa?.minute ?? 0;
  final f = DateTime(dia.year, dia.month, dia.day, h, m);
  if (f.isAfter(ahora)) return f;
  final siguiente = DateTime(
    ahora.year,
    ahora.month,
    ahora.day,
    ahora.hour + 1,
  );
  if (siguiente.day != dia.day) {
    return DateTime(dia.year, dia.month, dia.day, 23, 59);
  }
  return siguiente;
}
