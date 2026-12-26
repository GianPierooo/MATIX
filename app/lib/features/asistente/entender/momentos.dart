/// "saliendo del trabajo", "después de almuerzo": un momento del día dicho sin
/// hora. La hora sale de la agenda (el trabajo, las clases) o de la costumbre
/// (las comidas); aquí solo se reconoce.
library;

import '../../../core/comandos/fechas_es.dart' show normFecha;

class Momento {
  const Momento(
    this.patron, {
    required this.franja,
    this.hora,
    this.bloque,
    this.antes = false,
    this.enRato = false,
  });

  final String patron;

  /// La parte del día con la que se lee la frase.
  final String franja;

  /// Hora de siempre, en minutos (comidas, dormir).
  final int? hora;

  /// Qué buscar en la agenda (sobre el título sin tildes).
  final String? bloque;

  /// "Más tarde": un par de horas después de ahora.
  final bool enRato;

  /// Antes de eso, no después.
  final bool antes;

  bool get esClase => bloque == _clases;
}

/// Un momento dicho en una frase.
class MomentoDicho {
  const MomentoDicho(this.momento, this.dicho, {this.sinDia = false});
  final Momento momento;

  /// Tal como lo dijo: "saliendo del trabajo".
  final String dicho;

  /// No dijo qué día: vale el próximo en que toque.
  final bool sinDia;
}

const _despues =
    r'(?:saliendo|al\s+salir|(?:cuando|apenas|ni\s+bien)\s+(?:salga|salgo)|a\s+la\s+salida|despues)';
const _de = r'\s+(?:del|de(?:\s+(?:la|el|mi|mis|las))?)\s+';
const _antes =
    r'antes\s+(?:del|de(?:\s+(?:la|el|mi|mis|las|(?:ir|entrar|salir)\s+(?:al?|a\s+la|para\s+(?:el|la))))?)\s+';
const _lugarTrabajo = r'(?:trabajo|chamba|oficina|laburo|trabajar|chambear)';
const _lugarClases = r'(?:clases?|uni|universidad|u)';
const _fin = r'(?![a-z])(?!\s+(?:de|del|con|en)\s)';

const _trabajo =
    r'\b(?:chamba|oficina|laburo|trabajar|turno)\b|\btrabajo\b(?!\s+(?:de|del|grupal|en|final|practico|con)\b)';
const _clases = r'\b(?:clases?|universidad)\b';

const momentos = [
  Momento('$_despues$_de$_lugarTrabajo$_fin', franja: 'tarde', bloque: _trabajo),
  Momento('$_antes$_lugarTrabajo$_fin', franja: 'mañana', bloque: _trabajo, antes: true),
  Momento('$_despues$_de$_lugarClases$_fin', franja: 'tarde', bloque: _clases),
  Momento('$_antes$_lugarClases$_fin', franja: 'mañana', bloque: _clases, antes: true),
  Momento('despues$_de(?:desayuno|desayunar)$_fin', franja: 'mañana', hora: 9 * 60),
  Momento('$_antes(?:desayuno|desayunar)$_fin', franja: 'mañana', hora: 7 * 60, antes: true),
  Momento('despues$_de(?:almuerzo|almorzar)$_fin', franja: 'tarde', hora: 14 * 60),
  Momento('$_antes(?:almuerzo|almorzar)$_fin', franja: 'tarde', hora: 12 * 60, antes: true),
  Momento('a\\s+la\\s+hora$_de(?:almuerzo|almorzar)$_fin', franja: 'tarde', hora: 13 * 60),
  Momento('despues$_de(?:cena|cenar)$_fin', franja: 'noche', hora: 21 * 60),
  Momento('$_antes(?:cena|cenar)$_fin', franja: 'noche', hora: 19 * 60, antes: true),
  Momento(
    'antes\\s+de\\s+(?:dormir(?:me)?|acostarme|ir(?:me)?\\s+a\\s+(?:dormir|la\\s+cama))$_fin',
    franja: 'noche',
    hora: 22 * 60,
    antes: true,
  ),
  Momento(
    '(?:al\\s+(?:levantarme|despertar(?:me)?)|(?:apenas|cuando)\\s+me\\s+(?:levante|despierte))$_fin',
    franja: 'mañana',
    hora: 7 * 60,
  ),
  // "Una hora más tarde", "no más tarde de las 5" y "llegar más tarde" dicen
  // otra cosa.
  Momento(
    '(?<!\\b(?:horas?|minutos?|min|dias?|semanas?|meses|anos?|no|a|llegar|llego|salir|salgo|dormir|dormirme|levantarme|despertarme|ir|irme|entrar|entro|volver)\\s)'
    '(?:(?:un\\s+)?(?:poco|poquito|ratito)\\s+)?(?:hoy\\s+)?(?:mas\\s+(?:tarde|tardecito|rato)|al\\s+rato)(?!\\s+(?:de|que|a|las?)\\b)$_fin',
    franja: 'tarde',
    enRato: true,
  ),
];

final _res = [for (final m in momentos) (m, RegExp('(?<![a-z])${m.patron}'))];

/// Los momentos de [texto] y el mismo texto con "en la tarde" en su lugar.
/// (`en`: dónde quedó cada uno). null si no dice ninguno.
({String texto, List<MomentoDicho> dichos, List<int> en})? sacarMomentos(String texto) {
  final n = normFecha(texto);
  if (n.length != texto.length) return null;
  final hallados = <(int, int, Momento)>[];
  for (final (m, re) in _res) {
    for (final x in re.allMatches(n)) {
      if (hallados.any((h) => x.start < h.$2 && x.end > h.$1)) continue;
      hallados.add((x.start, x.end, m));
    }
  }
  if (hallados.isEmpty) return null;
  hallados.sort((a, b) => a.$1.compareTo(b.$1));
  final out = StringBuffer();
  final en = <int>[];
  var desde = 0;
  for (final (a, b, m) in hallados) {
    out.write(texto.substring(desde, a));
    desde = b;
    // "antes del trabajo mañana": "en la mañana mañana" no se entendería.
    final dia = m.franja == 'mañana'
        ? RegExp(r'^\s+manana(?![a-z])').firstMatch(n.substring(b))
        : null;
    if (dia != null) {
      out.write('mañana ');
      desde += dia.end;
    }
    en.add(out.length);
    out.write('en la ${m.franja}');
  }
  out.write(texto.substring(desde));
  return (
    texto: out.toString(),
    dichos: [
      for (final (a, b, m) in hallados) MomentoDicho(m, texto.substring(a, b)),
    ],
    en: en,
  );
}

/// Una parte del día dicha sin hora.
final reFranjaDicha = RegExp(
  r'(?<![a-z])(?:(?:en|por)\s+la|esta)\s+(manana|tarde|noche)(?![a-z])',
);
