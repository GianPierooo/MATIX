/// Fechas ampliadas del asistente sin IA (docs/Asistente_Sin_IA.md, fase 3).
///
/// `fechas_es.parsear` sigue siendo el parser ESTRICTO compartido con Python
/// (si duda, null). Este módulo va una capa encima y entiende lo que la gente
/// dice de verdad, siempre de forma determinista y pura:
///
/// - «a las 5» sin a. m./p. m.: elige la lectura razonable (1 a 6 de la
///   tarde, 7 a 11 la próxima que toque, 12 mediodía) y deja la otra en
///   [LecturaFecha.alternativa] para mostrarla como chip.
/// - «en 2 horas», «en media hora», «en hora y media», «en 20 minutos».
/// - «el finde», «esta semana», «la próxima semana», «a fin de mes».
/// - Rangos: «de 3 a 5», «entre las 9 y las 11», «desde las 4 hasta las 6»,
///   y duraciones «por 2 horas», «durante media hora».
/// - Recurrencia: «cada lunes», «los martes y jueves», «todos los días a las
///   7», «de lunes a viernes», «cada 15», «cada 2 semanas», «cada mes».
///
/// Lo que sigue siendo vago («más tarde», «al rato») devuelve null: quien
/// llama pregunta. Las fechas son hora de pared de Lima (ver `fechas_es`).
/// Fixtures: `docs/fixtures/fechas_ampliadas.json` (el cerebro de Python ya
/// no corre; este módulo es solo de la app).
library;

import 'package:matix/core/formatos.dart';
import 'fechas_es.dart';

enum FrecuenciaLeida { diaria, semanal, mensual }

/// Regla de repetición leída de la frase. [diasSemana] usa 1 = lunes …
/// 7 = domingo (como `DateTime.weekday`).
class RecurrenciaLeida {
  const RecurrenciaLeida(
    this.frecuencia, {
    this.intervalo = 1,
    this.diasSemana = const {},
    this.diaMes,
    this.quincena = false,
  });

  final FrecuenciaLeida frecuencia;
  final int intervalo;
  final Set<int> diasSemana;
  final int? diaMes;

  /// "Cada quincena": empieza el 15 o el último día del mes que venga.
  final bool quincena;

  /// "cada lunes y jueves", "todos los días", "cada 15 del mes"...
  String describir() {
    switch (frecuencia) {
      case FrecuenciaLeida.diaria:
        return intervalo == 1 ? 'todos los días' : 'cada $intervalo días';
      case FrecuenciaLeida.semanal:
        final d = diasSemana.toList()..sort();
        if (d.length == 5 && d.first == 1 && d.last == 5) {
          return 'de lunes a viernes';
        }
        final nombres = [for (final x in d) _nombreDia[x - 1]];
        final lista = nombres.length == 1
            ? nombres.single
            : '${nombres.sublist(0, nombres.length - 1).join(', ')} y '
                  '${nombres.last}';
        return intervalo == 1
            ? 'cada $lista'
            : 'cada $intervalo semanas, el $lista';
      case FrecuenciaLeida.mensual:
        final cada = intervalo == 1 ? 'cada mes' : 'cada $intervalo meses';
        return diaMes == null
            ? cada
            : diaMes == 31
            ? '$cada, el último día'
            : '$cada, el $diaMes';
    }
  }

  Map<String, Object?> aJson() => {
    'frecuencia': frecuencia.name,
    'intervalo': intervalo,
    'dias_semana': (diasSemana.toList()..sort()),
    'dia_mes': diaMes,
  };
}

/// Lo que se entendió de la frase. [inicio] y [fin] son hora de pared de
/// Lima. [horaSupuesta]: la hora no decía a. m./p. m. y se eligió una.
class LecturaFecha {
  const LecturaFecha({
    required this.inicio,
    required this.textoLimpio,
    this.fin,
    this.alternativa,
    this.recurrencia,
    this.horaSupuesta = false,
  });

  /// La misma lectura con [alternativa] como hora elegida (y la elegida
  /// como alternativa). Corre también el fin, si lo hay.
  LecturaFecha conLaOtra() {
    final alt = alternativa;
    if (alt == null) return this;
    final corrimiento = alt.difference(inicio);
    return LecturaFecha(
      inicio: alt,
      fin: fin?.add(corrimiento),
      alternativa: inicio,
      recurrencia: recurrencia,
      horaSupuesta: horaSupuesta,
      textoLimpio: textoLimpio,
    );
  }

