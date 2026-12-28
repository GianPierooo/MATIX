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
    this.dia,
    this.ruta,
  });

  /// Día de Lima en que suena; null = hoy.
  final DateTime? dia;

  /// Pantalla propia del hábito ("ingles"); null = el detalle de la meta.
  final String? ruta;

  /// Única por meta y día: `meta:<id>:<yyyy-mm-dd>:<tipo>`.
  final String clave;
  final String metaId;
  final String titulo;
  final String cuerpo;

  /// Hora de Lima sugerida para hoy.
  final int hora;
  final int minuto;

  /// Payload para abrir la meta al tocar el aviso.
  String get payload => ruta ?? 'meta:$metaId';

  @override
  String toString() =>
      'AvisoMetaGeneral($clave, $titulo / $cuerpo @ $hora:$minuto)';
}

/// Hora por defecto de los avisos de hábito (si no hecho aún) y de los de
/// riesgo o fecha.
const int kHoraAvisoHabito = 18;
const int kHoraAvisoRiesgo = 9;

/// La pantalla propia de un hábito, si tiene.
String? rutaPropia(Meta m) => m.clave == 'ingles' ? 'ingles' : null;

/// "Hoy toca: Gimnasio" o, si ayer falló, que no sean dos seguidos.
String tituloToca(MetaCompleta mc, DateTime hoy) => falloAyer(mc, hoy)
    ? 'Que no sean dos seguidos: ${mc.meta.titulo}'
    : 'Hoy toca: ${mc.meta.titulo}';

/// "Después de desayunar. En un día pesado basta con: 5 frases." null si no
/// escribió ninguna de las dos.
String? comoHacerlo(Meta m) {
  final d = m.despuesDe?.trim() ?? '', v = m.versionMinima?.trim() ?? '';
  final partes = [
    if (d.isNotEmpty) 'Después de $d.',
    if (v.isNotEmpty) 'En un día pesado basta con: $v.',
  ];
  return partes.isEmpty ? null : partes.join(' ');
}

/// Los hábitos de los próximos días, para que avisen aunque ese día no abra
/// la app. Se recalculan con cada cambio.
List<AvisoMetaGeneral> avisosHabitosProximos(
  List<MetaCompleta> metas,
  DateTime ahora, {
  int dias = 2,
}) {
  final hoy = soloDiaMeta(ahora);
  return [
    for (var i = 1; i <= dias; i++)
      for (final a in avisosMetasDeHoy([
        for (final mc in metas)
          if (mc.meta.tipo == TipoMeta.habito && mc.meta.diasSemana.isNotEmpty)
            mc,
      ], DateTime.utc(hoy.year, hoy.month, hoy.day + i)))
        AvisoMetaGeneral(
          clave: a.clave,
          metaId: a.metaId,
          titulo: a.titulo,
          cuerpo: a.cuerpo,
          hora: a.hora,
          minuto: a.minuto,
          ruta: a.ruta,
          dia: DateTime.utc(hoy.year, hoy.month, hoy.day + i),
        ),
  ];
}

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
        final hora = (m.avisoMinuto ?? kHoraAvisoHabito * 60) ~/ 60;
        final minuto = (m.avisoMinuto ?? 0) % 60;
        if (r.tocaHoy) {
          out.add(
            AvisoMetaGeneral(
              clave: 'meta:${m.id}:$dia:toca',
              metaId: m.id,
              titulo: tituloToca(mc, hoy),
              cuerpo:
                  comoHacerlo(m) ??
                  'Llevas ${r.hechasSemana} de $veces esta semana.',
              hora: hora,
              minuto: minuto,
              ruta: rutaPropia(m),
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
              hora: hora,
              minuto: minuto,
              ruta: rutaPropia(m),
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
