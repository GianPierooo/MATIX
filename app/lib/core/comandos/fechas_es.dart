/// Parser de fechas en español (registro peruano), DETERMINISTA y PURO.
///
/// Port 1:1 de `cerebro/app/matix/fechas_es.py` (Plan_Sin_Servidor, Fase 1.3).
/// La paridad se prueba con las fixtures compartidas `docs/fixtures/
/// fechas_es.json`, que corren igual en pytest y en `flutter test`. Si cambias
/// algo aquí, cámbialo también en el Python y regenera las fixtures.
///
/// REGLA INNEGOCIABLE: si NO está seguro, devuelve `null`. NUNCA adivina. Los
/// casos ambiguos («a las 3» sin am/pm ni franja, «más tarde», «el finde», dos
/// fechas a la vez) devuelven `null` y quien llama decide (preguntar, o crear
/// sin fecha).
///
/// Las fechas son HORA DE PARED de Lima (UTC-5 fijo, sin horario de verano),
/// guardadas en un `DateTime` con `isUtc: true` usado como contenedor sin zona
/// (así la aritmética de días no depende de la zona del teléfono). Para pasar
/// de/a un instante real usa [ahoraLima] y [limaAInstante]. Franjas por
/// defecto: mañana 09:00 · mediodía 12:00 · tarde 15:00 · noche 20:00.
library;

/// Desfase fijo de Lima respecto a UTC.
const Duration kDesfaseLima = Duration(hours: -5);

/// Solo en pruebas: la hora que dan los que no reciben reloj.
DateTime Function()? relojDePrueba;

/// La hora de pared actual en Lima (contenedor sin zona, ver doc del módulo).
DateTime ahoraLima([DateTime? instante]) {
  final u = (instante ?? relojDePrueba?.call() ?? DateTime.now()).toUtc().add(kDesfaseLima);
  return DateTime.utc(u.year, u.month, u.day, u.hour, u.minute, u.second);
}

/// Convierte una hora de pared de Lima al instante real (en UTC).
DateTime limaAInstante(DateTime pared) => DateTime.utc(pared.year,
        pared.month, pared.day, pared.hour, pared.minute, pared.second)
    .subtract(kDesfaseLima);

/// ISO 8601 de una hora de pared de Lima, SIN zona: `2026-07-03T15:00:00`.
String isoPared(DateTime pared) {
  String d2(int n) => n.toString().padLeft(2, '0');
  return '${pared.year.toString().padLeft(4, '0')}-${d2(pared.month)}-'
      '${d2(pared.day)}T${d2(pared.hour)}:${d2(pared.minute)}:'
      '${d2(pared.second)}';
}

/// ISO 8601 de una hora de pared de Lima CON su zona: `...T15:00:00-05:00`.
/// Es un instante válido para Postgres (`timestamptz`).
String isoLima(DateTime pared) => '${isoPared(pared)}-05:00';

/// Una fecha resuelta con alta confianza + el texto sin la expresión de fecha
/// (para usarlo como título de la tarea).
class ResultadoFecha {
  const ResultadoFecha(this.fecha, this.textoLimpio);

  /// Hora de pared de Lima.
  final DateTime fecha;
  final String textoLimpio;

  @override
  String toString() => 'ResultadoFecha(${isoPared(fecha)}, "$textoLimpio")';
}

// Normalización que PRESERVA la longitud (para mapear spans al texto
// original): minúsculas + quita tildes 1:1.
const Map<String, String> _trans = {
  'á': 'a', 'é': 'e', 'í': 'i', 'ó': 'o', 'ú': 'u', 'ü': 'u', 'ñ': 'n',
};

String normFecha(String s) {
  final low = s.toLowerCase();
  final b = StringBuffer();
  for (final r in low.runes) {
    final c = String.fromCharCode(r);
    b.write(_trans[c] ?? c);
  }
  return b.toString();
}

// ── Delegación: ambigüedad y recurrencia → null ──────────────────────────────

