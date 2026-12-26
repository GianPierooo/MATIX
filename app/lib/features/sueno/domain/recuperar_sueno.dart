/// Recuperar el sueño perdido: cuánto faltó, una siesta en un hueco libre de
/// hoy o acostarse un poco antes, y el aviso si mañana sale temprano. PURO.
///
/// Límites (sugerencias generales, no consejo médico). Los enlaces de cada
/// fuente están en docs/Sueno_Recuperar.md:
/// - Falta sueño por debajo de 7 h por noche (la meta de Sueño, la misma que
///   usa la Sleep Foundation para hablar de deuda de sueño).
/// - Siesta corta de unos 20 min (no más de 30): despierta sin la pesadez de
///   salir del sueño profundo. Mayo Clinic, "Napping: Do's and don'ts for
///   healthy adults".
/// - Siesta larga de unos 90 min (un ciclo completo) solo si faltó mucho; las
///   largas dan más pesadez y, tarde, estorban la noche (Sleep Foundation).
/// - Siesta a primera hora de la tarde, nunca después de las 3 pm (Mayo
///   Clinic).
/// - La siesta no reemplaza la noche: recuperar es lento y lo que más ayuda es
///   acostarse a su hora (Sleep Foundation, deuda de sueño). Por
///   eso, sin hueco, se adelanta la hora de dormir de a poco (15 o 30 min).
library;

import '../../../core/comandos/fechas_es.dart' show ahoraLima;
import 'ajuste_sueno.dart' show aLasHora;
import 'horario_sueno.dart';
import 'registro_sueno.dart';

/// Un rato ocupado (evento o tarea con hora).
typedef Intervalo = ({DateTime inicio, DateTime fin});

/// Lo que faltó dormir.
class DeudaSueno {
  const DeudaSueno({
    required this.faltaAnoche,
    required this.dormidoAnoche,
    required this.faltaSemana,
    required this.nochesConDato,
    this.anocheSinHoraDeDormir,
  });

  /// Lo que faltó anoche para llegar a 7 h (cero si durmió bien o no hay
  /// dato completo).
  final Duration faltaAnoche;

  /// Cuánto durmió anoche; null si la noche no está completa.
  final Duration? dormidoAnoche;

  /// Lo que faltó en las últimas 7 noches completas.
  final Duration faltaSemana;

  /// Cuántas de esas 7 noches están completas.
  final int nochesConDato;

  /// Anoche se levantó pero falta a qué hora se durmió: no se inventa.
  final NocheSueno? anocheSinHoraDeDormir;
}

DateTime _soloDia(DateTime p) => DateTime.utc(p.year, p.month, p.day);

DeudaSueno deudaSueno(List<NocheSueno> noches, DateTime ahora) {
  final porDia = {for (final n in noches) n.noche: n};
  final anoche = nocheDeDespertar(ahora);
  Duration faltaDe(NocheSueno? n) {
    final d = n?.dormido;
    if (d == null || d >= kSuenoMinimo) return Duration.zero;
    return kSuenoMinimo - d;
  }

  var semana = Duration.zero;
  var conDato = 0;
  for (var i = 0; i < 7; i++) {
    final n = porDia[anoche.subtract(Duration(days: i))];
    if (n?.dormido == null) continue;
    conDato++;
    semana += faltaDe(n);
  }
  final a = porDia[anoche];
  return DeudaSueno(
    faltaAnoche: faltaDe(a),
    dormidoAnoche: a?.dormido,
    faltaSemana: semana,
    nochesConDato: conDato,
    anocheSinHoraDeDormir:
        a != null && a.despertado != null && a.acostado == null ? a : null,
  );
}

/// Siesta corta: 20 min dormido + unos 10 para quedarse dormido.
const Duration kSiestaCorta = Duration(minutes: 20);

/// Siesta larga: un ciclo de unos 90 min + 10 para quedarse dormido.
const Duration kSiestaLarga = Duration(minutes: 90);
const Duration kParaDormirse = Duration(minutes: 10);

/// Desde qué hora de la tarde se sugiere siesta y cuándo tiene que acabar.
const MinutoDia kSiestaDesde = 12 * 60;
const MinutoDia kSiestaHasta = 15 * 60;

/// Además, que acabe al menos esto antes de la hora de dormir.
const Duration kSiestaAntesDeDormir = Duration(hours: 6);

/// Aire alrededor de lo que tiene agendado.
const Duration kMargenAgenda = Duration(minutes: 10);

/// Desde esto de falta anoche se sugiere recuperar (o desde [kFaltaSemana]
/// en la semana).
const Duration kFaltaAnoche = Duration(minutes: 45);
const Duration kFaltaSemana = Duration(hours: 3);

