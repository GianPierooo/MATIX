/// Un proyecto visto como meta ("hito con pasos") para Mis metas
/// (Revision_Apartados §2). Puro: el provider le pasa la acción siguiente y
/// la hora. Las habilidades (`esSkill`) no entran: METAS las vuelve metas
/// de hábito.
library;

import 'package:flutter/widgets.dart';

import '../../../core/comandos/fechas_es.dart';
import '../../metas/domain/resumen_meta.dart';
import 'proyecto.dart';

/// Los proyectos de trabajo activos y en pausa como metas (los terminados
/// no se listan). `siguientes` = id de tarea → título.
List<ResumenMeta> proyectosComoMetas(
  List<Proyecto> proyectos, {
  required Map<String, String> siguientes,
  required DateTime ahora,
  WidgetBuilder Function(Proyecto p)? abrir,
}) => [
  for (final p in proyectos)
    if (!p.esSkill && p.estado != EstadoProyecto.terminado)
      ResumenMeta(
        id: p.id,
        titulo: p.nombre,
        area: AreaMeta.proyectos,
        progreso: ((p.avance ?? 0) / 100).clamp(0, 1).toDouble(),
        estado: estadoComoMeta(p, ahora),
        detalle: detalleComoMeta(p, ahora),
        siguientePaso: p.tareaSiguienteId == null
            ? null
            : siguientes[p.tareaSiguienteId],
        abrir: abrir?.call(p),
      ),
];

EstadoAvanceMeta estadoComoMeta(Proyecto p, DateTime ahora) {
  if (p.estado == EstadoProyecto.terminado) return EstadoAvanceMeta.cumplida;
  if (p.estado != EstadoProyecto.activo) return EstadoAvanceMeta.pausada;
  if ((p.avance ?? 0) >= 100) return EstadoAvanceMeta.cumplida;
  final dias = _diasParaMeta(p, ahora);
  if (dias != null && dias < 0) return EstadoAvanceMeta.enRiesgo;
  if (p.enRiesgo) return EstadoAvanceMeta.enRiesgo;
  if (p.sinActividad) return EstadoAvanceMeta.atrasada;
  return dias == null ? EstadoAvanceMeta.sinRitmo : EstadoAvanceMeta.enCamino;
}

/// Una línea: la meta del proyecto y, si tiene fecha, cuánto falta.
String detalleComoMeta(Proyecto p, DateTime ahora) {
  if (p.estado != EstadoProyecto.activo) return 'En pausa';
  final avance = '${p.avance ?? 0} % del plan';
  final dias = _diasParaMeta(p, ahora);
  final plazo = switch (dias) {
    null => p.diasQuieto >= 14 ? p.etiquetaEstado : null,
    < 0 => 'la fecha meta ya pasó',
    0 => 'la fecha meta es hoy',
    1 => 'falta 1 día',
    _ => 'faltan $dias días',
  };
  return plazo == null ? avance : '$avance · $plazo';
}

/// Días de calendario (Lima) hasta la fecha meta; null si no tiene.
int? _diasParaMeta(Proyecto p, DateTime ahora) {
  final f = p.fechaMeta;
  if (f == null) return null;
  final h = ahoraLima(ahora);
  final hoy = DateTime.utc(h.year, h.month, h.day);
  return DateTime.utc(f.year, f.month, f.day).difference(hoy).inDays;
}
