/// Qué recordarle a Gian sobre sus metas HOY. Lógica PURA para el canal
/// Metas de NOTIFICACIONES: esta función decide el qué; el servicio de
/// notificaciones decide el cómo (registro, silencio, tope de iPhone).
///
/// Uso sugerido (lo cablea NOTIFICACIONES): cada vez que cambian las metas o
/// al abrir la app, `avisosMetasDeHoy(metas, ahoraLima())` y programar cada
/// [AvisoMetaGeneral] a su [AvisoMetaGeneral.hora] de hoy, con id estable a partir de
/// [AvisoMetaGeneral.clave] y payload [AvisoMetaGeneral.payload]. Los de días pasados ya no
/// se programan; si la meta se cumple, el próximo cálculo ya no lo trae.
library;

import 'meta.dart';
import 'resumen_meta.dart';
import 'ritmo_metas.dart';

class AvisoMetaGeneral {
  const AvisoMetaGeneral({
    required this.clave,
    required this.metaId,
    required this.titulo,
    required this.cuerpo,
    required this.hora,
    this.minuto = 0,
  });

  /// Única por meta y día: `meta:<id>:<yyyy-mm-dd>:<tipo>`.
  final String clave;
  final String metaId;
  final String titulo;
  final String cuerpo;

  /// Hora de Lima sugerida para hoy.
  final int hora;
  final int minuto;

  /// Payload para abrir la meta al tocar el aviso.
  String get payload => 'meta:$metaId';

  @override
  String toString() =>
      'AvisoMetaGeneral($clave, $titulo / $cuerpo @ $hora:$minuto)';
}

/// Hora por defecto de los avisos de hábito (si no hecho aún) y de los de
/// riesgo o fecha.
const int kHoraAvisoHabito = 18;
const int kHoraAvisoRiesgo = 9;

/// Avisos de hoy para las metas activas. [ahora] es la hora de pared de Lima;
/// solo devuelve avisos cuya hora todavía no pasó.
List<AvisoMetaGeneral> avisosMetasDeHoy(
  List<MetaCompleta> metas,
  DateTime ahora,
) {
  final hoy = soloDiaMeta(ahora);
  final dia = diaIso(hoy);
  final out = <AvisoMetaGeneral>[];
  for (final mc in metas) {
    final m = mc.meta;
    if (!m.activa) continue;
    final r = calcularRitmo(mc, hoy);
    if (r.estado == EstadoAvanceMeta.cumplida) continue;

    switch (m.tipo) {
      case TipoMeta.habito:
        if (r.hechoHoy || r.faltanSemana == 0) break;
        final veces = m.vecesSemana ?? 1;
        if (r.tocaHoy) {
          out.add(
            AvisoMetaGeneral(
              clave: 'meta:${m.id}:$dia:toca',
              metaId: m.id,
              titulo: 'Hoy toca: ${m.titulo}',
              cuerpo: 'Llevas ${r.hechasSemana} de $veces esta semana.',
              hora: kHoraAvisoHabito,
            ),
          );
        } else if (m.diasSemana.isEmpty &&
            r.faltanSemana >= r.diasQuedanSemana) {
          // Sin días fijos: avisa cuando ya no hay margen.
          out.add(
            AvisoMetaGeneral(
              clave: 'meta:${m.id}:$dia:justo',
              metaId: m.id,
              titulo: r.diasQuedanSemana == 1
                  ? '${m.titulo}: hoy sí o sí'
                  : '${m.titulo}: hoy toca',
              cuerpo:
                  'Llevas ${r.hechasSemana} de $veces y '
                  '${r.diasQuedanSemana == 1 ? 'hoy cierra la semana' : 'quedan ${r.diasQuedanSemana} días'}.',
              hora: kHoraAvisoHabito,
            ),
          );
        }
      case TipoMeta.numerica:
      case TipoMeta.hito:
        final restantes = r.diasRestantes;
        // Fecha cerca: a 7, 3 y 1 día.
        if (restantes != null &&
            (restantes == 7 || restantes == 3 || restantes == 1)) {
          out.add(
            AvisoMetaGeneral(
              clave: 'meta:${m.id}:$dia:fecha',
              metaId: m.id,
              titulo: restantes == 1
                  ? 'Hoy vence: ${m.titulo}'
                  : 'Faltan $restantes días: ${m.titulo}',
              cuerpo: r.linea,
              hora: kHoraAvisoRiesgo,
            ),
          );
        } else if (r.estado == EstadoAvanceMeta.enRiesgo &&
            hoy.weekday == DateTime.monday) {
          // En riesgo: un aviso los lunes, para no fastidiar.
          out.add(
            AvisoMetaGeneral(
              clave: 'meta:${m.id}:$dia:riesgo',
              metaId: m.id,
              titulo: '${m.titulo} va en riesgo',
              cuerpo: r.linea,
              hora: kHoraAvisoRiesgo,
            ),
          );
        }
    }
  }
  final minutoAhora = ahora.hour * 60 + ahora.minute;
  return out.where((a) => a.hora * 60 + a.minuto > minutoAhora).toList();
}
