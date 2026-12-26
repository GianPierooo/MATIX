/// Un plazo que mira hacia adelante: "para el viernes", "el 5", "fin de mes",
/// "para marzo", "este año", "en 6 meses". Solo el día, nunca la hora. Lo
/// comparten pagos, deudas con fecha y metas.
///
/// Puro. Trabaja sobre texto de [normFecha] (mismo largo que el original).
library;

import 'fechas_es.dart' show normFecha;

class PlazoDicho {
  const PlazoDicho(this.dia, this.ini, this.fin);

  /// Día de Lima, a medianoche.
  final DateTime dia;

  /// Dónde está en la frase, con su "para", "hasta" o "antes de".
  final int ini;
  final int fin;
}

const _dias = [
  'lunes', 'martes', 'miercoles', 'jueves', 'viernes', 'sabado', 'domingo', //
];
const _meses = [
  'enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto',
  'setiembre', 'octubre', 'noviembre', 'diciembre', //
];
const _n = '\\d{1,3}|un|una|dos|tres|cuatro|cinco|seis|medio';
final _mesRe = '(?:${_meses.join('|')}|septiembre)';
final _diaRe = '(?:${_dias.join('|')})';

/// "le debo 50 a Julio", "don Julio", "Julio me debe 40": es alguien, no el
/// mes. "De aquí a julio" y "en julio me pagan" sí lo son.
const _noPersona =
    '(?<!(?<!aqui\\s)\\ba\\s|\\b(?:don|tio|primo|hermano|amigo|profe|con|mi|causa|vecino|senor)\\s)'
    '(?!(?<!\\b(?:en|para|hasta|de|a)\\s)(?:julio|abril)\\s+(?:me|le|ya|no|quedo|quiere|dice)\\b)';

/// Cómo se dice un día o un plazo, sin conector delante.
final plazoRe =
    '(?:pasado\\s+manana|hoy(?:\\s+dia)?|manana'
    '|(?:(?:el|este|la)\\s+)?(?:proximo\\s+)?$_diaRe(?:\\s+(?:que\\s+viene|proximo|que\\s+entra))?'
    '(?:\\s+(?:[12]\\d|3[01]|\\d)(?:\\s+de\\s+$_mesRe)?(?![\\d.,:/]|\\s*(?:de|del|por|en|soles|sol|lucas|[ap]m)\\b))?'
    '|(?:el\\s+|dia\\s+)*(?:\\d{1,2}|primero)\\s+(?:de|del)\\s+(?:$_mesRe(?:\\s+(?:de\\s+|del\\s+)?\\d{4})?|(?:proximo\\s+mes|mes\\s+que\\s+viene|este\\s+mes|mes\\b(?!\\s+que)))'
    '|(?:el\\s+(?:dia\\s+)?|dia\\s+)(?:\\d{1,2}|primero)(?![\\d:/]|[.,]\\d)(?!\\s*(?:soles|sol|lucas|%|kilos?|[ap]m))'
    // "antes del 22", "hasta 22": el artículo va en el conector.
    '|(?<=(?:antes\\s+del|hasta(?:\\s+el)?|al)\\s)\\d{1,2}(?![\\d:.,/])(?!\\s*(?:soles|sol|lucas|%|kilos?|[ap]m))'
    '|(?:a\\s+)?(?:el\\s+)?fin(?:es|ales)?\\s+de(?:l|\\s+este|\\s+esta)?\\s+(?:mes|ano|semana)'
    '|(?:a\\s+)?mediados\\s+de(?:l)?\\s+(?:mes|ano|$_mesRe)|(?:a\\s+)?mitad\\s+de\\s+(?:mes|ano)'
    '|(?:a\\s+)?(?:fin(?:es|ales)?|inicios|comienzos|principios)\\s+de\\s+$_mesRe(?:\\s+(?:de\\s+|del\\s+)?\\d{4})?'
    '|(?:la\\s+|esta\\s+)?quincena|la\\s+(?:proxima\\s+semana|otra\\s+semana|semana\\s+que\\s+(?:viene|entra))|esta\\s+semana'
    '|(?:el\\s+)?(?:(?:proximo|otro)\\s+(?:mes|ano)|mes\\s+que\\s+(?:viene|entra)|ano\\s+que\\s+viene)|este\\s+(?:mes|ano)'
    '|(?:en|dentro\\s+de)\\s+(?:$_n)\\s+(?:dias?|semanas?|mes(?:es)?|anos?)'
    '|(?:la\\s+)?navidad(?:\\s+del\\s+(?:(?:otro|proximo)\\s+ano|ano\\s+que\\s+viene|20\\d\\d))?|ano\\s+nuevo|(?:las\\s+)?fiestas\\s+patrias'
    '|(?:el\\s+(?:ano\\s+)?)?20[2-9]\\d(?!\\d)|(?:el\\s+mes\\s+de\\s+)?$_noPersona$_mesRe(?:\\s+(?:de\\s+|del\\s+)?20\\d\\d)?)';