  final DateTime inicio;
  final DateTime? fin;

  /// La otra lectura razonable (para un chip de corrección), o null.
  final DateTime? alternativa;
  final RecurrenciaLeida? recurrencia;
  final bool horaSupuesta;
  final String textoLimpio;

  /// True si entendió algo que `parsear` solo no entiende.
  bool get esAmpliada =>
      fin != null || alternativa != null || recurrencia != null || horaSupuesta;

  Map<String, Object?> aJson() => {
    'inicio': isoPared(inicio),
    'fin': fin == null ? null : isoPared(fin!),
    'alternativa': alternativa == null ? null : isoPared(alternativa!),
    'recurrencia': recurrencia?.aJson(),
    'hora_supuesta': horaSupuesta,
    'texto_limpio': textoLimpio,
  };
}

/// "5 am", "8:30 pm", "12 pm".
String horaCorta(DateTime pared) {
  final h12 = pared.hour % 12 == 0 ? 12 : pared.hour % 12;
  final mm = pared.minute == 0
      ? ''
      : ':${pared.minute.toString().padLeft(2, '0')}';
  return '$h12$mm ${sufijoMatix(pared.hour)}';
}

const List<String> _nombreDia = [
  'lunes',
  'martes',
  'miércoles',
  'jueves',
  'viernes',
  'sábado',
  'domingo',
];

const Map<String, int> _diaNum = {
  'lunes': 1,
  'martes': 2,
  'miercoles': 3,
  'jueves': 4,
  'viernes': 5,
  'sabado': 6,
  'sabados': 6,
  'domingo': 7,
  'domingos': 7,
};

const String _diaRe =
    r'(lunes|martes|miercoles|jueves|viernes|sabados?|domingos?)';

// ── Piezas que se recortan de la frase ──────────────────────────────────────

/// Texto de trabajo: se va "borrando" con espacios lo ya entendido. Como
/// `normFecha` preserva la longitud, los índices sirven en los dos.
class _Frase {
  _Frase(this.texto);
  String texto;
  String get norm => normFecha(texto);

  RegExpMatch? cortar(RegExp re) {
    final m = re.firstMatch(norm);
    if (m != null) {
      texto = texto.replaceRange(m.start, m.end, ' ' * (m.end - m.start));
    }
    return m;
  }
}

int? _numero(String s) {
  final t = s.trim();
  final n = int.tryParse(t);
  if (n != null) return n;
  return switch (t) {
    'un' || 'una' || 'uno' => 1,
    'dos' => 2,
    'tres' => 3,
    'cuatro' => 4,
    'cinco' => 5,
    'seis' => 6,
    'diez' => 10,
    'quince' => 15,
    'veinte' => 20,
    'treinta' => 30,
    _ => null,
  };
}

const String _numRe =
    r'(\d{1,3}|un|una|uno|dos|tres|cuatro|cinco|seis|diez|quince|veinte|treinta)';

/// "media hora", "hora y media", "2 horas y media", "45 minutos", "un cuarto
/// de hora" → minutos. Devuelve null si no es una duración.
int? _minutos(RegExpMatch m) {
  final txt = m.group(1)!.trim();
  if (RegExp(r'^media\s+hora$').hasMatch(txt)) return 30;
  if (RegExp(r'^(?:un\s+)?cuarto\s+de\s+hora$').hasMatch(txt)) return 15;
  if (RegExp(r'^(?:una\s+)?hora\s+y\s+media$').hasMatch(txt)) return 90;
  final h = RegExp('^$_numRe\\s+horas?(\\s+y\\s+media)?\$').firstMatch(txt);
  if (h != null) {
    final n = _numero(h.group(1)!);
    if (n == null) return null;
    return n * 60 + (h.group(2) != null ? 30 : 0);
  }
  final mi = RegExp('^$_numRe\\s+(?:minutos?|mins?)\$').firstMatch(txt);
  if (mi != null) return _numero(mi.group(1)!);
  return null;
}

