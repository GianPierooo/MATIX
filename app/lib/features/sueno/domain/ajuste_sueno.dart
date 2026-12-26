/// Plan de ajuste gradual: llegar a su hora de dormir (la del horario, p. ej.
/// 10 pm) desde la hora en que de verdad se acuesta, de a poco. PURO.
///
/// - La hora de levantarse NO cambia (la del horario, con su alarma).
/// - La meta de esta noche es su hora típica reciente (la mediana de sus
///   últimas noches con hora de dormir) menos un paso de 15 min, o 30 si está
///   a más de 2 h del objetivo. Nunca antes del objetivo.
/// - Como sale de la mediana, la meta baja recién cuando lo logra varias
///   noches (cada pocos días), y una noche mala no tira abajo lo avanzado.
/// - El objetivo guardado no se toca: esto solo sugiere la meta de cada noche.
library;

import 'horario_sueno.dart';
import 'registro_sueno.dart';

/// Cuántas noches recientes se miran (las últimas con hora de dormir).
const int kNochesAjuste = 5;

/// Mínimo de noches con hora de dormir para armar el plan.
const int kMinNochesAjuste = 2;

/// Qué tan atrás se buscan (días).
const int kDiasAjuste = 14;

/// A menos de esto del objetivo ya está en su hora.
const Duration kEnMeta = Duration(minutes: 15);

/// Paso normal y paso cuando está muy lejos ([kMuyLejos]).
const Duration kPasoAjuste = Duration(minutes: 15);
const Duration kPasoGrande = Duration(minutes: 30);
const Duration kMuyLejos = Duration(hours: 2);

/// Ayer, ¿cumplió la meta de esa noche?
enum LogroAnoche { cumplio, noCumplio, sinDato }

class AjusteSueno {
  const AjusteSueno({
    required this.objetivo,
    required this.despertar,
    required this.metaHoy,
    required this.tipica,
    required this.avance,
    required this.anoche,
  });

  /// Su hora de dormir guardada, para esta noche.
  final DateTime objetivo;

  /// Su hora de levantarse (fija).
  final DateTime despertar;

  /// La meta de esta noche.
  final DateTime metaHoy;

  /// A qué hora se acuesta normalmente estos días (esta noche).
  final DateTime tipica;

  /// De 0 a 1: cuánto camino lleva desde lo más tarde de las últimas
  /// semanas hasta el objetivo.
  final double avance;

  final LogroAnoche anoche;

  bool get enMeta => !metaHoy.isAfter(objetivo);

  /// Lo que le falta para el objetivo (desde su hora típica).
  Duration get falta {
    final d = tipica.difference(objetivo);
    return d.isNegative ? Duration.zero : d;
  }
}

/// Minutos desde el mediodía (0 = 12 pm, 720 = 12 am): así la 1:30 am va
/// después de las 11 pm.
int _desdeMediodia(int minutoDia) => (minutoDia - 12 * 60) % (24 * 60);
int _aMinutoDia(int desdeMediodia) => (desdeMediodia + 12 * 60) % (24 * 60);

DateTime _soloDia(DateTime p) => DateTime.utc(p.year, p.month, p.day);

/// La mediana de las horas de dormir de las noches anteriores a [noche] (de
/// los últimos [kDiasAjuste] días), en minutos desde el mediodía. Null si hay
/// menos de [kMinNochesAjuste].
int? _tipicaAntesDe(List<NocheSueno> noches, DateTime noche, {int saltar = 0}) {
  final desde = noche.subtract(const Duration(days: kDiasAjuste));
  final previas = [
    for (final n in noches)
      if (n.acostado != null &&
          n.noche.isBefore(noche) &&
          !n.noche.isBefore(desde))
        n,
  ]..sort((a, b) => b.noche.compareTo(a.noche));
  final usadas = previas.skip(saltar).take(kNochesAjuste).toList();
  if (usadas.length < kMinNochesAjuste) return null;
  final ms = [for (final n in usadas) _desdeMediodia(minutoLima(n.acostado!))]
    ..sort();
  return ms[ms.length ~/ 2];
}

