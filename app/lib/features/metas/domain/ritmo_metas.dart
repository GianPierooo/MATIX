/// Ritmo de las metas generales: esperado vs. real, racha semanal, riesgo,
/// siguiente paso sugerido y celebraciones. PURO: recibe `hoy` (día de Lima,
/// ver `core/comandos/fechas_es.dart` → `ahoraLima`) y no toca la red.
///
/// La semana va de lunes a domingo, en días de Lima.
library;

import 'dart:math' as math;

import 'meta.dart';
import 'resumen_meta.dart';

class RitmoMetaGeneral {
  const RitmoMetaGeneral({
    required this.estado,
    required this.progreso,
    required this.linea,
    this.real = 0,
    this.esperado,
    this.hechasSemana = 0,
    this.faltanSemana = 0,
    this.diasQuedanSemana = 0,
    this.hechoHoy = false,
    this.tocaHoy = false,
    this.racha = 0,
    this.diasRestantes,
  });

  final EstadoAvanceMeta estado;

  /// 0 a 1.
  final double progreso;

  /// La línea de ritmo para mostrar ("Vas adelantado: 5 de 12…").
  final String linea;

  /// Numérica: lo acumulado. Hito: pasos hechos.
  final double real;

  /// Lo que "tocaba" a hoy si hubiera ido parejo (numérica con fecha).
  final double? esperado;

  // Hábito
  final int hechasSemana;
  final int faltanSemana;

  /// Días que quedan en la semana contando hoy.
  final int diasQuedanSemana;
  final bool hechoHoy;

  /// Hoy es uno de sus días marcados.
  final bool tocaHoy;

  /// Semanas seguidas cumplidas (hábito).
  final int racha;

  /// Días hasta la fecha límite contando hoy (null sin fecha).
  final int? diasRestantes;
}

// ── utilidades de días ────────────────────────────────────────────────────

int _dias(DateTime desde, DateTime hasta) =>
    soloDiaMeta(hasta).difference(soloDiaMeta(desde)).inDays;

/// Lunes de la semana de [d].
DateTime lunesDe(DateTime d) {
  final s = soloDiaMeta(d);
  return DateTime.utc(s.year, s.month, s.day - (s.weekday - 1));
}

/// Número con coma decimal peruana, sin ceros de más: 4, 4,5, 12,25.
String numMeta(double v) {
  if ((v - v.roundToDouble()).abs() < 1e-9) return v.round().toString();
  final s = v.toStringAsFixed(2).replaceAll(RegExp(r'0+$'), '');
  return s.replaceAll('.', ',');
}

String _plural(int n, String uno, String varios) => n == 1 ? uno : varios;

String _diasTxt(int n) => '$n ${_plural(n, 'día', 'días')}';

/// "5 de 12 libros".
String _deObjetivo(double real, double objetivo, String? unidad) {
  final u = (unidad == null || unidad.trim().isEmpty)
      ? ''
      : ' ${unidad.trim()}';
  return '${numMeta(real)} de ${numMeta(objetivo)}$u';
}

// ── ritmo ─────────────────────────────────────────────────────────────────

RitmoMetaGeneral calcularRitmo(MetaCompleta mc, DateTime hoy) {
  final m = mc.meta;
  final dia = soloDiaMeta(hoy);
  final base = switch (m.tipo) {
    TipoMeta.numerica => _ritmoNumerica(m, mc.avances, dia),
    TipoMeta.habito => _ritmoHabito(m, mc.avances, dia),
    TipoMeta.hito => _ritmoHito(m, mc.pasos, dia),
  };
  if (m.estado == EstadoGuardado.pausada) {
    return _con(base, EstadoAvanceMeta.pausada, 'En pausa. ${base.linea}');
  }
  if (m.estado == EstadoGuardado.cumplida &&
      base.estado != EstadoAvanceMeta.cumplida) {
    return _con(base, EstadoAvanceMeta.cumplida, 'Meta cumplida.', progreso: 1);
  }
  return base;
}

RitmoMetaGeneral _con(
  RitmoMetaGeneral r,
  EstadoAvanceMeta e,
  String linea, {
  double? progreso,
}) => RitmoMetaGeneral(
  estado: e,
  progreso: progreso ?? r.progreso,
  linea: linea,
  real: r.real,
  esperado: r.esperado,
  hechasSemana: r.hechasSemana,
  faltanSemana: r.faltanSemana,
  diasQuedanSemana: r.diasQuedanSemana,
  hechoHoy: r.hechoHoy,
  tocaHoy: r.tocaHoy,
  racha: r.racha,
  diasRestantes: r.diasRestantes,
);

