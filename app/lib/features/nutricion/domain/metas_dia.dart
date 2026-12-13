import '../../../core/comandos/fechas_es.dart';
import 'alimento.dart';
import 'perfil.dart';
import 'registro.dart';
import 'resumen_dia.dart';

/// Metas del día (kcal, proteína, agua y, si la sigues, verduras) y la racha
/// de días cumplidos. Puro, sin IA.

/// Porciones de verduras del día: cada registro de un alimento con la
/// etiqueta `verduras` cuenta su cantidad (mínimo 1).
int verdurasDelDia(
  List<RegistroComida> registros,
  Map<String, Alimento> catalogo,
) {
  var n = 0;
  for (final r in registros) {
    final a = r.alimentoId == null ? null : catalogo[r.alimentoId];
    if (a == null || !a.etiquetas.contains('verduras')) continue;
    final c = r.cantidad.round();
    n += c < 1 ? 1 : c;
  }
  return n;
}

/// Cómo va el día frente a cada meta.
class CumplimientoDia {
  const CumplimientoDia({
    required this.kcal,
    required this.proteina,
    required this.agua,
    this.verduras,
  });

  /// Kcal dentro del rango (±10 %).
  final bool kcal;

  /// Proteína al 90 % de la meta o más.
  final bool proteina;
  final bool agua;

  /// null si no sigues verduras.
  final bool? verduras;

  /// Lo que cuenta para la racha: kcal en rango y proteína. El agua y las
  /// verduras suman a la celebración del día, pero no rompen la racha (el
  /// historial de días pasados no siempre trae el agua).
  bool get cumplido => kcal && proteina;

  /// Todo lo del día (para celebrar).
  bool get todo => cumplido && agua && (verduras ?? true);
}

CumplimientoDia cumplimientoDia(
  ResumenDia r,
  MetasNutricion m,
  Map<String, Alimento> catalogo, {
  int? metaVerduras,
}) {
  final t = r.total;
  return CumplimientoDia(
    kcal: estadoKcal(t.kcal, m.kcal) == EstadoKcal.enRango,
    proteina: t.proteina >= m.proteina * 0.9,
    agua: r.aguaMl >= m.aguaMl,
    verduras: metaVerduras == null
        ? null
        : verdurasDelDia(r.registros, catalogo) >= metaVerduras,
  );
}

/// Días seguidos cumpliendo (kcal en rango y proteína), contando hacia atrás
/// desde ayer; hoy suma solo si ya lo cumpliste (hoy aún no termina, así que
/// no rompe la racha). [historial] son los registros de los últimos días.
int rachaNutricion(
  List<RegistroComida> historial,
  MetasNutricion metas,
  DateTime hoy, {
  int maxDias = 60,
}) {
  final porDia = <DateTime, List<RegistroComida>>{};
  for (final r in historial) {
    (porDia[soloDia(ahoraLima(r.comidoEn))] ??= []).add(r);
  }
  bool cumple(DateTime d) {
    final rs = porDia[d];
    if (rs == null || rs.isEmpty) return false;
    return cumplimientoDia(
      ResumenDia(dia: d, registros: rs, agua: const []),
      metas,
      const {},
    ).cumplido;
  }

  final h = soloDia(hoy);
  var n = cumple(h) ? 1 : 0;
  var d = h.subtract(const Duration(days: 1));
  for (var i = 0; i < maxDias && cumple(d); i++) {
    n++;
    d = d.subtract(const Duration(days: 1));
  }
  return n;
}

/// "4 días seguidos cumpliendo tus metas" (null si no hay racha).
String? textoRacha(int dias) => switch (dias) {
  0 => null,
  1 => '1 día cumpliendo tus metas. Mañana suma otro.',
  _ => '$dias días seguidos cumpliendo tus metas.',
};

/// Los últimos 7 días (de hace 6 días a hoy) para los puntos de la semana:
/// `cumplido` es true si cumpliste, false si registraste sin cumplir y null
/// si no registraste nada.
List<({DateTime dia, bool? cumplido})> puntosSemana(
  List<RegistroComida> historial,
  MetasNutricion metas,
  DateTime hoy,
) {
  final h = soloDia(hoy);
  final porDia = <DateTime, List<RegistroComida>>{};
  for (final r in historial) {
    (porDia[soloDia(ahoraLima(r.comidoEn))] ??= []).add(r);
  }
  return [
    for (var i = 6; i >= 0; i--)
      () {
        final d = h.subtract(Duration(days: i));
        final rs = porDia[d];
        return (
          dia: d,
          cumplido: rs == null || rs.isEmpty
              ? null
              : cumplimientoDia(
                  ResumenDia(dia: d, registros: rs, agua: const []),
                  metas,
                  const {},
                ).cumplido,
        );
      }(),
  ];
}

/// Inicial del día de la semana: L M M J V S D.
String inicialDia(DateTime d) =>
    const ['L', 'M', 'M', 'J', 'V', 'S', 'D'][d.weekday - 1];