const String _duracionRe =
    '(media\\s+hora|(?:un\\s+)?cuarto\\s+de\\s+hora|(?:una\\s+)?hora\\s+y\\s+media|'
    '$_numRe\\s+horas?(?:\\s+y\\s+media)?|$_numRe\\s+(?:minutos?|mins?))';

final RegExp _reRelativo = RegExp('\\b(?:en|dentro\\s+de)\\s+$_duracionRe\\b');
final RegExp _reDuracion = RegExp('\\b(?:por|durante|x)\\s+$_duracionRe\\b');

// Recurrencia.
final RegExp _reDiario = RegExp(
  r'\b(?:todos\s+los\s+dias|cada\s+dia|a\s+diario|diariamente|diario|'
  r'todas\s+las\s+(?:mananas|tardes|noches))\b',
);
final RegExp _reLaborables = RegExp(
  r'\b(?:(?:todos\s+los\s+dias\s+)?de\s+lunes\s+a\s+viernes|'
  r'(?:los\s+)?dias\s+de\s+semana|entre\s+semana|dias\s+laborables)\b',
);
final RegExp _reCadaN = RegExp(
  r'\bcada\s+(\d{1,2}|dos|tres|cuatro)\s+(dias|semanas|meses)\b',
);
final RegExp _reDias = RegExp(
  '\\b(?:(?:todos\\s+los|todas\\s+las|cada)\\s+|los\\s+(?=$_diaRe\\b))'
  '$_diaRe(?:\\s*(?:,|y|e)\\s*(?:los\\s+)?$_diaRe)*\\b',
);
final RegExp _reDiaMes = RegExp(
  r'\b(?:cada|todos\s+los)\s+(\d{1,2})(?:\s+(?:de\s+cada\s+mes|del\s+mes|de\s+mes))?\b'
  r'(?!\s*(?:dias|semanas|meses|horas|minutos|:))',
);

/// "cada fin de mes", "el último día de cada mes".
final RegExp _reCadaFinMes = RegExp(
  r'\b(?:(?:a\s+|el\s+|al\s+)?(?:cada|todos\s+los)\s+fin(?:es)?\s+de\s+mes|(?:a\s+|al\s+|el\s+)?(?:fin|final|ultimo\s+dia)\s+de\s+(?:cada\s+mes|todos\s+los\s+meses)|(?:cada|todos\s+los)\s+ultimos?\s+dias?\s+del?\s+mes)\b',
);
final RegExp _reCadaFinde = RegExp(
  r'\b(?:cada|todos\s+los)\s+(?:fin(?:es)?\s+de\s+semana|findes?)\b',
);
final RegExp _reQuincenal = RegExp(
  r'\b(?:cada\s+quincena|todas\s+las\s+quincenas|quincenal(?:mente)?)\b',
);
final RegExp _reCadaSemana = RegExp(
  r'\b(?:cada\s+semana|todas\s+las\s+semanas|semanal(?:mente)?)\b',
);
final RegExp _reCadaMes = RegExp(
  r'\b(?:cada\s+mes|todos\s+los\s+meses|mensual(?:mente)?)\b',
);

// Días especiales.
final RegExp _reFinde = RegExp(
  r'\b(?:para\s+)?(?:este\s+|el\s+)?(proximo\s+|siguiente\s+)?'
  r'(?:finde|fin\s+de\s+semana)(\s+que\s+viene)?\b',
);
final RegExp _reEstaSemana = RegExp(r'\b(?:para\s+)?esta\s+semana\b');
final RegExp _reProximaSemana = RegExp(
  r'\b(?:para\s+)?(?:la\s+)?(?:proxima\s+semana|semana\s+que\s+viene|'
  r'siguiente\s+semana)\b',
);
final RegExp _reFinMes = RegExp(
  r'\b(?:a\s+|para\s+|al\s+)?(?:fin|final|finales)\s+de(?:l)?\s+mes\b',
);

final RegExp _reTemprano = RegExp(r'\b(?:bien\s+|muy\s+)?temprano\b');

const List<String> _nombreDiaSinTilde = [
  'lunes',
  'martes',
  'miercoles',
  'jueves',
  'viernes',
  'sabado',
  'domingo',
];

