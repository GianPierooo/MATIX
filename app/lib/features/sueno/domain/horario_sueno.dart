/// Horario de sueño de Gian: hora de dormir y de levantarse por día de la
/// semana, todo en hora de Lima.
///
/// Convención: la "noche del lunes" empieza el lunes a la hora de dormir y
/// termina el martes a la hora de levantarse. Por eso cada día guarda la hora
/// de dormir de ESA noche y la hora de levantarse de la MAÑANA de ese día (la
/// alarma del lunes suena el lunes). Así un domingo libre (levantarse 8:00)
/// no depende de cómo se duerme el sábado.
///
/// Si la hora de dormir cae pasada la medianoche (por ejemplo 0:30), la noche
/// del lunes empieza el martes 0:30: se detecta porque es menor que mediodía.
///
/// Todo es puro: recibe instantes reales y usa [ahoraLima] / [limaAInstante].
library;

import '../../../core/formatos.dart';
import '../../../core/comandos/fechas_es.dart' show ahoraLima, limaAInstante;

/// Minutos desde la medianoche (0..1439).
typedef MinutoDia = int;

String hhmm(MinutoDia m) {
  final h = (m ~/ 60) % 24;
  final mm = m % 60;
  return '${h.toString().padLeft(2, '0')}:${mm.toString().padLeft(2, '0')}';
}

/// "10:00 pm", "6:30 am", como lo dice Gian.
String horaAmPm(MinutoDia m) {
  final h24 = (m ~/ 60) % 24;
  final mm = m % 60;
  final h12 = h24 % 12 == 0 ? 12 : h24 % 12;
  final suf = h24 < 12 ? 'am' : 'pm';
  return mm == 0 ? '$h12 $suf' : '$h12:${mm.toString().padLeft(2, '0')} $suf';
}

MinutoDia? minutoDesdeHHMM(String? s) {
  if (s == null) return null;
  final p = s.split(':');
  if (p.length < 2) return null;
  final h = int.tryParse(p[0]);
  final m = int.tryParse(p[1]);
  if (h == null || m == null || h < 0 || h > 23 || m < 0 || m > 59) {
    return null;
  }
  return h * 60 + m;
}

/// "7 h 30 min", "6 h", "45 min".
String duracionTexto(Duration d) => duracionMatix(d);

/// La meta: 7 a 8 horas (con medio punto de gracia arriba).
const Duration kSuenoMinimo = Duration(hours: 7);
const Duration kSuenoIdeal = Duration(hours: 8);
const Duration kSuenoMaximo = Duration(hours: 8, minutes: 30);

/// Lo que Gian pidió: dormir 10 pm, levantarse entre 5 y 7.
const MinutoDia kDormirPorDefecto = 22 * 60;
const MinutoDia kDespertarPorDefecto = 6 * 60;
const MinutoDia kDespertarMasTemprano = 5 * 60;
const MinutoDia kDespertarMasTarde = 7 * 60;

/// Rutina de la noche: avisos antes de la hora de dormir.
const Duration kAvisoUnaHora = Duration(minutes: 60);
const Duration kAvisoACama = Duration(minutes: 15);

/// "5 min más": cuánto y cuántas veces como máximo.
const Duration kPosponer = Duration(minutes: 5);
const int kPosponerMaximo = 2;

/// Con "comprobar que sigue de pie": a cuánto de apagarla vuelve a sonar.
const Duration kComprobarDePie = Duration(minutes: 5);

class DiaSueno {
  const DiaSueno({
    required this.dormir,
    required this.despertar,
    this.alarma = true,
  });

  /// Hora de dormir de la noche que empieza ese día.
  final MinutoDia dormir;

  /// Hora de levantarse de la mañana de ese día.
  final MinutoDia despertar;

  /// Si suena la alarma esa mañana.
  final bool alarma;

  DiaSueno copyWith({MinutoDia? dormir, MinutoDia? despertar, bool? alarma}) =>
      DiaSueno(
        dormir: dormir ?? this.dormir,
        despertar: despertar ?? this.despertar,
        alarma: alarma ?? this.alarma,
      );

