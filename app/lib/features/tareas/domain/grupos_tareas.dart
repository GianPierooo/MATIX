import '../../../core/comandos/fechas_es.dart';
import 'tarea.dart';
import 'vencidas_viejas.dart';

/// Cuándo toca una pendiente, en días de Lima.
enum CuandoToca { atrasada, hoy, proximo, algunDia }

/// Atrasada (venció en un día anterior), Hoy (vence hoy, aunque ya haya
/// pasado la hora), Próximo (un día futuro) o Algún día (sin fecha).
CuandoToca cuandoToca(Tarea t, DateTime ahora) {
  final p = t.plazoEfectivo;
  if (p == null) return CuandoToca.algunDia;
  final h = ahoraLima(ahora);
  final l = ahoraLima(p);
  final d = DateTime.utc(
    l.year,
    l.month,
    l.day,
  ).difference(DateTime.utc(h.year, h.month, h.day)).inDays;
  if (d < 0) return CuandoToca.atrasada;
  if (d == 0) return CuandoToca.hoy;
  return CuandoToca.proximo;
}

/// Un grupo de la lista de Tareas ("HOY", "PRÓXIMO"...).
class GrupoTareas {
  const GrupoTareas(this.titulo, this.tareas, {this.cuando});
  final String titulo;
  final List<Tarea> tareas;
  final CuandoToca? cuando;

  bool get esAtrasadas => cuando == CuandoToca.atrasada;
}

/// Agrupa las pendientes: Atrasadas (las de menos de [kDiasVieja] días; las
/// más viejas van aparte, en Limpiar), Hoy, Próximo y Algún día. Las hechas
/// no entran. Dentro de cada grupo, por plazo.
List<GrupoTareas> agruparTareas(List<Tarea> tareas, DateTime ahora) {
  final por = {for (final c in CuandoToca.values) c: <Tarea>[]};
  for (final t in tareas) {
    if (t.completada || esVencidaVieja(t, ahora)) continue;
    por[cuandoToca(t, ahora)]!.add(t);
  }
  int porPlazo(Tarea a, Tarea b) =>
      a.plazoEfectivo!.compareTo(b.plazoEfectivo!);
  for (final c in [CuandoToca.atrasada, CuandoToca.hoy, CuandoToca.proximo]) {
    por[c]!.sort(porPlazo);
  }
  const titulos = {
    CuandoToca.atrasada: 'ATRASADAS',
    CuandoToca.hoy: 'HOY',
    CuandoToca.proximo: 'PRÓXIMO',
    CuandoToca.algunDia: 'ALGÚN DÍA',
  };
  return [
    for (final c in CuandoToca.values)
      if (por[c]!.isNotEmpty) GrupoTareas(titulos[c]!, por[c]!, cuando: c),
  ];
}