/// Desde esto de falta anoche (o [kFaltaSemanaLarga] en la semana) se ofrece
/// también la siesta larga, si hay sitio. Él elige entre corta y larga.
const Duration kFaltaParaLarga = Duration(hours: 2);
const Duration kFaltaSemanaLarga = Duration(hours: 5);

/// Una siesta que acaba a menos de esto de la hora de dormir puede costarle
/// dormirse a su hora: se le dice en una frase.
const Duration kSiestaCostosa = Duration(hours: 8);

/// Para llegar a lo primero de mañana: levantarse al menos esto antes (lo de
/// Gian: Flambo a las 9 y levantarse antes de las 7, está lejos).
const Duration kMargenSalida = Duration(hours: 2);

/// Lo que empieza antes de esto cuenta como salir temprano.
const MinutoDia kSalidaTempranoHasta = 12 * 60;

/// Desde qué hora del día se avisa lo de mañana temprano.
const MinutoDia kAvisoSalidaDesde = 17 * 60;

enum TipoSugerencia {
  /// Mañana sale temprano y la hora de despertar no alcanza.
  salidaTemprano,

  /// Anoche falta la hora de dormir: completar con un toque.
  completarNoche,

  /// Siesta en un hueco libre de hoy.
  siesta,

  /// Ya agendó la siesta de hoy.
  siestaAgendada,

  /// La siesta de hoy ya pasó: el total del día (noche + siesta).
  siestaHecha,

  /// Sin hueco: acostarse un poco antes hoy.
  acostarseAntes,
}

class SugerenciaSueno {
  const SugerenciaSueno({
    required this.tipo,
    required this.titulo,
    required this.detalle,
    this.siesta,
    this.siestaLarga,
    this.noche,
  });

  final TipoSugerencia tipo;
  final String titulo;
  final String detalle;

  /// La siesta propuesta o agendada (de acostarse a despertar).
  final Intervalo? siesta;

  /// La siesta larga, si también se ofrece: él elige entre [siesta] (corta)
  /// y esta.
  final Intervalo? siestaLarga;

  /// La noche por completar ([TipoSugerencia.completarNoche]).
  final NocheSueno? noche;
}

/// Hasta qué instante puede acabar una siesta hoy: 3 pm, y 6 h antes de su
/// hora de dormir si eso es más temprano.
DateTime finMaximoSiesta(HorarioSueno h, DateTime hoyLima) {
  final tres = instanteLima(hoyLima, kSiestaHasta);
  final dormir = h
      .nocheDe(_soloDia(hoyLima))
      .inicio
      .subtract(kSiestaAntesDeDormir);
  return dormir.isBefore(tres) ? dormir : tres;
}

/// ¿La siesta [inicio]-[fin] cabe hoy? Por la tarde, sin chocar con nada (con
/// [kMargenAgenda] de aire) y sin acabar tarde.
bool siestaCabe({
  required DateTime inicio,
  required DateTime fin,
  required List<Intervalo> ocupado,
  required HorarioSueno horario,
  required DateTime ahora,
}) {
  final hoy = _soloDia(ahoraLima(ahora));
  if (inicio.isBefore(ahora)) return false;
  if (inicio.isBefore(instanteLima(hoy, kSiestaDesde))) return false;
  if (fin.isAfter(finMaximoSiesta(horario, hoy))) return false;
  for (final o in ocupado) {
    final a = o.inicio.subtract(kMargenAgenda);
    final b = o.fin.add(kMargenAgenda);
    if (inicio.isBefore(b) && fin.isAfter(a)) return false;
  }
  return true;
}

/// El primer hueco de hoy donde entra una siesta de [dormir] (+10 min para
/// dormirse), en pasos de 5 min. Null si no hay.
Intervalo? huecoParaSiesta({
  required Duration dormir,
  required List<Intervalo> ocupado,
  required HorarioSueno horario,
  required DateTime ahora,
}) {
  final hoy = _soloDia(ahoraLima(ahora));
  final total = dormir + kParaDormirse;
  var t = instanteLima(hoy, kSiestaDesde);
  // Desde ahora + 10 min, redondeado arriba a 5 min.
  final pronto = ahora.add(const Duration(minutes: 10));
  if (pronto.isAfter(t)) t = _arriba5(pronto);
  final tope = finMaximoSiesta(horario, hoy);
  while (!t.add(total).isAfter(tope)) {
    final fin = t.add(total);
    if (siestaCabe(
      inicio: t,
      fin: fin,
      ocupado: ocupado,
      horario: horario,
      ahora: ahora,
    )) {
      return (inicio: t, fin: fin);
    }
    t = t.add(const Duration(minutes: 5));
  }
  return null;
}

DateTime _arriba5(DateTime t) {
  const paso = 5 * 60 * 1000;
  final ms = t.millisecondsSinceEpoch;
  return DateTime.fromMillisecondsSinceEpoch(
    ((ms + paso - 1) ~/ paso) * paso,
    isUtc: true,
  );
}