  @override
  bool operator ==(Object other) =>
      other is DiaSueno &&
      other.dormir == dormir &&
      other.despertar == despertar &&
      other.alarma == alarma;

  @override
  int get hashCode => Object.hash(dormir, despertar, alarma);
}

/// Una noche concreta: de cuándo a cuándo (instantes UTC).
class NocheProgramada {
  const NocheProgramada({
    required this.diaLima,
    required this.inicio,
    required this.fin,
    required this.alarma,
  });

  /// El día de Lima en que empieza la noche (00:00, contenedor UTC sin zona).
  final DateTime diaLima;
  final DateTime inicio;
  final DateTime fin;

  /// Si la alarma suena en [fin].
  final bool alarma;

  Duration get duracion => fin.difference(inicio);
  bool contiene(DateTime instante) =>
      !instante.isBefore(inicio) && instante.isBefore(fin);
}

class HorarioSueno {
  HorarioSueno(Map<int, DiaSueno> dias)
    : dias = Map.unmodifiable({
        for (var d = 1; d <= 7; d++) d: dias[d] ?? porDefecto,
      });

  static const porDefecto = DiaSueno(
    dormir: kDormirPorDefecto,
    despertar: kDespertarPorDefecto,
  );

  factory HorarioSueno.igual(DiaSueno d) =>
      HorarioSueno({for (var i = 1; i <= 7; i++) i: d});

  /// 1 = lunes … 7 = domingo.
  final Map<int, DiaSueno> dias;

  DiaSueno dia(int weekday) => dias[weekday]!;

  HorarioSueno conDia(int weekday, DiaSueno d) =>
      HorarioSueno({...dias, weekday: d});

  bool get todosIguales => dias.values.toSet().length == 1;

  static DateTime _soloDia(DateTime pared) =>
      DateTime.utc(pared.year, pared.month, pared.day);

  /// Si la hora de dormir es de madrugada (antes de mediodía), la noche
  /// "del lunes" se acuesta ya el martes.
  static bool _dormirDeMadrugada(MinutoDia m) => m < 12 * 60;

  /// La noche que empieza el día de Lima [diaLima] (se ignora la hora).
  NocheProgramada nocheDe(DateTime diaLima) {
    final dia = _soloDia(diaLima);
    final hoy = dia.weekday;
    final manana = dia.add(const Duration(days: 1));
    final d = dias[hoy]!;
    final sig = dias[manana.weekday]!;
    final baseDormir = _dormirDeMadrugada(d.dormir) ? manana : dia;
    final inicioPared = baseDormir.add(Duration(minutes: d.dormir));
    var finPared = manana.add(Duration(minutes: sig.despertar));
    // Horario raro (despertar antes de acostarse): la noche dura al menos 1 h
    // para no tener franjas negativas.
    if (!finPared.isAfter(inicioPared)) {
      finPared = inicioPared.add(const Duration(hours: 1));
    }
    return NocheProgramada(
      diaLima: dia,
      inicio: limaAInstante(inicioPared),
      fin: limaAInstante(finPared),
      alarma: sig.alarma,
    );
  }

  /// Horas que salen si cumple el horario la noche de [weekday].
  Duration horasNoche(int weekday) {
    // Un lunes cualquiera fijo para calcular (2026-12-14 es lunes).
    final base = DateTime.utc(2026, 12, 14 + (weekday - 1));
    return nocheDe(base).duracion;
  }

  /// Días cuya noche deja menos de 7 h.
  List<int> diasCortos() => [
    for (var d = 1; d <= 7; d++)
      if (horasNoche(d) < kSuenoMinimo) d,
  ];

  /// La noche en curso que contiene [instante], si la hay.
  NocheProgramada? franjaQueContiene(DateTime instante) {
    final dia = _soloDia(ahoraLima(instante));
    for (final delta in const [-1, 0]) {
      final n = nocheDe(dia.add(Duration(days: delta)));
      if (n.contiene(instante)) return n;
    }
    return null;
  }

  /// ¿A esa hora Gian debería estar durmiendo? (Para silenciar avisos.)
  bool enSueno(DateTime instante) => franjaQueContiene(instante) != null;