RitmoMetaGeneral _ritmoNumerica(
  Meta m,
  List<AvanceMeta> avances,
  DateTime hoy,
) {
  final objetivo = m.objetivo ?? 1;
  final real = avances
      .where((a) => !soloDiaMeta(a.fecha).isAfter(hoy))
      .fold<double>(0, (s, a) => s + a.cantidad);
  final progreso = (real / objetivo).clamp(0.0, 1.0);
  final txt = _deObjetivo(real, objetivo, m.unidad);

  if (real >= objetivo - 1e-9) {
    return RitmoMetaGeneral(
      estado: EstadoAvanceMeta.cumplida,
      progreso: 1,
      linea: 'Meta cumplida: $txt.',
      real: real,
    );
  }
  final limite = m.fechaLimite;
  if (limite == null) {
    return RitmoMetaGeneral(
      estado: EstadoAvanceMeta.sinRitmo,
      progreso: progreso,
      linea: 'Llevas $txt.',
      real: real,
    );
  }
  final restantes = _dias(hoy, limite) + 1;
  if (restantes <= 0) {
    return RitmoMetaGeneral(
      estado: EstadoAvanceMeta.enRiesgo,
      progreso: progreso,
      linea: 'Se pasó la fecha y llevas $txt.',
      real: real,
      diasRestantes: restantes,
    );
  }
  final total = math.max(1, _dias(m.inicio, limite) + 1);
  final transcurridos = (_dias(m.inicio, hoy) + 1).clamp(0, total);
  final esperado = objetivo * transcurridos / total;
  final tol = objetivo * 0.05;
  final diff = real - esperado;
  final falta = objetivo - real;

  // Riesgo: lo que falta exige más del doble del ritmo que llevas, o queda
  // poco y vas lejos.
  final ritmoPasado = transcurridos > 0 ? real / transcurridos : 0.0;
  final ritmoNecesario = falta / restantes;
  final enRiesgo =
      (diff < -tol) &&
      ((ritmoPasado == 0 && transcurridos >= 7) ||
          (ritmoPasado > 0 && ritmoNecesario > 2 * ritmoPasado) ||
          (restantes <= 7 && progreso < 0.8));

  if (enRiesgo) {
    return RitmoMetaGeneral(
      estado: EstadoAvanceMeta.enRiesgo,
      progreso: progreso,
      linea:
          'En riesgo: te faltan ${numMeta(falta)} y quedan '
          '${_diasTxt(restantes)} ($txt).',
      real: real,
      esperado: esperado,
      diasRestantes: restantes,
    );
  }
  if (diff > tol) {
    return RitmoMetaGeneral(
      estado: EstadoAvanceMeta.adelantada,
      progreso: progreso,
      linea:
          'Vas adelantado: $txt; a esta fecha tocaban '
          '${numMeta(_redondeo(esperado))}.',
      real: real,
      esperado: esperado,
      diasRestantes: restantes,
    );
  }
  if (diff >= -tol) {
    return RitmoMetaGeneral(
      estado: EstadoAvanceMeta.enCamino,
      progreso: progreso,
      linea: 'Vas al día: $txt.',
      real: real,
      esperado: esperado,
      diasRestantes: restantes,
    );
  }
  // Si la meta se cuenta en enteros (libros, veces), "te faltan 3", no "2,1".
  final entero = (objetivo - objetivo.roundToDouble()).abs() < 1e-9;
  final alDia = entero
      ? (esperado - real).ceilToDouble()
      : _redondeoArriba(esperado - real);
  return RitmoMetaGeneral(
    estado: EstadoAvanceMeta.atrasada,
    progreso: progreso,
    linea: 'Te faltan ${numMeta(alDia)} para ir al día ($txt).',
    real: real,
    esperado: esperado,
    diasRestantes: restantes,
  );
}

double _redondeo(double v) => (v * 10).round() / 10;
double _redondeoArriba(double v) {
  final r = (v * 10).ceil() / 10;
  // Si está cerca de un entero, súbelo al entero: "te faltan 2", no "1,9".
  return (r - r.floor()) >= 0.5 || r < 1 ? r.ceilToDouble() : r;
}