final _conConector = RegExp(
  '(?<![a-z0-9])(?:(antes\\s+de(?:l)?(?:\\s+que\\s+(?:acabe|termine))?|para|hasta|como\\s+maximo|maximo|a\\s+mas\\s+tardar|en|a|de\\s+aqui\\s+a|durante)\\s+)*'
  '($plazoRe)(?![a-z0-9])',
);

/// El plazo que diga [texto], el último si hay varios; null si ninguno.
/// [hoy] es hoy en Lima. "cada lunes" o "todos los 5" no son un plazo.
PlazoDicho? plazoDicho(String texto, DateTime hoy) {
  final n = normFecha(texto);
  PlazoDicho? out;
  for (final m in _conConector.allMatches(n)) {
    if (RegExp(r'\b(?:cada|todos\s+los|todas\s+las|desde(?:\s+el)?|los)\s+$').hasMatch(n.substring(0, m.start))) {
      continue;
    }
    if (RegExp(r'^\s+pasad[oa]\b').hasMatch(n.substring(m.end))) continue;
    // "de mayo" suelto, "la casaca de abril": no es un plazo sin conector.
    final soloMes = RegExp('^$_mesRe\$').hasMatch(m[2]!);
    if (soloMes && m[1] == null) continue;
    final d = diaDePlazo(m[2]!, hoy);
    if (d == null) continue;
    final antes = m[1]?.startsWith('antes') ?? false;
    final ini = DateTime.utc(d.year, d.month, 1);
    // "antes de julio" es junio; "antes del 22" vence el 22.
    var dia = antes && (soloMes || m[2]!.contains('ano nuevo'))
        ? (soloMes ? ini : d).subtract(const Duration(days: 1))
        : d;
    if (dia.isBefore(DateTime.utc(hoy.year, hoy.month, hoy.day))) dia = d;
    out = PlazoDicho(dia, m.start, m.end);
  }
  return out;
}

int _num(String s) =>
    int.tryParse(s) ??
    const {
      'un': 1, 'una': 1, 'dos': 2, 'tres': 3, 'cuatro': 4, 'cinco': 5, //
      'seis': 6, 'primero': 1, 'medio': 6,
    }[s]!;