// Horas.
const String _horaRe = r'(\d{1,2})(?::(\d{2}))?(?:\s*([ap])\.?\s?m\.?)?';
final RegExp _reRango = RegExp(
  '\\b(?:de|desde)\\s+(?:las?\\s+)?$_horaRe\\s+(?:a|hasta)\\s+(?:las?\\s+)?'
  '$_horaRe(?:\\s+de\\s+la\\s+(manana|tarde|noche))?\\b'
  '|\\bentre\\s+(?:las?\\s+)?$_horaRe\\s+y\\s+(?:las?\\s+)?$_horaRe'
  '(?:\\s+de\\s+la\\s+(manana|tarde|noche))?\\b',
);
final RegExp _reHoraSuelta = RegExp(
  r'\ba\s+la?s?\s+(\d{1,2})(?::(\d{2}))?(?![:\d])'
  r'(?!\s*(?:[ap]\.?\s?m\b|de\s+la\s+(?:manana|tarde|noche|madrugada)))',
);
final RegExp _reFranja = RegExp(
  r'\b(?:en|por|esta|este)\s+(?:la\s+)?(manana|tarde|noche)\b',
);
final RegExp _reCueDia = RegExp(
  r'\b(?:hoy|manana|pasado\s+manana|lunes|martes|miercoles|jueves|viernes|'
  r'sabado|domingo)\b|\ben\s+\d{1,2}\s+(?:dias?|semanas?)\b|\bel\s+\d{1,2}\b',
);
final RegExp _reCueHora = RegExp(
  r'\b\d{1,2}(?::\d{2})?\s*[ap]\.?\s?m\b|\bde\s+la\s+(?:manana|tarde|noche|'
  r'madrugada)\b|\b\d{1,2}:\d{2}\b|\b(?:en|por|esta|este)\s+(?:la\s+)?'
  r'(?:manana|tarde|noche)\b|\bmedio\s?dia\b',
);

class _HoraLeida {
  const _HoraLeida(this.h, this.m, this.mer);
  final int h;
  final int m;

  /// 'a', 'p' o null si no lo dijo.
  final String? mer;

  /// 24 h si es explícita (con meridiano o mayor que 12).
  int? get h24 {
    if (h > 12) return h <= 23 ? h : null;
    if (mer == null) return h == 0 ? 0 : null;
    return h % 12 + (mer == 'p' ? 12 : 0);
  }
}

DateTime _dia(DateTime d) => DateTime.utc(d.year, d.month, d.day);
DateTime _en(DateTime dia, int h, int m) =>
    DateTime.utc(dia.year, dia.month, dia.day, h, m);

/// Lecturas en 24 h de una hora sin meridiano, en orden de preferencia.
List<int> _lecturas(int h) {
  if (h == 12) return const [12, 0];
  if (h >= 1 && h <= 6) return [h + 12, h];
  return [h, h + 12]; // 7 a 11
}

/// Próxima vez que el reloj marca [h]:[m] después de [ahora].
DateTime _proxima(DateTime ahora, int h, int m) {
  final hoy = _en(_dia(ahora), h, m);
  return hoy.isAfter(ahora)
      ? hoy
      : _en(_dia(ahora).add(const Duration(days: 1)), h, m);
}

/// Resuelve una hora sin meridiano. [dia]: si la frase fijó el día. Devuelve
/// (elegida, alternativa).
(DateTime, DateTime?)? _resolverAmbigua(
  int h,
  int m,
  DateTime ahora,
  DateTime? dia, {
  String? franja,
}) {
  if (h < 1 || h > 12 || m > 59) return null;
  var lect = _lecturas(h);
  if (franja != null) {
    final pm = franja != 'manana';
    final elegida = h % 12 + (pm ? 12 : 0);
    lect = [elegida];
  }
  if (dia != null) {
    final opciones = [for (final x in lect) _en(dia, x, m)];
    final futuras = opciones.where((o) => o.isAfter(ahora)).toList();
    if (futuras.isEmpty) return null;
    final elegida = futuras.first;
    final otra = opciones.where((o) => o != elegida && o.isAfter(ahora));
    return (elegida, otra.isEmpty ? null : otra.first);
  }
  final proximas = [for (final x in lect) _proxima(ahora, x, m)];
  var elegida = proximas.first;
  // De 7 a 11 no hay preferencia fuerte: gana la que llega antes.
  if (h >= 7 &&
      h <= 11 &&
      proximas.length == 2 &&
      proximas[1].isBefore(proximas[0])) {
    elegida = proximas[1];
  }
  final otra = proximas.where((o) => o != elegida);
  return (elegida, otra.isEmpty ? null : otra.first);
}

