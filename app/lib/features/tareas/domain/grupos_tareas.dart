import '../../../core/comandos/fechas_es.dart';
import 'tarea.dart';
import 'vencidas_viejas.dart';

/// Un grupo de la lista de Tareas ("HOY", "ESTA SEMANA"...).
class GrupoTareas {
  const GrupoTareas(this.titulo, this.tareas);
  final String titulo;
  final List<Tarea> tareas;
}

/// Agrupa las pendientes por cuándo tocan, en días de Lima: Atrasadas (las
/// de menos de [kDiasVieja] días; las más viejas van aparte, en Limpiar),
/// Hoy, Esta semana (los próximos 7 días), Más adelante y Sin fecha. Las
/// hechas no entran. Dentro de cada grupo, por plazo.
List<GrupoTareas> agruparTareas(List<Tarea> tareas, DateTime ahora) {
  final h = ahoraLima(ahora);
  final hoy = DateTime.utc(h.year, h.month, h.day);
  int dia(DateTime p) {
    final l = ahoraLima(p);
    return DateTime.utc(l.year, l.month, l.day).difference(hoy).inDays;
  }

  final atrasadas = <Tarea>[];
  final deHoy = <Tarea>[];
  final semana = <Tarea>[];
  final despues = <Tarea>[];
  final sinFecha = <Tarea>[];
  for (final t in tareas) {
    if (t.completada) continue;
    final p = t.plazoEfectivo;
    if (p == null) {
      sinFecha.add(t);
      continue;
    }
    if (esVencidaVieja(t, ahora)) continue;
    final d = dia(p);
    if (d < 0) {
      atrasadas.add(t);
    } else if (d == 0) {
      deHoy.add(t);
    } else if (d <= 7) {
      semana.add(t);
    } else {
      despues.add(t);
    }
  }
  int porPlazo(Tarea a, Tarea b) =>
      a.plazoEfectivo!.compareTo(b.plazoEfectivo!);
  return [
    GrupoTareas('ATRASADAS', atrasadas..sort(porPlazo)),
    GrupoTareas('HOY', deHoy..sort(porPlazo)),
    GrupoTareas('ESTA SEMANA', semana..sort(porPlazo)),
    GrupoTareas('MÁS ADELANTE', despues..sort(porPlazo)),
    GrupoTareas('SIN FECHA', sinFecha),
  ].where((g) => g.tareas.isNotEmpty).toList();
}