/// Días distintos con avance dentro de [desde, hasta] (ambos incluidos).
Set<DateTime> _diasConAvance(
  List<AvanceMeta> avances,
  DateTime desde,
  DateTime hasta,
) => {
  for (final a in avances)
    if (a.cantidad > 0 &&
        !soloDiaMeta(a.fecha).isBefore(desde) &&
        !soloDiaMeta(a.fecha).isAfter(hasta))
      soloDiaMeta(a.fecha),
};

/// Cuántos días bastan para dar la semana por cumplida. Un hábito de todos
/// los días perdona uno: fallar un día no borra el avance. Y la semana en que
/// empezó solo pide los días que quedaban.
int exigidasSemana(Meta m, DateTime lunes) {
  final veces = m.vecesSemana ?? 1;
  final v = lunesDe(m.inicio) == lunes
      ? math.min(veces, 8 - soloDiaMeta(m.inicio).weekday)
      : veces;
  return veces == 7 && v > 1 ? v - 1 : v;
}

/// ¿Ayer le tocaba y no lo hizo? Es el momento de avisar: que no sean dos.
bool falloAyer(MetaCompleta mc, DateTime hoy) {
  final m = mc.meta;
  final h = soloDiaMeta(hoy);
  final ayer = DateTime.utc(h.year, h.month, h.day - 1);
  return m.tipo == TipoMeta.habito &&
      m.diasSemana.contains(ayer.weekday) &&
      !ayer.isBefore(soloDiaMeta(m.inicio)) &&
      !mc.avances.any((a) => a.cantidad > 0 && soloDiaMeta(a.fecha) == ayer);
}

/// Semanas seguidas cumplidas. La semana en curso suma si ya se cumplió;
/// si no, no rompe la racha (todavía hay tiempo).
int rachaSemanas(Meta m, List<AvanceMeta> avances, DateTime hoy) {
  final lunesHoy = lunesDe(hoy);
  final lunesInicio = lunesDe(m.inicio);
  var racha = 0;
  if (_diasConAvance(avances, lunesHoy, hoy).length >=
      exigidasSemana(m, lunesHoy)) {
    racha++;
  }
  var lunes = DateTime.utc(lunesHoy.year, lunesHoy.month, lunesHoy.day - 7);
  while (!lunes.isBefore(lunesInicio)) {
    final dom = DateTime.utc(lunes.year, lunes.month, lunes.day + 6);
    if (_diasConAvance(avances, lunes, dom).length < exigidasSemana(m, lunes)) {
      break;
    }
    racha++;
    lunes = DateTime.utc(lunes.year, lunes.month, lunes.day - 7);
  }
  return racha;
}