/// Primer día que cumple la regla, desde [desde] (incluido).
DateTime? _primerDia(RecurrenciaLeida r, DateTime desde) {
  for (var i = 0; i < 400; i++) {
    final d = desde.add(Duration(days: i));
    final ok = switch (r.frecuencia) {
      FrecuenciaLeida.diaria =>
        !r.quincena ||
            d.day == 15 ||
            d.add(const Duration(days: 1)).day == 1,
      FrecuenciaLeida.semanal =>
        r.diasSemana.isEmpty || r.diasSemana.contains(d.weekday),
      // "Cada 31" y "cada fin de mes" caen el último día si el mes es corto.
      FrecuenciaLeida.mensual =>
        r.diaMes == null ||
            d.day == r.diaMes ||
            d.day < r.diaMes! && d.add(const Duration(days: 1)).day == 1,
    };
    if (ok) return d;
  }
  return null;
}

RecurrenciaLeida? _leerRecurrencia(_Frase f, DateTime ahora) {
  var m = f.cortar(_reLaborables);
  if (m != null) {
    return const RecurrenciaLeida(
      FrecuenciaLeida.semanal,
      diasSemana: {1, 2, 3, 4, 5},
    );
  }
  if (f.cortar(_reCadaFinMes) != null) {
    return const RecurrenciaLeida(FrecuenciaLeida.mensual, diaMes: 31);
  }
  if (f.cortar(_reCadaFinde) != null) {
    return const RecurrenciaLeida(FrecuenciaLeida.semanal, diasSemana: {6});
  }
  if (f.cortar(_reQuincenal) != null) {
    return const RecurrenciaLeida(
      FrecuenciaLeida.diaria,
      intervalo: 15,
      quincena: true,
    );
  }
  m = f.cortar(_reCadaN);
  if (m != null) {
    final n = _numero(m.group(1)!) ?? 1;
    final unidad = m.group(2)!;
    if (unidad == 'dias') {
      return RecurrenciaLeida(FrecuenciaLeida.diaria, intervalo: n);
    }
    if (unidad == 'semanas') {
      final dias = f.cortar(RegExp('\\b(?:los|el)\\s+$_diaRe\\b'));
      return RecurrenciaLeida(
        FrecuenciaLeida.semanal,
        intervalo: n,
        diasSemana: {dias == null ? ahora.weekday : _diaNum[dias.group(1)]!},
      );
    }
    return RecurrenciaLeida(
      FrecuenciaLeida.mensual,
      intervalo: n,
      diaMes: ahora.day,
    );
  }
  m = f.cortar(_reDias);
  if (m != null) {
    final dias = {
      for (final d in RegExp(_diaRe).allMatches(m.group(0)!))
        _diaNum[d.group(1)]!,
    };
    return RecurrenciaLeida(FrecuenciaLeida.semanal, diasSemana: dias);
  }
  m = f.cortar(_reDiario);
  if (m != null) return const RecurrenciaLeida(FrecuenciaLeida.diaria);
  m = f.cortar(_reDiaMes);
  if (m != null) {
    final d = int.parse(m.group(1)!);
    if (d < 1 || d > 31) return null;
    return RecurrenciaLeida(FrecuenciaLeida.mensual, diaMes: d);
  }
  m = f.cortar(_reCadaSemana);
  if (m != null) {
    final dia = f.cortar(RegExp('\\b(?:los|el)\\s+$_diaRe\\b'));
    return RecurrenciaLeida(
      FrecuenciaLeida.semanal,
      diasSemana: {dia == null ? ahora.weekday : _diaNum[dia.group(1)]!},
    );
  }
  m = f.cortar(_reCadaMes);
  if (m != null) {
    final dia = f.cortar(RegExp(r'\b(?:el|los)\s+(\d{1,2})\b'));
    final n = dia == null ? ahora.day : int.parse(dia.group(1)!);
    return RecurrenciaLeida(FrecuenciaLeida.mensual, diaMes: n);
  }
  return null;
}