final RegExp _ambiguo = RegExp(
  r'\b(mas tarde|mas adelante|mas noche|luego|al rato|en un rato|un rato|'
  r'pronto|ahorita|mas rato|temprano|la proxima|proxima semana|esta semana|'
  r'la semana que viene|el finde|fin de semana|cuando pueda|algun dia|'
  r'algun rato|un dia de estos|en la madrugada)\b',
);
final RegExp _recurrente = RegExp(
  r'\b(todos los|todas las|cada|a diario|diariamente|diario|diaria|'
  r'semanal|semanalmente|mensual|mensualmente)\b',
);

const Map<String, int> _dias = {
  'lunes': 0, 'martes': 1, 'miercoles': 2, 'jueves': 3,
  'viernes': 4, 'sabado': 5, 'domingo': 6,
};
const Map<String, int> _meses = {
  'enero': 1, 'febrero': 2, 'marzo': 3, 'abril': 4, 'mayo': 5, 'junio': 6,
  'julio': 7, 'agosto': 8, 'septiembre': 9, 'setiembre': 9, 'octubre': 10,
  'noviembre': 11, 'diciembre': 12,
};
const Map<String, List<int>> _franjas = {
  'manana': [9, 0], 'tarde': [15, 0], 'noche': [20, 0],
};

final RegExp _cueFecha = RegExp(
  r'\b(hoy|ayer|manana|lunes|martes|miercoles|jueves|viernes|sabado|domingo|'
  r'mediodia|medio dia)\b'
  r'|\ben\s+\d{1,2}\s+(?:dias?|semanas?)\b'
  r'|\bel\s+\d{1,2}\b'
  r'|\b\d{1,2}\s+de\s+(?:'
  '${_meses.keys.join('|')}'
  r')\b'
  r'|\b(?:en|por|esta|este)\s+(?:la\s+)?(?:manana|tarde|noche)\b'
  r'|\ba\s+la?s?\s+\d{1,2}\b'
  r'|\b\d{1,2}(?::\d{2})?\s*[ap]\.?\s?m\.?\b'
  r'|\b\d{1,2}:\d{2}\b',
);

/// True si el texto tiene CUALQUIER cue temporal (incluidos los ambiguos y
/// recurrentes). Sirve cuando [parsear] devolvió null para saber si había
/// intención de fecha (y no crear una tarea con la fecha metida en el título).
bool haySenalDeFecha(String texto) {
  final n = normFecha(texto);
  return _cueFecha.hasMatch(n) || _ambiguo.hasMatch(n) || _recurrente.hasMatch(n);
}

const String _diasSemanaRe =
    r'\b(lunes|martes|miercoles|jueves|viernes|sabado|domingo)\b';
const String _relativosRe = r'\b(hoy|ayer|manana)\b';
const String _meridianoRe = r'\b\d{1,2}(?::\d{2})?\s*[ap]\.?\s?m\.?\b';
const String _elNRe = r'\bel\s+\d{1,2}\b';
final RegExp _disyuncion = RegExp(r'\b[ou]\b|/');
final RegExp _franjaConPrefijo =
    RegExp(r'\b(?:en|por|esta|este)\s+(?:la\s+)?(?:manana|tarde|noche)\b');

/// True si el texto tiene DOS o más fechas/horas (disyunción o lista). Ahí no
/// se puede elegir sin adivinar.
bool _esMultiple(String norm) {
  // "mañana en la mañana" es UNA fecha: quitamos las franjas antes de contar.
  final limpio = norm.replaceAll(_franjaConPrefijo, ' ');
  for (final pat in [_relativosRe, _diasSemanaRe, _meridianoRe, _elNRe]) {
    if (RegExp(pat).allMatches(limpio).length > 1) return true;
  }
  if (_disyuncion.hasMatch(limpio) &&
      (_cueFecha.hasMatch(limpio) || _ambiguo.hasMatch(limpio))) {
    return true;
  }
  if (RegExp(_relativosRe).hasMatch(limpio) &&
      RegExp(_diasSemanaRe).hasMatch(limpio)) {
    return true;
  }
  return false;
}