/// Lo primero de mañana con hora (o null).
typedef PrimeroManana = ({String titulo, DateTime inicio});

/// La sugerencia de hoy, una sola, la más importante primero: salir temprano
/// mañana, completar la noche, la siesta ya agendada, una siesta nueva o
/// acostarse antes. Null si durmió bien, si tocó "Hoy no" o si no hay nada
/// útil que decir.
SugerenciaSueno? sugerenciaSueno({
  required HorarioSueno horario,
  required List<NocheSueno> noches,
  required List<Intervalo> ocupadoHoy,
  required DateTime ahora,
  PrimeroManana? primeroManana,
  Intervalo? siestaHoy,
  bool hoyNo = false,
  DateTime? metaPlan,
}) {
  final hoy = _soloDia(ahoraLima(ahora));
  final salida = _salidaTemprano(horario, hoy, ahora, primeroManana);
  if (salida != null) return salida;
  if (hoyNo) return null;

  final deuda = deudaSueno(noches, ahora);
  final sinHora = deuda.anocheSinHoraDeDormir;
  if (sinHora != null) {
    return SugerenciaSueno(
      tipo: TipoSugerencia.completarNoche,
      titulo: 'No sé cuánto dormiste anoche',
      detalle:
          'Te levantaste a las '
          '${horaAmPm(minutoLima(sinHora.despertado!))}, pero falta a qué '
          'hora te dormiste. Complétala y te digo si te toca recuperar.',
      noche: sinHora,
    );
  }

  final d = deuda.dormidoAnoche;
  final total = totalDelDia(d, siestaHoy);
  if (siestaHoy != null && siestaHoy.fin.isAfter(ahora)) {
    return SugerenciaSueno(
      tipo: TipoSugerencia.siestaAgendada,
      titulo: 'Tu siesta de hoy',
      detalle:
          'De ${_hora(siestaHoy.inicio)} a ${_hora(siestaHoy.fin)}. Te '
          'aviso para acostarte y para levantarte.'
          '${total == null ? '' : ' Con ella sumas $total hoy.'}',
      siesta: siestaHoy,
    );
  }
  if (siestaHoy != null) {
    // Ya hizo su siesta: no se propone otra; si aún falta, acostarse antes.
    final antes = acostarseAntesHoy(
      horario: horario,
      falta: deuda.faltaAnoche - dormidoEnSiesta(siestaHoy),
      ahora: ahora,
      meta: metaPlan,
    );
    return SugerenciaSueno(
      tipo: TipoSugerencia.siestaHecha,
      titulo: 'Tu sueño de hoy',
      detalle:
          '${total == null ? 'Hiciste tu siesta.' : 'Hoy sumas $total.'}'
          '${antes == null ? '' : ' Esta noche acuéstate a las ${_hora(antes)} para terminar de recuperar.'}',
    );
  }

  final necesita =
      deuda.faltaAnoche >= kFaltaAnoche || deuda.faltaSemana >= kFaltaSemana;
  if (!necesita) return null;

  final porque = d != null && deuda.faltaAnoche > Duration.zero
      ? 'Anoche dormiste ${duracionTexto(d)}, te faltaron '
            '${duracionTexto(deuda.faltaAnoche)}.'
      : 'Esta semana te faltaron ${duracionTexto(deuda.faltaSemana)} de '
            'sueño.';

  final corta = huecoParaSiesta(
    dormir: kSiestaCorta,
    ocupado: ocupadoHoy,
    horario: horario,
    ahora: ahora,
  );
  final mucha =
      deuda.faltaAnoche >= kFaltaParaLarga ||
      deuda.faltaSemana >= kFaltaSemanaLarga;
  final larga = mucha
      ? huecoParaSiesta(
          dormir: kSiestaLarga,
          ocupado: ocupadoHoy,
          horario: horario,
          ahora: ahora,
        )
      : null;
  if (corta != null && larga != null) {
    final dormir = horario.nocheDe(hoy).inicio;
    final costosa = larga.fin.isAfter(dormir.subtract(kSiestaCostosa));
    return SugerenciaSueno(
      tipo: TipoSugerencia.siesta,
      titulo: 'Recupera con una siesta',
      detalle:
          '$porque Tienes la tarde libre. Corta: 20 min a las '
          '${_hora(corta.inicio)}, te despierto a las ${_hora(corta.fin)}. '
          'Larga: 1 h 30 min a las ${_hora(larga.inicio)}, hasta las '
          '${_hora(larga.fin)}. '
          '${costosa ? 'La larga recupera más, pero acaba tarde y puede costarte dormirte a las ${_hora(dormir)}.' : 'La larga recupera más y acaba con tiempo antes de la noche.'}'
          ' Ninguna reemplaza la noche.',
      siesta: corta,
      siestaLarga: larga,
    );
  }
  if (corta != null) {
    return SugerenciaSueno(
      tipo: TipoSugerencia.siesta,
      titulo: 'Recupera un poco con una siesta',
      detalle:
          '$porque Tienes libre a las ${_hora(corta.inicio)}: una '
          'siesta corta de 20 min, despertando a las ${_hora(corta.fin)}. '
          'Ayuda a pasar el día, pero no reemplaza la noche.',
      siesta: corta,
    );
  }

  final antes = acostarseAntesHoy(
    horario: horario,
    falta: deuda.faltaAnoche > Duration.zero
        ? deuda.faltaAnoche
        : deuda.faltaSemana,
    ahora: ahora,
    meta: metaPlan,
  );
  if (antes == null) return null;
  final normal = horario.nocheDe(hoy).inicio;
  final cuando = antes.isAfter(normal)
      ? 'acuéstate ${aLasHora(antes)}, la meta de tu plan para esta noche.'
      : 'acuéstate a las ${_hora(antes)}, '
            '${duracionTexto(normal.difference(antes))} antes de lo normal.';
  return SugerenciaSueno(
    tipo: TipoSugerencia.acostarseAntes,
    titulo: 'Hoy acuéstate un poco antes',
    detalle: '$porque Hoy no hay un buen rato para una siesta: $cuando',
  );
}

