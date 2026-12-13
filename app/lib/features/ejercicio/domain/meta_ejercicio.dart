/// La meta de Entreno para "Mis metas": entrenar los días del plan cada
/// semana. Puro: el provider le pone la pantalla que abre.
library;

import '../../metas/domain/resumen_meta.dart' show EstadoAvanceMeta;
import 'plan_semanal.dart';

class DatosMetaEjercicio {
  const DatosMetaEjercicio({
    required this.titulo,
    required this.progreso,
    required this.estado,
    required this.detalle,
    this.siguientePaso,
  });
  final String titulo;
  final double progreso;
  final EstadoAvanceMeta estado;
  final String detalle;
  final String? siguientePaso;
}

/// `null` si no hay plan (no hay meta que mostrar).
DatosMetaEjercicio? metaEjercicio({
  required PlanSemanal plan,
  required Set<DateTime> diasEntrenados,
  required DateTime ahoraLima,
  required int racha,
  String Function(DiaPlan)? nombreDe,
}) {
  final meta = plan.diasPorSemana;
  if (meta == 0) return null;
  final hoy = diaDe(ahoraLima);
  final lunes = lunesDe(hoy);
  final domingo = lunes.add(const Duration(days: 6));
  final hechosSet = diasEntrenados
      .map(diaDe)
      .where((d) => !d.isBefore(lunes) && !d.isAfter(hoy))
      .toSet();
  final hechos = hechosSet.length;
  final hechoHoy = hechosSet.contains(hoy);
  // Desde cuándo aún puede entrenar esta semana (hoy, si todavía no).
  final desde = hechoHoy ? hoy.add(const Duration(days: 1)) : hoy;
  // Días planificados que quedan, y días de la semana que quedan en total
  // (entrenar en un día libre también cuenta).
  final quedanPlan = desde.isAfter(domingo)
      ? 0
      : plan.diasPlanificados(desde, domingo).length;
  final quedanDias = desde.isAfter(domingo)
      ? 0
      : domingo.difference(desde).inDays + 1;
  final faltan = (meta - hechos).clamp(0, 7);

  // Al día: lo que falta entra en los días del plan que quedan.
  // Atrasada: hace falta entrenar algún día libre para llegar.
  // En riesgo: ya no alcanza ni entrenando todos los días que quedan.
  final EstadoAvanceMeta estado;
  if (faltan == 0) {
    estado = EstadoAvanceMeta.adelantada;
  } else if (faltan > quedanDias) {
    estado = EstadoAvanceMeta.enRiesgo;
  } else if (faltan > quedanPlan) {
    estado = EstadoAvanceMeta.atrasada;
  } else {
    estado = EstadoAvanceMeta.enCamino;
  }

  final rachaTxt = racha >= 2 ? ' Racha: $racha entrenos.' : '';
  final detalle = faltan == 0
      ? 'Semana cumplida: $hechos de $meta.$rachaTxt'
      : 'Llevas $hechos de $meta esta semana; te faltan $faltan.$rachaTxt';

  String? paso;
  if (faltan > 0) {
    final p = plan.queToca(hoy);
    if (p != null && !hechoHoy) {
      final n = nombreDe?.call(p) ?? 'entreno';
      paso = p.horaTexto == null
          ? 'Hoy toca $n.'
          : 'Hoy toca $n a las ${p.horaTexto}.';
    } else {
      for (var i = 1; i <= 7; i++) {
        final d = hoy.add(Duration(days: i));
        final q = plan.queToca(d);
        if (q != null) {
          final n = nombreDe?.call(q) ?? 'entreno';
          paso = 'El ${nombresDias[d.weekday - 1].toLowerCase()} toca $n.';
          break;
        }
      }
    }
  }

  return DatosMetaEjercicio(
    titulo: 'Entrenar $meta ${meta == 1 ? 'vez' : 'veces'} por semana',
    progreso: (hechos / meta).clamp(0.0, 1.0),
    estado: estado,
    detalle: detalle,
    siguientePaso: paso,
  );
}
