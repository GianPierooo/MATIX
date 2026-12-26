// Lo que de verdad quedaría programado en el teléfono con estas tareas y
// eventos: el mismo plan que arma la app, con las preferencias de fábrica.
import 'package:matix/core/comandos/fechas_es.dart' show ahoraLima;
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
      // La primera vez que suena (no la insistencia de lo Urgente).
      if (s.grupo != kGrupoInsiste &&
          RegExp('^(?:tarea|evento):').hasMatch(s.payload ?? ''))
        s.payload!: s.cuando,
  };
}

/// Lo que diría el resumen de cada mañana, por día del mes (Lima).
Map<int, String> resumenPlaneado(
  List<Tarea> tareas,
  List<Evento> eventos,
  DateTime ahora,
) => {
  for (final s in planSincronizado(
    tareas: [for (final t in tareas) tareaAviso(t)],
    eventos: ocurrenciasAviso(eventos, ahora),
    prefs: const PreferenciasNotif(),
    ahora: ahora,
  ))
    if (s.payload == 'manana') ahoraLima(s.cuando).day: s.cuerpo,
};