/// Día especial (finde, esta semana...). Devuelve (día, hora por defecto,
/// día alternativo).
(DateTime, int, DateTime?)? _leerDiaEspecial(_Frase f, DateTime ahora) {
  final hoy = _dia(ahora);
  final wd = hoy.weekday; // 1 lunes … 7 domingo
  var m = f.cortar(_reFinde);
  if (m != null) {
    final proximo = m.group(1) != null || m.group(2) != null;
    var sab = hoy.add(Duration(days: (6 - wd) % 7));
    if (wd == 7) sab = hoy.subtract(const Duration(days: 1));
    if (proximo && wd >= 6) sab = sab.add(const Duration(days: 7));
    final dom = sab.add(const Duration(days: 1));
    return (sab, 9, dom);
  }
  m = f.cortar(_reEstaSemana);
  if (m != null) {
    // Plazo de la semana: viernes 6 p. m.; ya en el finde, domingo 8 p. m.
    final vie = hoy.add(Duration(days: 5 - wd));
    if (wd <= 5 && _en(vie, 18, 0).isAfter(ahora)) return (vie, 18, null);
    final dom = hoy.add(Duration(days: 7 - wd));
    return (dom, 20, null);
  }
  m = f.cortar(_reProximaSemana);
  if (m != null) {
    return (hoy.add(Duration(days: 8 - wd)), 9, null);
  }
  m = f.cortar(_reFinMes);
  if (m != null) {
    var ult = DateTime.utc(hoy.year, hoy.month + 1, 0);
    if (!_en(ult, 18, 0).isAfter(ahora)) {
      ult = DateTime.utc(hoy.year, hoy.month + 2, 0);
    }
    return (ult, 18, null);
  }
  return null;
}