RitmoMetaGeneral _ritmoHabito(Meta m, List<AvanceMeta> avances, DateTime hoy) {
  final veces = m.vecesSemana ?? 1;
  final lunes = lunesDe(hoy);
  final dias = _diasConAvance(avances, lunes, hoy);
  final hechas = dias.length;
  final hechoHoy = dias.contains(hoy);
  final exigidas = exigidasSemana(m, lunes);
  final faltan = math.max(0, exigidas - hechas);
  final quedan = 8 - hoy.weekday; // contando hoy
  final disponibles = quedan - (hechoHoy ? 1 : 0);
  final racha = rachaSemanas(m, avances, hoy);
  final tocaHoy = m.diasSemana.contains(hoy.weekday);
  final progreso = (hechas / veces).clamp(0.0, 1.0);
  final llevas = 'Llevas $hechas de $veces esta semana';
  final rachaTxt = racha >= 2 ? ' Racha de $racha semanas.' : '';

  RitmoMetaGeneral r(EstadoAvanceMeta e, String linea) => RitmoMetaGeneral(
    estado: e,
    progreso: progreso,
    linea: linea,
    real: hechas.toDouble(),
    esperado: veces * (hoy.weekday - 1) / 7,
    hechasSemana: hechas,
    // Todos los días: aunque la semana ya esté cumplida, hoy también toca.
    faltanSemana: veces == 7 ? math.max(faltan, disponibles) : faltan,
    diasQuedanSemana: quedan,
    hechoHoy: hechoHoy,
    tocaHoy: tocaHoy,
    racha: racha,
  );

  if (faltan == 0) {
    return r(
      EstadoAvanceMeta.adelantada,
      'Semana cumplida: $hechas de $veces.$rachaTxt',
    );
  }
  if (veces == 7) {
    // De todos los días: sin alarmas. Si ayer falló, se retoma hoy.
    final ayer = DateTime.utc(hoy.year, hoy.month, hoy.day - 1);
    final fallo =
        !hechoHoy &&
        !ayer.isBefore(soloDiaMeta(m.inicio)) &&
        _diasConAvance(avances, ayer, ayer).isEmpty;
    return fallo
        ? r(
            EstadoAvanceMeta.atrasada,
            '$llevas. Fallar un día no borra tu avance: retoma hoy.',
          )
        : r(EstadoAvanceMeta.enCamino, '$llevas. Vas al día.$rachaTxt');
  }
  if (faltan > disponibles) {
    return r(
      EstadoAvanceMeta.enRiesgo,
      disponibles <= 0
          ? '$llevas; esta semana ya no llegas. La próxima va.'
          : '$llevas; te faltan $faltan y solo '
                '${_plural(disponibles, 'queda 1 día', 'quedan $disponibles días')}.',
    );
  }
  if (faltan == disponibles) {
    return r(
      EstadoAvanceMeta.enRiesgo,
      '$llevas; te faltan $faltan y quedan ${_diasTxt(disponibles)}: '
      '${disponibles == 1 ? 'hoy sí o sí' : 'toca todos'}.',
    );
  }
  final esperadas = (veces * (hoy.weekday - 1) / 7).floor();
  if (hechas < esperadas) {
    return r(
      EstadoAvanceMeta.atrasada,
      'Te ${_plural(faltan, 'falta 1', 'faltan $faltan')} esta semana '
      '(llevas $hechas de $veces).',
    );
  }
  return r(
    EstadoAvanceMeta.enCamino,
    '$llevas; te ${_plural(faltan, 'falta 1', 'faltan $faltan')}.$rachaTxt',
  );
}

RitmoMetaGeneral _ritmoHito(Meta m, List<PasoMeta> pasos, DateTime hoy) {
  final total = pasos.length;
  final hechos = pasos.where((p) => p.hecho).length;
  final progreso = total == 0 ? 0.0 : hechos / total;
  final pasosTxt = total == 0
      ? 'Sin pasos todavía'
      : '$hechos de $total ${_plural(total, 'paso', 'pasos')}';

  if (total > 0 && hechos == total) {
    return RitmoMetaGeneral(
      estado: EstadoAvanceMeta.adelantada,
      progreso: 1,
      linea: 'Todos los pasos hechos. Márcala como cumplida.',
      real: hechos.toDouble(),
    );
  }
  final limite = m.fechaLimite;
  if (limite == null) {
    return RitmoMetaGeneral(
      estado: EstadoAvanceMeta.sinRitmo,
      progreso: progreso,
      linea: total == 0
          ? 'Sin pasos todavía: agrega el primero.'
          : '$pasosTxt.',
      real: hechos.toDouble(),
    );
  }
  final restantes = _dias(hoy, limite) + 1;
  if (restantes <= 0) {
    return RitmoMetaGeneral(
      estado: EstadoAvanceMeta.enRiesgo,
      progreso: progreso,
      linea: 'Se pasó la fecha ($pasosTxt).',
      real: hechos.toDouble(),
      diasRestantes: restantes,
    );
  }
  final totalDias = math.max(1, _dias(m.inicio, limite) + 1);
  final transcurridos = (_dias(m.inicio, hoy) + 1).clamp(0, totalDias);
  final esperado = transcurridos / totalDias;
  final quedaTxt = restantes == 1
      ? 'Vence hoy'
      : 'Quedan ${_diasTxt(restantes)}';

  EstadoAvanceMeta estado;
  if (restantes <= 7 && progreso < 0.7) {
    estado = EstadoAvanceMeta.enRiesgo;
  } else if (progreso < esperado - 0.15) {
    estado = EstadoAvanceMeta.atrasada;
  } else if (total > 0 && progreso > esperado + 0.15) {
    estado = EstadoAvanceMeta.adelantada;
  } else {
    estado = EstadoAvanceMeta.enCamino;
  }
  return RitmoMetaGeneral(
    estado: estado,
    progreso: progreso,
    linea: '$quedaTxt; $pasosTxt.',
    real: hechos.toDouble(),
    esperado: esperado,
    diasRestantes: restantes,
  );
}