/// La meta (minutos desde el mediodía) para una noche con típica [tipica] y
/// objetivo [objetivo].
int _meta(int tipica, int objetivo) {
  final lejos = tipica - objetivo;
  if (lejos <= kEnMeta.inMinutes) return objetivo;
  final paso = lejos >= kMuyLejos.inMinutes
      ? kPasoGrande.inMinutes
      : kPasoAjuste.inMinutes;
  // Redondeada a 5 min hacia arriba (más fácil de lograr).
  var m = tipica - paso;
  m = ((m + 4) ~/ 5) * 5;
  return m < objetivo ? objetivo : m;
}

/// El plan para la próxima noche (la que viene, o la que está en curso de
/// madrugada). Null si todavía no hay suficientes noches con hora de dormir.
AjusteSueno? ajusteSueno({
  required HorarioSueno horario,
  required List<NocheSueno> noches,
  required DateTime ahora,
}) {
  final prog = horario.proximaNoche(ahora);
  final noche = _soloDia(prog.diaLima);
  final tipica = _tipicaAntesDe(noches, noche);
  if (tipica == null) return null;
  final objetivo = _desdeMediodia(minutoLima(prog.inicio));
  final meta = _meta(tipica, objetivo);

  // Avance: desde lo más tarde de estas semanas (la típica de hace una
  // semana o la de ahora, la que sea más tarde) hasta el objetivo.
  final vieja = _tipicaAntesDe(noches, noche, saltar: kNochesAjuste);
  final peor = vieja != null && vieja > tipica ? vieja : tipica;
  final avance = meta <= objetivo || peor <= objetivo
      ? 1.0
      : ((peor - tipica) / (peor - objetivo)).clamp(0.0, 1.0);

  // Anoche: su meta de entonces (con las noches de antes) contra lo que hizo.
  final ayer = noche.subtract(const Duration(days: 1));
  final previa = noches.where((n) => n.noche == ayer).firstOrNull;
  var logro = LogroAnoche.sinDato;
  final tipicaAyer = _tipicaAntesDe(noches, ayer);
  if (previa?.acostado != null && tipicaAyer != null) {
    final objAyer = _desdeMediodia(minutoLima(horario.nocheDe(ayer).inicio));
    final metaAyer = _meta(tipicaAyer, objAyer);
    final hizo = _desdeMediodia(minutoLima(previa!.acostado!));
    // 10 min de gracia.
    logro = hizo <= metaAyer + 10 ? LogroAnoche.cumplio : LogroAnoche.noCumplio;
  }

  DateTime aInstante(int desdeMediodia) =>
      instanteDeNocheSueno(noche, _aMinutoDia(desdeMediodia));
  return AjusteSueno(
    objetivo: prog.inicio,
    despertar: prog.fin,
    metaHoy: aInstante(meta),
    tipica: aInstante(tipica),
    avance: avance,
    anoche: logro,
  );
}

/// El instante de una hora de Lima en la noche [noche]: desde el mediodía es
/// de ese día; antes, de la mañana siguiente.
DateTime instanteDeNocheSueno(DateTime noche, int minutoDia) {
  final dia = minutoDia >= 12 * 60 ? noche : noche.add(const Duration(days: 1));
  return instanteLima(dia, minutoDia);
}

/// "a las 11 pm", pero "a la 1 am".
String aLasHora(DateTime t) {
  final m = minutoLima(t);
  final h12 = (m ~/ 60) % 12;
  return '${h12 == 1 ? 'a la' : 'a las'} ${horaAmPm(m)}';
}

/// "Meta de esta noche: 1 am. Te acuestas a la 1:30 am estos días; tu
/// objetivo es 10 pm, levantándote a las 6 am."
String textoAjuste(AjusteSueno a) {
  String h(DateTime t) => horaAmPm(minutoLima(t));
  if (a.enMeta) {
    return 'Ya te acuestas cerca de tu hora (${h(a.objetivo)}). Esta noche, '
        '${aLasHora(a.objetivo)} y arriba ${aLasHora(a.despertar)}.';
  }
  final logro = switch (a.anoche) {
    LogroAnoche.cumplio => 'Anoche lo lograste. ',
    LogroAnoche.noCumplio => 'Anoche no salió; no pasa nada, seguimos. ',
    LogroAnoche.sinDato => '',
  };
  return '$logro'
      'Meta de esta noche: ${h(a.metaHoy)}. Estos días te acuestas '
      '${aLasHora(a.tipica)}; tu objetivo es ${h(a.objetivo)}, levantándote '
      '${aLasHora(a.despertar)}. Te faltan ${duracionTexto(a.falta)}.';
}