/// Devuelve un [ResultadoFecha] si el texto tiene una fecha/hora de ALTA
/// confianza; `null` si no hay fecha o es ambigua. [ahora] es la hora de pared
/// de Lima (ver [ahoraLima]).
ResultadoFecha? parsear(String texto, DateTime ahora) {
  if (texto.trim().isEmpty) return null;
  final norm = normFecha(texto);

  if (_recurrente.hasMatch(norm) || _ambiguo.hasMatch(norm)) return null;
  if (_esMultiple(norm)) return null;

  final spans = <List<int>>[];

  final f = _parseFecha(norm, ahora);
  if (f.span != null) spans.add(f.span!);

  final h = _parseHora(norm);
  if (h.ambigua) return null;
  if (h.span != null) spans.add(h.span!);

  if (f.fecha == null && h.hora == null) return null;

  final base = f.fecha ?? DateTime.utc(ahora.year, ahora.month, ahora.day);
  final hh = h.hora?[0] ?? 9;
  final mm = h.hora?[1] ?? 0;
  var dt = DateTime.utc(base.year, base.month, base.day, hh, mm);

  // Solo hora (sin día): si ya pasó hoy, es para mañana.
  if (f.fecha == null && !dt.isAfter(ahora)) {
    dt = DateTime.utc(dt.year, dt.month, dt.day + 1, dt.hour, dt.minute);
  }
  // "el lunes" dicho un lunes cuando ya pasó esa hora: es el que viene.
  if (f.semanal && !dt.isAfter(ahora)) dt = _masDiasConHora(dt, 7);
  // NUNCA una fecha en el pasado.
  if (!dt.isAfter(ahora)) return null;

  return ResultadoFecha(dt, _quitarSpans(texto, spans));
}

// ── Fecha (día) ──────────────────────────────────────────────────────────────

class _Fecha {
  const _Fecha(this.fecha, this.span, {this.semanal = false});
  final DateTime? fecha;
  final List<int>? span;

  /// Se dijo como día de la semana ("el lunes").
  final bool semanal;
}

DateTime _masDiasConHora(DateTime d, int n) =>
    DateTime.utc(d.year, d.month, d.day + n, d.hour, d.minute);

const _Fecha _sinFecha = _Fecha(null, null);

DateTime _masDias(DateTime d, int n) => DateTime.utc(d.year, d.month, d.day + n);

List<int> _span(RegExpMatch m) => [m.start, m.end];

/// Nombres de mes y de día ya normalizados (sin tildes), para que otros
/// lectores de fechas (la búsqueda) no copien las tablas. Mes 1-12; día con
/// la numeración de Dart: lunes = 1 … domingo = 7.
Iterable<String> get nombresDeMes => _meses.keys;
Iterable<String> get nombresDeDia => _dias.keys;
int? numeroDeMes(String nombreNormalizado) => _meses[nombreNormalizado];
int? numeroDeDia(String nombreNormalizado) {
  final d = _dias[nombreNormalizado];
  return d == null ? null : d + 1;
}

/// Día de la semana estilo Python: lunes = 0 … domingo = 6.
int _weekday(DateTime d) => d.weekday - 1;