// ── siguiente paso ────────────────────────────────────────────────────────

/// El siguiente paso concreto: el que escribió Gian; si no, el primer paso
/// pendiente; si no, una sugerencia según el ritmo.
String? sugerirSiguientePaso(MetaCompleta mc, RitmoMetaGeneral r) {
  final m = mc.meta;
  final propio = m.siguientePaso?.trim();
  if (propio != null && propio.isNotEmpty) return propio;
  if (r.estado == EstadoAvanceMeta.cumplida ||
      r.estado == EstadoAvanceMeta.pausada) {
    return null;
  }
  final pendientes = mc.pasos.where((p) => !p.hecho).toList()
    ..sort((a, b) => a.orden.compareTo(b.orden));
  if (pendientes.isNotEmpty) return pendientes.first.titulo;

  switch (m.tipo) {
    case TipoMeta.habito:
      if (r.faltanSemana == 0) return null;
      if (r.hechoHoy) return 'Ya cumpliste hoy; mañana sigues.';
      return 'Hazlo hoy y quedas en ${r.hechasSemana + 1} de ${m.vecesSemana}.';
    case TipoMeta.numerica:
      final objetivo = m.objetivo ?? 1;
      final falta = objetivo - r.real;
      final u = (m.unidad ?? '').trim();
      final restantes = r.diasRestantes;
      if (restantes != null && restantes > 0) {
        final semanas = math.max(1.0, restantes / 7);
        final entero = (objetivo - objetivo.roundToDouble()).abs() < 1e-9;
        final porSemana = entero
            ? (falta / semanas).ceilToDouble()
            : _redondeoArriba(falta / semanas);
        return 'Unos ${numMeta(porSemana)}${u.isEmpty ? '' : ' $u'} por semana '
            'te llevan a la meta.';
      }
      return 'Registra tu siguiente avance.';
    case TipoMeta.hito:
      return 'Escribe el primer paso pequeño que puedas hacer hoy.';
  }
}

/// Resumen para "Mis metas" y la tarjeta de Hoy. [abrir] lo pone la capa de
/// presentación.
ResumenMeta resumirMeta(
  MetaCompleta mc,
  DateTime hoy, {
  ResumenMeta Function(ResumenMeta)? conRuta,
}) {
  final r = calcularRitmo(mc, hoy);
  final res = ResumenMeta(
    id: mc.meta.id,
    titulo: mc.meta.titulo,
    area: AreaMeta.general,
    progreso: r.progreso,
    estado: r.estado,
    detalle: r.linea,
    siguientePaso: sugerirSiguientePaso(mc, r),
    racha: r.racha,
  );
  return conRuta == null ? res : conRuta(res);
}

// ── celebraciones ─────────────────────────────────────────────────────────

/// Qué celebrar tras registrar un avance o marcar un paso: compara el ritmo
/// de antes con el de después. `null` si no hay nada que celebrar.
String? celebracion(Meta m, RitmoMetaGeneral antes, RitmoMetaGeneral despues) {
  if (despues.estado == EstadoAvanceMeta.cumplida &&
      antes.estado != EstadoAvanceMeta.cumplida) {
    return 'Lo lograste: ${m.titulo}. Bien ahí.';
  }
  if (m.tipo == TipoMeta.habito &&
      antes.faltanSemana > 0 &&
      despues.faltanSemana == 0) {
    return despues.racha >= 2
        ? 'Semana cumplida. Ya van ${despues.racha} semanas seguidas.'
        : 'Semana cumplida. Así se hace.';
  }
  if (m.tipo == TipoMeta.hito && antes.progreso < 1 && despues.progreso >= 1) {
    return 'Hiciste todos los pasos. Solo falta marcarla como cumplida.';
  }
  if (m.tipo == TipoMeta.numerica) {
    for (final hito in const [0.25, 0.5, 0.75]) {
      if (antes.progreso < hito && despues.progreso >= hito) {
        return 'Ya vas por el ${(hito * 100).round()} %. Sigue así.';
      }
    }
  }
  return null;
}