/// Lee la frase entera. Si no hay nada de fecha, o queda algo vago, null.
LecturaFecha? interpretarFecha(String texto, DateTime ahora) {
  if (texto.trim().isEmpty) return null;
  final f = _Frase(texto);

  // 1) "en 2 horas": cuenta desde ahora, no admite más piezas de fecha.
  final rel = f.cortar(_reRelativo);
  if (rel != null) {
    final min = _minutos(rel);
    if (min == null || min <= 0 || min > 24 * 60) return null;
    if (_reCueDia.hasMatch(f.norm) || _reCueHora.hasMatch(f.norm)) return null;
    final base = DateTime.utc(
      ahora.year,
      ahora.month,
      ahora.day,
      ahora.hour,
      ahora.minute,
    );
    final dur = f.cortar(_reDuracion);
    final inicio = base.add(Duration(minutes: min));
    final durMin = dur == null ? null : _minutos(dur);
    return LecturaFecha(
      inicio: inicio,
      fin: durMin == null ? null : inicio.add(Duration(minutes: durMin)),
      textoLimpio: _limpio(f.texto),
    );
  }

  final rec = _leerRecurrencia(f, ahora);
  final especial = _leerDiaEspecial(f, ahora);

  // 2) Rango de horas o duración.
  _HoraLeida? horaIni;
  _HoraLeida? horaFin;
  final rango = f.cortar(_reRango);
  if (rango != null) {
    final g = rango.group(1) != null ? 1 : 8;
    final franja = rango.group(g + 6);
    String? merFin = rango.group(g + 5);
    if (merFin == null && franja != null)
      merFin = franja == 'manana' ? 'a' : 'p';
    horaIni = _HoraLeida(
      int.parse(rango.group(g)!),
      int.parse(rango.group(g + 1) ?? '0'),
      rango.group(g + 2),
    );
    horaFin = _HoraLeida(
      int.parse(rango.group(g + 3)!),
      int.parse(rango.group(g + 4) ?? '0'),
      merFin,
    );
    // "de 9 a 12", "de 11 a 1": el rango cruza el mediodía, así que empieza
    // en la mañana y termina en la tarde (no hay otra lectura sensata).
    if (horaIni.mer == null &&
        horaFin.mer == null &&
        horaIni.h <= 12 &&
        horaFin.h <= 12 &&
        horaFin.h % 12 < horaIni.h % 12) {
      horaIni = _HoraLeida(horaIni.h, horaIni.m, 'a');
      horaFin = _HoraLeida(horaFin.h, horaFin.m, 'p');
    }
    // El meridiano dicho en un extremo vale para el otro.
    if (horaIni.mer == null && horaFin.mer != null && horaIni.h <= 12) {
      final mismo = horaIni.h % 12 <= horaFin.h % 12;
      final mer = mismo ? horaFin.mer : (horaFin.mer == 'p' ? 'a' : 'p');
      horaIni = _HoraLeida(horaIni.h, horaIni.m, mer);
    }
  }
  final dur = f.cortar(_reDuracion);
  final durMin = dur == null ? null : _minutos(dur);

  // 3) Hora suelta sin meridiano ("a las 5", "a las 9:30").
  if (horaIni == null) {
    final suelta = f.cortar(_reHoraSuelta);
    if (suelta != null) {
      final h = int.parse(suelta.group(1)!);
      final mm = int.parse(suelta.group(2) ?? '0');
      horaIni = _HoraLeida(h, mm, null);
    }
  }
  final franjaM = horaIni != null && horaIni.mer == null
      ? f.cortar(_reFranja)
      : null;

  // "mañana temprano": a primera hora (7 a. m.) si no dice otra.
  final temprano = f.cortar(_reTemprano) != null;

  // "el jueves" dicho un jueves, sin hora: es el de la otra semana.
  final hoyNombrado = RegExp(
    '\\bel\\s+(${_nombreDiaSinTilde[ahora.weekday - 1]})\\b',
  ).firstMatch(f.norm);
  if (hoyNombrado != null && !_reCueHora.hasMatch(f.norm) && horaIni == null) {
    f.texto = f.texto.replaceRange(
      hoyNombrado.start,
      hoyNombrado.end,
      'el próximo ${hoyNombrado.group(1)}',
    );
  }

  final nadaNuevo =
      rec == null &&
      especial == null &&
      horaIni == null &&
      durMin == null &&
      !temprano;

  // 4) Lo que queda va al parser estricto. Para sacar el DÍA se le pasa la
  // medianoche: «hoy» con hora por defecto ya pasada sigue siendo hoy (la
  // hora final se valida al armar el inicio).
  final restoNorm = f.norm;
  final rReal = parsear(f.texto, ahora);
  final r = rReal ?? parsear(f.texto, _dia(ahora));
  if (r == null && haySenalDeFecha(f.texto) && restoNorm.trim().isNotEmpty) {
    // Queda algo vago o recurrente sin leer ("más tarde", "cada tanto").
    final quedaCue =
        _reCueDia.hasMatch(restoNorm) ||
        _reCueHora.hasMatch(restoNorm) ||
        RegExp(
          r'\b(mas tarde|luego|al rato|en un rato|pronto|ahorita|todos los|'
          r'todas las|cada)\b',
        ).hasMatch(restoNorm);
    if (quedaCue) return null;
  }
  if (nadaNuevo) {
    if (rReal != null) {
      return LecturaFecha(inicio: rReal.fecha, textoLimpio: rReal.textoLimpio);
    }
    // "hoy" sin hora cuando las 9 ya pasaron: para hoy en la noche.
    if (r != null &&
        _dia(r.fecha) == _dia(ahora) &&
        !_reCueHora.hasMatch(restoNorm)) {
      final noche = _en(_dia(ahora), 20, 0);
      if (noche.isAfter(ahora)) {
        return LecturaFecha(inicio: noche, textoLimpio: r.textoLimpio);
      }
    }
    return null;
  }
  final limpio = r?.textoLimpio ?? _limpio(f.texto);

  // Día fijado: por día especial, por el parser (si había cue de día) o por
  // la recurrencia (primera ocurrencia).
  DateTime? dia;
  DateTime? diaAlt;
  var horaDefecto = temprano ? 7 : 9;
  if (especial != null) {
    dia = especial.$1;
    horaDefecto = especial.$2;
    diaAlt = especial.$3;
  }
  if (dia == null && r != null && _reCueDia.hasMatch(restoNorm)) {
    dia = _dia(r.fecha);
  }
  final horaDelParser = r != null && _reCueHora.hasMatch(restoNorm)
      ? (r.fecha.hour, r.fecha.minute)
      : null;

  // Hora elegida (24 h) y alternativa.
  int? h24;
  var mm = 0;
  DateTime? alternativa;
  var supuesta = false;
  if (horaIni != null) {
    mm = horaIni.m;
    h24 = horaIni.h24;
    if (h24 == null) {
      supuesta = franjaM == null;
      if (rec != null) {
        h24 = _lecturas(horaIni.h).first;
        if (franjaM != null) {
          h24 = horaIni.h % 12 + (franjaM.group(1) == 'manana' ? 0 : 12);
        }
      } else {
        final res = _resolverAmbigua(
          horaIni.h,
          horaIni.m,
          ahora,
          dia,
          franja: franjaM?.group(1),
        );
        if (res == null) return null;
        if (dia == null) dia = _dia(res.$1);
        h24 = res.$1.hour;
        alternativa = res.$2;
      }
    }
  } else if (horaDelParser != null) {
    h24 = horaDelParser.$1;
    mm = horaDelParser.$2;
  }

  DateTime inicio;
  if (rec != null) {
    final hh = h24 ?? 9;
    final desde = dia ?? _dia(ahora);
    var d = _primerDia(rec, desde);
    if (d != null && !_en(d, hh, mm).isAfter(ahora)) {
      d = _primerDia(rec, desde.add(const Duration(days: 1)));
    }
    if (d == null) return null;
    inicio = _en(d, hh, mm);
    if (supuesta) {
      final otra = _lecturas(horaIni!.h).skip(1);
      if (otra.isNotEmpty) {
        final alt = _en(d, otra.first, mm);
        alternativa = alt.isAfter(ahora)
            ? alt
            : _en(
                _primerDia(rec, d.add(const Duration(days: 1)))!,
                otra.first,
                mm,
              );
      }
    }
  } else {
    final d = dia ?? (r != null ? _dia(r.fecha) : _dia(ahora));
    inicio = _en(d, h24 ?? horaDefecto, h24 == null ? 0 : mm);
    if (!inicio.isAfter(ahora)) {
      if (especial != null &&
          diaAlt != null &&
          _en(diaAlt, inicio.hour, inicio.minute).isAfter(ahora)) {
        inicio = _en(diaAlt, inicio.hour, inicio.minute);
        diaAlt = null;
      } else if (dia == null && h24 != null) {
        inicio = inicio.add(const Duration(days: 1));
      } else if (h24 == null &&
          _dia(inicio) == _dia(ahora) &&
          _en(_dia(ahora), 20, 0).isAfter(ahora)) {
        inicio = _en(_dia(ahora), 20, 0);
      } else {
        return null;
      }
    }
    if (alternativa == null && diaAlt != null) {
      alternativa = _en(diaAlt, inicio.hour, inicio.minute);
    }
  }

  DateTime? fin;
  if (horaFin != null) {
    var hf = horaFin.h24;
    if (hf == null) {
      // Sin meridiano: el primer fin después del inicio, dentro de 12 h.
      final base = horaFin.h % 12;
      hf = [base, base + 12].firstWhere(
        (x) =>
            x > inicio.hour || (x == inicio.hour && horaFin!.m > inicio.minute),
        orElse: () => base + 12,
      );
    }
    fin = _en(_dia(inicio), hf % 24, horaFin.m);
    // Si hay alternativa, quien llama mueve el rango entero (misma duración).
    if (!fin.isAfter(inicio)) fin = fin.add(const Duration(days: 1));
  } else if (durMin != null && durMin > 0) {
    fin = inicio.add(Duration(minutes: durMin));
  }

  return LecturaFecha(
    inicio: inicio,
    fin: fin,
    alternativa: alternativa,
    recurrencia: rec,
    horaSupuesta: supuesta,
    textoLimpio: limpio,
  );
}

final RegExp _colgantes = RegExp(
  r'(?:^|\s)(?:a\s+las?|para\s+el|para\s+la|para|el|de|desde|entre|por|'
  r'hasta|al|a|en)\s*$',
  caseSensitive: false,
);

String _limpio(String t) {
  var out = t.replaceAll(RegExp(r'\s+'), ' ').trim();
  for (var i = 0; i < 3; i++) {
    out = out.replaceFirst(_colgantes, '').trim();
  }
  return recortar(out, ' ,.-—');
}