_Fecha _parseFecha(String normOriginal, DateTime ahora) {
  final hoy = DateTime.utc(ahora.year, ahora.month, ahora.day);
  // "el sábado en la mañana": esa "mañana" es la franja, no el día. Se tapa
  // con espacios (misma longitud, los tramos siguen valiendo).
  final norm = normOriginal.replaceAllMapped(
    _franjaConPrefijo,
    (m) => ' ' * (m.end - m.start),
  );

  var m = RegExp(r'\bpasado\s+manana\b').firstMatch(norm);
  if (m != null) return _Fecha(_masDias(hoy, 2), _span(m));

  m = RegExp(r'\bmanana\b').firstMatch(norm);
  if (m != null) return _Fecha(_masDias(hoy, 1), _span(m));

  m = RegExp(r'\bhoy\b').firstMatch(norm);
  if (m != null) return _Fecha(hoy, _span(m));

  m = RegExp(r'\ben\s+(\d{1,2})\s+(dias?|semanas?)\b').firstMatch(norm);
  if (m != null) {
    final n = int.parse(m.group(1)!);
    final dias = m.group(2)!.startsWith('semana') ? n * 7 : n;
    return _Fecha(_masDias(hoy, dias), _span(m));
  }

  m = RegExp(r'\b(?:el\s+)?(\d{1,2})\s+de\s+([a-z]+)\b').firstMatch(norm);
  if (m != null && _meses.containsKey(m.group(2))) {
    final dia = int.parse(m.group(1)!);
    final mes = _meses[m.group(2)]!;
    var f = _fechaValida(ahora.year, mes, dia);
    if (f == null) return _sinFecha;
    if (f.isBefore(hoy)) f = _fechaValida(ahora.year + 1, mes, dia);
    return _Fecha(f, _span(m));
  }

  m = RegExp(
    r'\b(?:el\s+)?(?:(este|el|proximo|siguiente)\s+)?'
    r'(lunes|martes|miercoles|jueves|viernes|sabado|domingo)\b',
  ).firstMatch(norm);
  if (m != null) {
    final objetivo = _dias[m.group(2)]!;
    final skipHoy = m.group(1) == 'proximo' || m.group(1) == 'siguiente';
    var delta = (objetivo - _weekday(hoy)) % 7;
    if (delta == 0 && skipHoy) delta = 7;
    return _Fecha(_masDias(hoy, delta), _span(m), semanal: true);
  }

  m = RegExp(r'\bel\s+(\d{1,2})\b').firstMatch(norm);
  if (m != null) {
    final dia = int.parse(m.group(1)!);
    if (dia < 1 || dia > 31) return _sinFecha;
    DateTime? f;
    if (dia >= hoy.day) {
      f = _fechaValida(ahora.year, ahora.month, dia);
    } else {
      var mes = ahora.month + 1;
      final anio = ahora.year + (mes > 12 ? 1 : 0);
      if (mes > 12) mes = 1;
      f = _fechaValida(anio, mes, dia);
    }
    return f == null ? _sinFecha : _Fecha(f, _span(m));
  }

  return _sinFecha;
}

DateTime? _fechaValida(int anio, int mes, int dia) {
  if (mes < 1 || mes > 12 || dia < 1) return null;
  final d = DateTime.utc(anio, mes, dia);
  return (d.month == mes && d.day == dia) ? d : null;
}

// ── Hora ─────────────────────────────────────────────────────────────────────

class _Hora {
  const _Hora(this.hora, this.span, {this.ambigua = false});
  final List<int>? hora;
  final List<int>? span;
  final bool ambigua;
}

bool _horaOk(int h, int mm) => h >= 0 && h <= 23 && mm >= 0 && mm <= 59;

