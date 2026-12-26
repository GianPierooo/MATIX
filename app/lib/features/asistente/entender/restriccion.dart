/// "esta semana no puedo", "recién puedo el lunes", "no puedo hasta el 20":
/// desde qué día sí. No es una fecha para la cosa, es lo que hay que respetar
/// al ofrecer días y huecos. Puro.
library;

import '../../../core/comandos/fechas_ampliadas.dart';
import '../../../core/comandos/fechas_es.dart' show normFecha;

const _semana = r'(?:lunes|martes|miercoles|jueves|viernes|sabado|domingo)';
const _dia =
    '(?:(?:el|este|al)\\s+)?(?:proximo\\s+)?(?:$_semana(?:\\s+\\d{1,2})?|(?:dia\\s+)?\\d{1,2}(?:\\s+de\\s+[a-z]+)?)'
    '|pasado\\s+manana|manana|la\\s+(?:proxima|otra)\\s+semana|la\\s+semana\\s+que\\s+viene|(?:el\\s+)?(?:proximo\\s+mes|mes\\s+que\\s+viene)|fin\\s+de\\s+(?:mes|semana)|(?:[a-z]+\\s+){0,1}?(?:enero|febrero|marzo|abril|mayo|junio|julio|agosto|setiembre|septiembre|octubre|noviembre|diciembre)';
const _tramo =
    r'(?:(?:toda\s+)?esta\s+semana|estos\s+dias|hoy(?:\s+dia)?|hoy\s+ni\s+manana|ni\s+hoy\s+ni\s+manana|manana|este\s+mes|este\s+(?:finde|fin\s+de\s+semana)|(?:la\s+)?proxima\s+semana)';
const _noPuedo =
    r'(?:ya\s+)?no\s+(?:(?:lo\s+|la\s+)?(?:puedo|podre|voy\s+a\s+poder|alcanzo|llego)(?:\s+(?:hacerl[oa]|ir|verl[oa]))?|(?:me\s+)?(?:da|dara|alcanza)\s+(?:el\s+)?tiempo|tengo\s+(?:nada\s+de\s+)?tiempo|(?:estoy|estare|voy\s+a\s+estar)(?:\s+(?:libre|disponible|en\s+lima|aqui|aca))?|hay\s+(?:forma|manera|tiempo))';
const _estoyLleno =
    r'(?:estoy|ando|estare)\s+(?:(?:full|lleno|llena|copado|copada|ocupado|ocupada|hasta\s+las\s+patas|con\s+mil\s+cosas)|de\s+viaje|fuera)';

final _formas = <(RegExp, bool)>[
  // (forma, el grupo 1 es el primer día que sí puede)
  (RegExp('$_noPuedo\\s+(?:sino\\s+)?hasta\\s+(?:despues\\s+del?\\s+)?($_dia)'), true),
  (
    RegExp(
      '(?:recien|solo)\\s+(?:puedo|podria|podre|voy\\s+a\\s+poder)\\s+[a-z]+(?:\\s+[a-z]+)?\\s+(?:a\\s+partir\\s+del?|desde|despues\\s+del?)\\s+($_dia)',
    ),
    true,
  ),
  (RegExp('(?:(?<=,\\s?)|(?<=pero\\s)|^)no\\s+antes\\s+del?\\s+($_dia)'), true),
  (RegExp('(?:antes\\s+no\\s*,?\\s*)?desde\\s+($_dia)\\s+(?:recien|nomas|si\\s+puedo)'), true),
  (RegExp('($_tramo)\\s+no\\s+tengo\\s+(?:ni\\s+(?:un|1)\\s+(?:sol|centavo|mango)|plata|dinero|efectivo|carro|movilidad|internet)'), false),
  (RegExp('($_dia)\\s+recien\\s+(?:puedo|podria|podre|tengo\\s+tiempo)'), true),
  (RegExp('$_noPuedo\\s+antes\\s+del?\\s+($_dia)'), true),
  (RegExp('antes\\s+del?\\s+($_dia)\\s+(?:$_noPuedo|imposible)'), true),
  (
    RegExp(
      '(?:recien|solo|a\\s+partir\\s+del?|desde|despues\\s+del?)\\s+($_dia)\\s+(?:recien\\s+)?(?:l[oa]\\s+)?(?:puedo|podria|podre|voy\\s+a\\s+poder|estoy\\s+libre|estare\\s+libre|tengo\\s+tiempo|me\\s+desocupo|me\\s+libero)',
    ),
    true,
  ),
  (
    RegExp(
      '(?:(?:recien|solo)\\s+(?:puedo|podria|podre|voy\\s+a\\s+poder|tengo\\s+tiempo|estoy\\s+libre|me\\s+desocupo|me\\s+libero)|(?:puedo|podria|podre|tengo\\s+tiempo|estoy\\s+libre)\\s+recien|(?:me\\s+(?:desocupo|libero)|estoy\\s+libre)(?:\\s+recien)?)\\s+(?:a\\s+partir\\s+del?\\s+|desde\\s+|despues\\s+del?\\s+)?($_dia)',
    ),
    true,
  ),
  (
    RegExp('(?:puedo|podria|tengo\\s+tiempo)\\s+(?:a\\s+partir\\s+del?|desde|despues\\s+del?)\\s+($_dia)'),
    true,
  ),
  (RegExp('(?:por\\s+|en\\s+)?($_tramo)\\s+(?:ya\\s+)?(?:$_noPuedo|$_estoyLleno|imposible|es\\s+imposible|nada)'), false),
  (
    RegExp('(?<=,\\s?)(?:pero\\s+)?recien\\s+(?:a\\s+partir\\s+del?|desde|para|despues\\s+del?)\\s+($_dia)(?:\\s+(?:me|l[oa]|estoy|tengo|hay|abren|atienden|puedo|voy|regreso|vuelvo|llego|cobro)(?:\\s+[a-z]+){0,5})?(?=\$|,)'),
    true,
  ),
  (RegExp('(?:$_noPuedo|$_estoyLleno|imposible)\\s+(?:en\\s+|por\\s+|para\\s+)?($_tramo)'), false),
];

