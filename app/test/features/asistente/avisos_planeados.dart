// Lo que de verdad quedaría programado en el teléfono con estas tareas y
// eventos: el mismo plan que arma la app, con las preferencias de fábrica.
import 'package:matix/core/notificaciones/plan_avisos.dart';
import 'package:matix/core/notificaciones/preferencias_notif.dart';
import 'package:matix/features/avisos/application/sincronizador_avisos.dart';
import 'package:matix/features/eventos/domain/evento.dart';
import 'package:matix/features/tareas/domain/tarea.dart';

/// Cuándo suena el recordatorio de cada cosa: 'tarea:id' o 'evento:id'.
Map<String, DateTime> avisosPlaneados(
  List<Tarea> tareas,
  List<Evento> eventos,
  DateTime ahora,
) {
  const prefs = PreferenciasNotif();
  final plan = planSincronizado(
    tareas: [for (final t in tareas) tareaAviso(t)],
    eventos: ocurrenciasAviso(eventos, ahora),
    prefs: prefs,
    ahora: ahora,
  );
  return {
    for (final s in materializar(plan, prefs, ahora))
      if (RegExp('^(?:tarea|evento):').hasMatch(s.payload ?? ''))
        s.payload!: s.cuando,
  };
}