_Hora _parseHora(String norm) {
  // 1) Con meridiano ("3pm", "10:30 p.m."): la hora DEBE ser 1-12.
  var m = RegExp(r'\b(\d{1,2})(?::(\d{2}))?\s*([ap])\.?\s?m\.?\b')
      .firstMatch(norm);
  if (m != null) {
    final h0 = int.parse(m.group(1)!);
    if (h0 >= 1 && h0 <= 12) {
      var h = h0 % 12;
      if (m.group(3) == 'p') h += 12;
      final mm = int.parse(m.group(2) ?? '0');
      if (_horaOk(h, mm)) return _Hora([h, mm], _span(m));
    }
  }

  // 2) Con franja explícita: "3 de la tarde", "a las 9 de la manana".
  m = RegExp(
    r'\b(?:a\s+la?s?\s+)?(\d{1,2})(?::(\d{2}))?\s+de\s+la\s+'
    r'(manana|tarde|noche|madrugada)\b',
  ).firstMatch(norm);
  if (m != null) {
    var h = int.parse(m.group(1)!) % 12;
    final franja = m.group(3);
    if (franja == 'tarde' || franja == 'noche') h += 12;
    final mm = int.parse(m.group(2) ?? '0');
    if (_horaOk(h, mm)) return _Hora([h, mm], _span(m));
  }

  // 3) 24h con minutos: "a las 15:00", "9:30".
  m = RegExp(r'\b(?:a\s+la?s?\s+)?(\d{1,2}):(\d{2})\b').firstMatch(norm);
  if (m != null) {
    final h = int.parse(m.group(1)!);
    final mm = int.parse(m.group(2)!);
    if (_horaOk(h, mm)) return _Hora([h, mm], _span(m));
  }

  // 4) Franjas por defecto, con prefijo claro para no chocar con "mañana".
  m = _franjaCapturada.firstMatch(norm);
  if (m != null) return _Hora(_franjas[m.group(1)]!, _span(m));
  m = RegExp(r'\b(al\s+mediodia|mediodia|medio\s+dia)\b').firstMatch(norm);
  if (m != null) return _Hora(const [12, 0], _span(m));

  // 5) AMBIGUO: "a las N" sin am/pm ni franja → no adivinamos.
  if (RegExp(r'\ba\s+la?s?\s+\d{1,2}\b').hasMatch(norm)) {
    return const _Hora(null, null, ambigua: true);
  }
  return const _Hora(null, null);
}

final RegExp _franjaCapturada =
    RegExp(r'\b(?:en|por|esta|este)\s+(?:la\s+)?(manana|tarde|noche)\b');

// ── Limpieza del título ──────────────────────────────────────────────────────

final RegExp _conectorFinal = RegExp(
  r'\s+(a\s+las|a\s+la|para\s+el|para\s+la|para|el|de)\s*$',
  caseSensitive: false,
);
final RegExp _conectorInicial =
    RegExp(r'^\s*(a\s+las|a\s+la|el|para)\s+', caseSensitive: false);
final RegExp _soloConector = RegExp(
  r'^(?:a\s+las|a\s+la|para\s+el|para\s+la|para|el|de|a)$',
  caseSensitive: false,
);

/// Quita del texto ORIGINAL los tramos de fecha/hora y limpia conectores.
String _quitarSpans(String texto, List<List<int>> spans) {
  if (spans.isEmpty) return texto.trim();
  var out = texto;
  // Tramos que se pisan ("mañana" dentro de "en la mañana") se unen antes de
  // cortar; si no, el segundo corte cae fuera del texto ya recortado.
  final ordenados = [...spans]..sort((a, b) => a[0].compareTo(b[0]));
  final unidos = <List<int>>[];
  for (final s in ordenados) {
    if (unidos.isNotEmpty && s[0] <= unidos.last[1]) {
      unidos.last[1] = s[1] > unidos.last[1] ? s[1] : unidos.last[1];
    } else {
      unidos.add([s[0], s[1]]);
    }
  }
  final orden = unidos.reversed;
  for (final s in orden) {
    out = '${out.substring(0, s[0])} ${out.substring(s[1])}';
  }
  out = out.replaceAll(RegExp(r'\s+'), ' ').trim();
  out = out.replaceAll(_conectorFinal, '').trim();
  out = out.replaceAll(_conectorInicial, '').trim();
  out = recortar(out, ' ,.-—');
  if (_soloConector.hasMatch(out)) return '';
  return out;
}

/// Equivalente a `str.strip(chars)` de Python.
String recortar(String s, String chars) {
  var ini = 0;
  var fin = s.length;
  while (ini < fin && chars.contains(s[ini])) {
    ini++;
  }
  while (fin > ini && chars.contains(s[fin - 1])) {
    fin--;
  }
  return s.substring(ini, fin);
}