final _formasRespuesta = <(RegExp, bool)>[
  (RegExp('^(?:(?:uf+|uy|ay|pucha|mmm+|eh+|bueno|no|creo\\s+que)[\\s,]+)*(?:recien\\s+)?(?:a\\s+partir\\s+del?|desde|despues\\s+del?|pasando)\\s+($_dia)\$'), true),
  (RegExp('^(?:que\\s+no\\s+sea|no|menos|todo\\s+menos)\\s+($_tramo)\$'), false),
];

typedef Restriccion = ({DateTime desde, int ini, int fin});

/// Dónde se dice y desde qué día puede. [respuesta] acepta además las formas
/// cortas ("a partir del lunes", "esta semana no").
Restriccion? leerRestriccion(
  String texto,
  DateTime ahora, {
  bool respuesta = false,
}) {
  final n = normFecha(texto);
  if (n.length != texto.length) return null;
  final formas = [
    ..._formas,
    if (respuesta) ...[
      ..._formasRespuesta,
      (RegExp('^($_tramo)\\s+no(?:\\s+creo)?(?=\$|,|\\s+(?:porque|que|estoy|tengo|ando))'), false),
    ],
  ];
  for (final (re, si) in formas) {
    final m = RegExp('(?<![a-z])(?:${re.pattern})(?![a-z0-9])').firstMatch(n);
    if (m == null) continue;
    final d = si
        ? _diaDe(m[1]!, ahora, despues: RegExp(r'despues\s+del?').hasMatch(m[0]!))
        : _finDe(m[1]!, ahora);
    if (d != null) return (desde: d, ini: m.start, fin: m.end);
  }
  return null;
}

/// La frase sin la restricción, o null si no hay ninguna o si no queda nada.
({String resto, DateTime desde})? quitarRestriccion(String s, DateTime ahora) {
  final una = _quitarUna(s, ahora);
  // "este finde no puedo, recién desde el lunes": se dice dos veces.
  final dos = una == null ? null : _quitarUna(una.resto, ahora);
  return dos == null
      ? una
      : (
          resto: dos.resto,
          desde: dos.desde.isAfter(una!.desde) ? dos.desde : una.desde,
        );
}

({String resto, DateTime desde})? _quitarUna(String s, DateTime ahora) {
  final r = leerRestriccion(s, ahora);
  if (r == null) return null;
  var a = s
      .substring(0, r.ini)
      .replaceFirst(
        RegExp(
          r'[\s,.;]*(?:\b(?:pero|porque|aunque|es\s+que|ya\s+que|solo\s+que|que|y|eso\s+s[ií]|ojo)\b[\s,]*)*$',
          caseSensitive: false,
        ),
        '',
      );
  final b = s
      .substring(r.fin)
      .replaceFirst(
        RegExp(
          r'^[\s,.;]*(?:\b(?:pero|porque|as[ií]\s+que|entonces|y)\b[\s,]*)*',
          caseSensitive: false,
        ),
        '',
      );
  a = a.trim();
  final resto = a.isEmpty
      ? b
      : b.isEmpty
      ? a
      : '$a, $b';
  return resto.trim().isEmpty ? null : (resto: resto.trim(), desde: r.desde);
}

DateTime? _diaDe(String d, DateTime ahora, {required bool despues}) {
  final x = RegExp(r'semana').hasMatch(d) && !d.contains('fin')
      ? 'la próxima semana'
      : d.startsWith('dia ')
      ? 'el ${d.substring(4)}'
      : RegExp(r'^\d').hasMatch(d)
      ? 'el $d'
      : d;
  if (RegExp(r'^[a-z]+$').hasMatch(x) && !RegExp('$_semana|manana').hasMatch(x)) {
    const meses = [
      'enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', //
      'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre',
    ];
    final m = meses.indexOf(x == 'setiembre' ? 'septiembre' : x) + 1;
    if (m == 0) return null;
    return DateTime.utc(ahora.year + (m <= ahora.month ? 1 : 0), m);
  }
  if (x.contains('mes') && !x.contains('fin')) {
    return DateTime.utc(ahora.year, ahora.month + 1);
  }
  final l = interpretarFecha('x $x', ahora)?.inicio;
  if (l == null) return null;
  return DateTime.utc(l.year, l.month, l.day + (despues ? 1 : 0));
}

/// El día siguiente a que termine el tramo en que no puede.
DateTime? _finDe(String t, DateTime ahora) {
  final hoy = DateTime.utc(ahora.year, ahora.month, ahora.day);
  DateTime mas(int n) => hoy.add(Duration(days: n));
  final lunes = mas(8 - hoy.weekday);
  if (t.contains('mes')) return DateTime.utc(hoy.year, hoy.month + 1);
  if (t.contains('proxima')) return lunes.add(const Duration(days: 7));
  if (t.contains('semana') || t.contains('finde') || t.contains('estos')) {
    return lunes;
  }
  return t.contains('manana') ? mas(2) : mas(1);
}
