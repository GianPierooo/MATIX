/// Proyectos vistos como metas (tipo "Proyecto" en Mis metas). PURO.
///
/// Los datos y el detalle siguen siendo de Proyectos (TAREAS); aquí solo se
/// traduce cada proyecto a [ResumenMeta]. Las habilidades (`esSkill`) no
/// entran: pasaron a metas de hábito (migración 0091).
library;

import '../../proyectos/domain/proyecto.dart';
import 'resumen_meta.dart';

/// Días sin movimiento a partir de los cuales un proyecto activo se ve
/// atrasado.
const int kDiasQuietoAtrasado = 14;

ResumenMeta resumenDeProyecto(
  Proyecto p, {
  required DateTime ahora,
  String? siguienteTarea,
}) {
  final avance = (p.avance ?? 0).clamp(0, 100) / 100;
  final dias = ahora.difference(p.ultimaActividadEn).inDays;
  final EstadoAvanceMeta estado;
  final String detalle;
  switch (p.estado) {
    case EstadoProyecto.terminado:
      estado = EstadoAvanceMeta.cumplida;
      detalle = 'Proyecto terminado.';
    case EstadoProyecto.aparcado:
      estado = EstadoAvanceMeta.pausada;
      detalle = 'En pausa.';
    case EstadoProyecto.activo:
      final linea = (p.lineaMeta ?? '').trim();
      final pct = p.avance == null ? null : '${p.avance} %';
      if (dias >= kDiasQuietoAtrasado) {
        estado = p.fechaMeta != null
            ? EstadoAvanceMeta.enRiesgo
            : EstadoAvanceMeta.atrasada;
        detalle =
            'Lleva $dias días sin movimiento'
            '${pct == null ? '' : ' ($pct)'}.';
      } else {
        estado = p.fechaMeta != null
            ? EstadoAvanceMeta.enCamino
            : EstadoAvanceMeta.sinRitmo;
        detalle = [
          if (pct != null) 'Avance $pct',
          if (linea.isNotEmpty) 'Meta: $linea',
        ].join(' · ');
      }
  }
  return ResumenMeta(
    id: p.id,
    titulo: p.nombre,
    area: AreaMeta.proyectos,
    progreso: estado == EstadoAvanceMeta.cumplida ? 1 : avance.toDouble(),
    estado: estado,
    detalle: detalle.isEmpty ? 'Proyecto activo.' : detalle,
    siguientePaso: estado == EstadoAvanceMeta.cumplida ? null : siguienteTarea,
  );
}
