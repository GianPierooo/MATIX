/// Avisos de Metas para "Lo importante hoy" (docs/Revision_Apartados.md §1).
/// PURO. Máximo [kMaxAvisosHoyMetas] para no saturar Hoy.
///
/// - Hábito que toca hoy (o que ya no tiene margen) y no está hecho:
///   "Hoy toca: Gimnasio", botón "Hoy lo hice" (el provider pone la acción).
/// - Meta general o proyecto en riesgo: "X va en riesgo", botón
///   "Siguiente paso". Las de Plata y Cuerpo no: esas áreas avisan solas.
library;

import '../../hoy/domain/aviso_hoy.dart';
import 'avisos_metas.dart' show comoHacerlo, rutaPropia, tituloToca;
import 'meta.dart';
import 'resumen_meta.dart';
import 'ritmo_metas.dart';

const int kMaxAvisosHoyMetas = 2;

/// Id del aviso de hábito de hoy (el provider lo usa para ponerle la acción).
String idAvisoHabitoHoy(String metaId) => 'meta:$metaId:hoy';

List<AvisoHoy> avisosHoyMetas({
  required List<MetaCompleta> generales,
  required List<ResumenMeta> proyectos,
  required DateTime hoy,
}) {
  final dia = soloDiaMeta(hoy);
  final habitos = <AvisoHoy>[];
  final riesgo = <AvisoHoy>[];
  for (final mc in generales) {
    final m = mc.meta;
    if (!m.activa) continue;
    final r = calcularRitmo(mc, dia);
    if (m.tipo == TipoMeta.habito) {
      final justo = r.faltanSemana > 0 && r.faltanSemana >= r.diasQuedanSemana;
      if (!r.hechoHoy && r.faltanSemana > 0 && (r.tocaHoy || justo)) {
        habitos.add(
          AvisoHoy(
            id: idAvisoHabitoHoy(m.id),
            area: AreaAviso.metas,
            prioridad: PrioridadAviso.baja + (justo ? 10 : 5),
            titulo: tituloToca(mc, dia),
            detalle:
                comoHacerlo(m) ??
                'Llevas ${r.hechasSemana} de ${m.vecesSemana ?? 1} esta semana',
            accion: rutaPropia(m) == null ? 'Hoy lo hice' : 'Empezar',
            ruta: rutaPropia(m) ?? 'meta:${m.id}',
          ),
        );
      }
    } else if (r.estado == EstadoAvanceMeta.enRiesgo) {
      final sig = sugerirSiguientePaso(mc, r);
      riesgo.add(
        AvisoHoy(
          id: 'meta:${m.id}:riesgo',
          area: AreaAviso.metas,
          prioridad: PrioridadAviso.baja,
          titulo: '${m.titulo} va en riesgo',
          detalle: sig ?? r.linea,
          accion: 'Siguiente paso',
          ruta: 'meta:${m.id}',
        ),
      );
    }
  }
  for (final p in proyectos) {
    if (p.estado != EstadoAvanceMeta.enRiesgo) continue;
    riesgo.add(
      AvisoHoy(
        id: 'proyecto:${p.id}:riesgo',
        area: AreaAviso.metas,
        prioridad: PrioridadAviso.baja - 2,
        titulo: '${p.titulo} va en riesgo',
        detalle: p.siguientePaso ?? p.detalle,
        accion: 'Siguiente paso',
        ruta: 'metas',
      ),
    );
  }
  return ordenarAvisos([
    ...habitos,
    ...riesgo,
  ]).take(kMaxAvisosHoyMetas).toList();
}