/// Lo que se duerme en una siesta (sin los minutos para dormirse).
Duration dormidoEnSiesta(Intervalo s) {
  final d = s.fin.difference(s.inicio) - kParaDormirse;
  return d.isNegative ? Duration.zero : d;
}

/// El total del día, aparte del de la noche: "4 h 31 min de noche + 20 min de
/// siesta = 4 h 51 min". Null sin dato de la noche o sin siesta.
String? totalDelDia(Duration? noche, Intervalo? siesta) {
  if (noche == null || siesta == null) return null;
  final s = dormidoEnSiesta(siesta);
  return '${duracionTexto(noche)} de noche + ${duracionTexto(s)} de siesta = '
      '${duracionTexto(noche + s)}';
}

/// La hora para acostarse hoy si le falta sueño: su hora menos lo que faltó,
/// entre 15 y 30 min, de a 15. Null si ya pasó esa hora.
///
/// Con un plan de ajuste en curso ([meta] más tarde que su hora), la meta de
/// esta noche ya es el paso de hoy: no se le resta más.
DateTime? acostarseAntesHoy({
  required HorarioSueno horario,
  required Duration falta,
  required DateTime ahora,
  DateTime? meta,
}) {
  if (falta <= Duration.zero) return null;
  final normal = horario.nocheDe(_soloDia(ahoraLima(ahora))).inicio;
  if (meta != null && meta.isAfter(normal)) {
    return meta.isAfter(ahora) ? meta : null;
  }
  var min = falta.inMinutes.clamp(15, 30);
  min = ((min + 14) ~/ 15) * 15;
  if (min > 30) min = 30;
  final t = normal.subtract(Duration(minutes: min));
  return t.isAfter(ahora) ? t : null;
}

SugerenciaSueno? _salidaTemprano(
  HorarioSueno h,
  DateTime hoy,
  DateTime ahora,
  PrimeroManana? primero,
) {
  if (primero == null) return null;
  // Solo lo de la mañana es "salir temprano".
  if (minutoLima(primero.inicio) >= kSalidaTempranoHasta) return null;
  if (minutoLima(ahora) < kAvisoSalidaDesde) return null;
  final noche = h.nocheDe(hoy);
  // Ya se acostó o ya es de madrugada: tarde para avisar.
  if (!ahora.isBefore(noche.inicio.add(const Duration(hours: 3)))) return null;
  final limite = primero.inicio.subtract(kMargenSalida);
  final que = '${primero.titulo} a las ${_hora(primero.inicio)}';
  if (!noche.alarma) {
    return SugerenciaSueno(
      tipo: TipoSugerencia.salidaTemprano,
      titulo: 'Mañana sales temprano',
      detalle:
          'Mañana tienes $que y no tienes alarma. Ponla antes de las '
          '${_hora(limite)} en Sueño.',
    );
  }
  if (!noche.fin.isAfter(limite)) return null;
  return SugerenciaSueno(
    tipo: TipoSugerencia.salidaTemprano,
    titulo: 'Mañana sales temprano',
    detalle:
        'Mañana tienes $que y tu alarma suena a las '
        '${_hora(noche.fin)}: no alcanza. Ponla antes de las '
        '${_hora(limite)} en Sueño.',
  );
}

String _hora(DateTime t) => horaAmPm(minutoLima(t));