/// El día de "viernes", "el 5", "fin de mes"... ya sin conector.
DateTime? diaDePlazo(String dicho, DateTime ahora) {
  final d = normFecha(dicho).trim();
  final hoy = DateTime.utc(ahora.year, ahora.month, ahora.day);
  DateTime mas(int k) => DateTime.utc(hoy.year, hoy.month, hoy.day + k);
  DateTime finDe(int anio, int mes) => DateTime.utc(anio, mes + 1, 0);
  if (d.startsWith('pasado')) return mas(2);
  if (d.startsWith('hoy')) return hoy;
  if (d == 'manana') return mas(1);

  final en = RegExp('(?:en|dentro\\s+de)\\s+($_n)\\s+(dia|semana|mes|ano)').firstMatch(d);
  if (en != null) {
    final k = _num(en[1]!);
    if (en[1] == 'medio') return _masMeses(hoy, 6);
    return switch (en[2]) {
      'dia' => mas(k),
      'semana' => mas(7 * k),
      'mes' => _masMeses(hoy, k),
      _ => _masMeses(hoy, 12 * k),
    };
  }
  final anioDicho = RegExp(r'\b(20\d\d)\b').firstMatch(d);
  int? mes;
  for (final (i, x) in _meses.indexed) {
    if (RegExp('\\b$x\\b').hasMatch(d.replaceAll('septiembre', 'setiembre'))) {
      mes = i + 1;
    }
  }
  final k = RegExp(r'\b(\d{1,2}|primero)\b').firstMatch(
    anioDicho == null ? d : d.replaceFirst(anioDicho[1]!, ''),
  );
  if (mes != null) {
    var anio = anioDicho != null
        ? int.parse(anioDicho[1]!)
        : mes < hoy.month
        ? hoy.year + 1
        : hoy.year;
    if (k != null) {
      final x = _num(k[1]!);
      if (x < 1 || x > finDe(anio, mes).day) return null;
      if (anioDicho == null && DateTime.utc(anio, mes, x).isBefore(hoy)) anio++;
      return DateTime.utc(anio, mes, x);
    }
    if (d.contains('mediados')) return DateTime.utc(anio, mes, 15);
    if (RegExp(r'inicios|comienzos|principios').hasMatch(d)) {
      return DateTime.utc(anio, mes, 5);
    }
    return finDe(anio, mes);
  }
  final otra = RegExp(r'proxim|que (?:viene|entra)|\botr[oa]\b').hasMatch(d);
  if (d.contains('navidad') && (anioDicho != null || otra)) {
    return DateTime.utc(anioDicho == null ? hoy.year + 1 : int.parse(anioDicho[1]!), 12, 25);
  }
  if (anioDicho != null) return DateTime.utc(int.parse(anioDicho[1]!), 12, 31);
  if (d.contains('ano nuevo')) return DateTime.utc(hoy.year + 1, 1, 1);
  if (d.contains('navidad')) {
    final x = DateTime.utc(hoy.year, 12, 25);
    return x.isBefore(hoy) ? DateTime.utc(hoy.year + 1, 12, 25) : x;
  }
  if (d.contains('patrias')) {
    final x = DateTime.utc(hoy.year, 7, 28);
    return x.isBefore(hoy) ? DateTime.utc(hoy.year + 1, 7, 28) : x;
  }
  final semana = _dias.indexWhere((x) => RegExp('\\b$x\\b').hasMatch(d)) + 1;
  if (semana > 0) {
    final f = (semana - hoy.weekday) % 7;
    return mas(f == 0 && !d.startsWith('este') ? 7 : f);
  }
  if (k != null) {
    final x = _num(k[1]!);
    if (x < 1 || x > 31) return null;
    final otroMes = RegExp(r'proximo|que viene').hasMatch(d);
    // El próximo que venga; el 31 en un mes corto es su último día.
    for (var i = otroMes ? 1 : 0; i < 3; i++) {
      final fin = finDe(hoy.year, hoy.month + i);
      final f = DateTime.utc(fin.year, fin.month, x < fin.day ? x : fin.day);
      if (!f.isBefore(hoy)) return f;
    }
    return null;
  }
  if (d.contains('quincena') || RegExp(r'(?:mitad|mediados) de(?:l)? mes').hasMatch(d)) {
    return hoy.day <= 15
        ? DateTime.utc(hoy.year, hoy.month, 15)
        : d.contains('quincena')
        ? finDe(hoy.year, hoy.month)
        : DateTime.utc(hoy.year, hoy.month + 1, 15);
  }
  if (RegExp(r'(?:mitad|mediados) de(?:l)? ano').hasMatch(d)) {
    final x = DateTime.utc(hoy.year, 6, 30);
    return x.isBefore(hoy) ? DateTime.utc(hoy.year + 1, 6, 30) : x;
  }
  final viene = otra;
  if (RegExp(r'\bano\b').hasMatch(d)) {
    return DateTime.utc(hoy.year + (viene ? 1 : 0), 12, 31);
  }
  if (RegExp(r'\bmes\b').hasMatch(d)) return finDe(hoy.year, hoy.month + (viene ? 1 : 0));
  if (RegExp(r'\bsemana\b').hasMatch(d)) {
    return viene ? mas(8 - hoy.weekday) : mas(7 - hoy.weekday);
  }
  return null;
}

DateTime _masMeses(DateTime d, int k) {
  final fin = DateTime.utc(d.year, d.month + k + 1, 0);
  return DateTime.utc(fin.year, fin.month, d.day < fin.day ? d.day : fin.day);
}