  /// La próxima noche que todavía no termina (la en curso o la siguiente).
  NocheProgramada proximaNoche(DateTime ahora) {
    final dia = _soloDia(ahoraLima(ahora));
    for (final delta in const [-1, 0, 1]) {
      final n = nocheDe(dia.add(Duration(days: delta)));
      if (n.fin.isAfter(ahora)) return n;
    }
    return nocheDe(dia.add(const Duration(days: 2)));
  }

  /// Próximas [n] alarmas (instante UTC) después de [ahora], saltando las
  /// mañanas sin alarma.
  List<DateTime> proximasAlarmas(DateTime ahora, {int n = 7}) {
    final dia = _soloDia(ahoraLima(ahora));
    final out = <DateTime>[];
    for (var delta = -1; out.length < n && delta < 15; delta++) {
      final noche = nocheDe(dia.add(Duration(days: delta)));
      if (noche.alarma && noche.fin.isAfter(ahora)) out.add(noche.fin);
    }
    return out;
  }

  /// La próxima noche cuya hora de dormir todavía no llega (para programar
  /// la rutina de la noche).
  NocheProgramada proximaHoraDeDormir(DateTime ahora) {
    final dia = _soloDia(ahoraLima(ahora));
    for (final delta in const [-1, 0, 1]) {
      final n = nocheDe(dia.add(Duration(days: delta)));
      if (n.inicio.isAfter(ahora)) return n;
    }
    return nocheDe(dia.add(const Duration(days: 2)));
  }

  // ---- Persistencia (filas de `sueno_horario`) ----

  static HorarioSueno desdeFilas(List<Map<String, dynamic>> filas) {
    final m = <int, DiaSueno>{};
    for (final f in filas) {
      final dia = (f['dia_semana'] as num?)?.toInt();
      final dormir = minutoDesdeHHMM(f['dormir'] as String?);
      final despertar = minutoDesdeHHMM(f['despertar'] as String?);
      if (dia == null || dia < 1 || dia > 7) continue;
      if (dormir == null || despertar == null) continue;
      m[dia] = DiaSueno(
        dormir: dormir,
        despertar: despertar,
        alarma: (f['alarma'] as bool?) ?? true,
      );
    }
    return HorarioSueno(m);
  }

  List<Map<String, dynamic>> aFilas() => [
    for (final e in dias.entries)
      {
        'dia_semana': e.key,
        'dormir': hhmm(e.value.dormir),
        'despertar': hhmm(e.value.despertar),
        'alarma': e.value.alarma,
      },
  ];
}

/// Avisos de la rutina de la noche que tocan para [noche].
class AvisoRutina {
  const AvisoRutina({
    required this.clave,
    required this.cuando,
    required this.titulo,
    required this.cuerpo,
    required this.conBoton,
  });

  final String clave;
  final DateTime cuando;
  final String titulo;
  final String cuerpo;

  /// Lleva el botón "Me voy a dormir".
  final bool conBoton;
}

List<AvisoRutina> rutinaNoche(NocheProgramada noche, DateTime ahora) {
  final h = horaAmPm(_minutoLima(noche.inicio));
  final todos = [
    AvisoRutina(
      clave: 'una-hora',
      cuando: noche.inicio.subtract(kAvisoUnaHora),
      titulo: 'En una hora a dormir',
      cuerpo:
          'Ve cerrando el día: a las $h toca cama. Suelta las pantallas '
          'de a pocos.',
      conBoton: false,
    ),
    AvisoRutina(
      clave: 'a-cama',
      cuando: noche.inicio.subtract(kAvisoACama),
      titulo: 'Hora de ir a la cama',
      cuerpo:
          'Cuando te acuestes, toca "Me voy a dormir" y yo cuento tus '
          'horas.',
      conBoton: true,
    ),
  ];
  return [
    for (final a in todos)
      if (a.cuando.isAfter(ahora)) a,
  ];
}

MinutoDia _minutoLima(DateTime instante) {
  final p = ahoraLima(instante);
  return p.hour * 60 + p.minute;
}

MinutoDia minutoLima(DateTime instante) => _minutoLima(instante);
