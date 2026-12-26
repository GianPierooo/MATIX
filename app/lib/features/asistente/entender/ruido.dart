/// Lo que ensucia un dictado antes de poder leerlo: cifras partidas, palabras
/// repetidas, muletillas y palabras mal oídas. Y la corrección de nombres con
/// lo que ya hay en el teléfono ([corregirNombres]).
///
/// Puro. No quita nada con contenido y no guarda ni envía ningún nombre.
library;

import '../../../core/comandos/fechas_es.dart' show normFecha;

RegExp _re(String s) => RegExp(s, caseSensitive: false, unicode: true);
const _i = r'(?<![\p{L}\d])';
const _f = r'(?![\p{L}\d])';

/// "1 200", "S/ 3 000": el reconocedor parte los miles.
final _miles = _re(
  r'(?<![\d.,:/])(?<!(?:las?|el|d[ií]a|cuota|piso|n[uú]mero|aula|cada) )([1-9]\d{0,2}) (\d{3})(?![\d:]|[.,]\d{3}| ?(?:ml|mililitros|gr?|gramos)(?!\p{L}))',
);

final _centimos = _re(
  '(?<=$_i(?:son|pagu[eé]|gast[eé]|cost[oó]|sali[oó]|cobr(?:o|ó|aron)|fueron|eran|de|y|vuelta|ida|soles|a) )(?<!(?:las?|el|al) \\S{0,6} )(\\d{1,3}) ([1-9]0)(?![\\d:.,/]| ?(?:de la|soles|lucas|ml|min|gr?$_f|kilos|vasos|personas))',
);

/// "le le debo\", "a ver a ver", "y y mañana".
final _repite = _re('$_i((?:\\p{L}+ ){0,2}\\p{L}+)(?:[, ]+\\1)+$_f');
const _repetibles = {
  'muy', 'no', 'casi', 'poco', 'si', 'bien', 'rico', //
  'tacu', 'cau', 'chin', 'toc', 'ja', 'jaja', 'pio',
};

final _muletillas = _re(
  '^(?:(?:(?:oye|oe|hey|hola)[, ]+)?matix$_f[, ]*|(?:eh+|em+|mmm*|o sea|osea|a ver|haber|aver|bueno|mira|pucha|ya pues|ya pe)$_f[, ]*|'
  // "este viernes", "este mes" no son muletilla.
  'este$_f[, ]+(?=(?:el|la|los|las|un|una|mi|mis|me|le|les|yo|ya|que|quiero|quisiera|necesito|tengo|hay|voy|ma[ñn]ana|hoy|ayer|a|en|'
  'gast\\p{L}+|pagu?\\p{L}+|compr\\p{L}+|cobr\\p{L}+|vend[ií]|debo|recu[eé]rdame|\\p{L}{2,}[aei]r(?:me|le|lo|la)?)$_f)|'
  // "ya el sábado tengo que…".
  'ya$_f[, ]+(?=(?:el|la|ma[ñn]ana|hoy|este|a|quiero|tengo|hay|voy|recu[eé]rdame|son)$_f))+',
);

/// Lo que el reconocedor escribe cuando oye mal algo de todos los días.
final List<(RegExp, String)> _malOido = [
  (_re('${_i}a gua$_f'), 'agua'),
  (_re('${_i}luquitas$_f'), 'lucas'),
  (_re('(?<=$_i(?:el|en|de|del|un|al|mi) )(?:paje|pasage)$_f'), 'pasaje'),
  (_re('$_i(?:nesfli[xs]?|netfli[s]?|nesflix|neflix|netflis)$_f'), 'netflix'),
  (_re('$_i(?:espotifai|spotifai|espotify)$_f'), 'spotify'),
  (_re('$_i(?:llape|yapes|yape)$_f'), 'yape'),
  (_re('${_i}llap(?=e[eoé]|[eé]$_f)'), 'yap'),
  (_re('$_i(?:plim|plyn)$_f'), 'plin'),
  (_re('${_i}voy (?:haber|aver)$_f'), 'voy a ver'),
  (_re('${_i}(?:haber|aver) si$_f'), 'a ver si'),
  (_re('^a (?=(?:comprar|pagar|llamar|recoger|estudiar|limpiar|lavar|sacar|mandar|enviar|entregar|imprimir)$_f)'), ''),
  // Jerga de plata que solo vale pegada a un número.
  (_re('(?<=\\d )(?:mangos|cocos|soletes)$_f'), 'soles'),
  // "tomé un jugo y un vaso de agua": lo primero se come, no es agua.
  (
    _re(
      '${_i}(?:me )?(?:tom[eé]|beb[ií]) ((?:un|una|dos|\\d+) (?!vasos?|botella|litro)[^\\d,]*?) y (?=(?:(?:un|una|dos|tres|\\d+) )?(?:vasos?|botellas?|litros?) de agua$_f)',
    ),
    r'comí $1 y tomé ',
  ),
];

/// Deja la frase como la habría escrito alguien con calma.
String quitarRuido(String texto) {
  var s = texto.replaceAll(RegExp('[ \t]+'), ' ').trim();
  s = s.replaceAllMapped(
    _repite,
    (m) => _repetibles.contains(m[1]!.toLowerCase()) ? m[0]! : m[1]!,
  );
  final sin = s.replaceFirst(_muletillas, '').trim();
  if (sin.contains(' ')) s = sin;
  for (var i = 0; i < 2; i++) {
    s = s.replaceAllMapped(_miles, (m) => '${m[1]}${m[2]}');
  }
  s = s.replaceAll(_re('${_i}a gua$_f'), 'agua');
  // "a las 5 45 de la mañana".
  s = s.replaceAllMapped(
    _re('$_i(a las? \\d{1,2}) ([0-5]\\d)(?= (?:de la|del? d[ií]a|[ap]m)|\$)'),
    (m) => '${m[1]}:${m[2]}',
  );
  // "comí pollo con dos vasos de agua": comida y agua.
  s = s.replaceFirstMapped(
    _re('$_i((?:com[ií]|almorc[eé]|cen[eé]|desayun[eé]) .+?) con ((?:un|una|dos|tres|\\d) (?:vasos?|tazas?) de agua)$_f'),
    (m) => '${m[1]} y tomé ${m[2]}',
  );
  // "son 44 90", "pagué 2 50": soles y céntimos.
  s = s.replaceAllMapped(_centimos, (m) => '${m[1]}.${m[2]}');
  s = s.replaceFirstMapped(
    _re('$_i(?:me )?(?:dorm[ií]|acost[eé]) (?:como )?(a las? .+?),? y (?:ya )?(?:me (?:despert[eé]|levant[eé]|par[eé])|(?:ya )?estaba en pie) (a las? .+)\$'),
    (m) => 'dormí de ${m[1]!.substring(2).trim()} a ${m[2]!.substring(2).trim()}',
  );
  s = s.replaceFirstMapped(
    _re('$_i(?:me )?(?:dorm[ií]|acost[eé]) (?:como )?(a las? .+?),? y (a las? .+?) (?:ya )?(?:me (?:despert[eé]|levant[eé]|par[eé])|(?:ya )?estaba en pie)\$'),
    (m) => 'dormí de ${m[1]!.substring(2).trim()} a ${m[2]!.substring(2).trim()}',
  );
  // "un vaso de agua no dos": para corregir hace falta el número.
  s = s.replaceFirst(_re('$_i(?:un|una)(?= (?:vaso|taza|botella) de agua,? (?:no|digo|perd[oó]n) )'), '1');
  // "a las seis digo seis y media": también es la hora.
  s = s.replaceFirstMapped(
    _re('(a las? [\\p{L}\\d:]+(?: y (?:media|cuarto|\\p{L}+))?,? (?:digo|perd[oó]n|no)),? (?=(?:una|dos|tres|cuatro|cinco|seis|siete|ocho|nueve|diez|once|doce|\\d{1,2})(?::\\d\\d| y (?:media|cuarto)| de la (?:ma[ñn]ana|tarde|noche)))'),
    (m) => '${m[1]} a las ',
  );
  for (final (re, por) in _malOido) {
    s = s.replaceAllMapped(re, (m) => m.groupCount == 0 ? por : por.replaceFirst(r'$1', m[1] ?? ''));
  }
  return s.trim();
}

// ── Sus nombres ────────────────────────────────────────────────────────────

/// Los nombres que ya están en el teléfono. Solo viven en memoria mientras se
/// lee la frase: no van a registros ni a ningún servidor.
class NombresPropios {
  const NombresPropios({
    this.personas = const [],
    this.cosas = const [],
    this.comunes = const [],
  });

  /// Con quién tiene cuentas. Solo se corrige lo que SUENA igual: cambiar a
  /// Mario por María sería peor que dejarlo mal escrito.
  final List<String> personas;

  /// Cuentas, proyectos y metas.
  final List<String> cosas;

  /// Categorías: son palabras de todos los días, así que solo si suenan igual
  /// ("cocina" no es "Comida").
  final List<String> comunes;

  bool get isEmpty => personas.isEmpty && cosas.isEmpty && comunes.isEmpty;
}

/// Cómo suena: "llape" y "yape", "Jhon" y "John", "Vásquez" y "Básques".
String comoSuena(String palabra) {
  var s = normFecha(palabra).toLowerCase();
  s = s
      .replaceAll('ch', '#')
      .replaceAll('ll', 'y')
      .replaceAll('h', '')
      .replaceAll('v', 'b')
      .replaceAll(RegExp('qu(?=[ei])'), 'k')
      .replaceAll(RegExp('c(?=[ei])|z'), 's')
      .replaceAll(RegExp('[cq]'), 'k')
      .replaceAll(RegExp('g(?=[ei])'), 'j')
      .replaceAll('x', 'ks')
      .replaceAll('w', 'u');
  return s.replaceAllMapped(RegExp(r'(.)\1+'), (m) => m[1]!);
}

int distancia(String a, String b) {
  var prev = List.generate(b.length + 1, (i) => i);
  for (var i = 1; i <= a.length; i++) {
    final cur = List.filled(b.length + 1, i);
    for (var j = 1; j <= b.length; j++) {
      final x = prev[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1);
      final y = (prev[j] < cur[j - 1] ? prev[j] : cur[j - 1]) + 1;
      cur[j] = x < y ? x : y;
    }
    prev = cur;
  }
  return prev[b.length];
}

const _seConfunden = ['mnñ', 'bpdtgckq', 'sfzx', 'rl', 'aeo', 'iu'];

/// Cuánto se aleja lo oído: letras que el micrófono confunde (m y n, b y p)
/// valen la mitad. Solo para palabras del mismo largo.
double lejos(String a, String b) {
  if (a.length != b.length) return distancia(a, b).toDouble();
  var t = 0.0;
  for (var i = 0; i < a.length; i++) {
    if (a[i] == b[i]) continue;
    t += _seConfunden.any((g) => g.contains(a[i]) && g.contains(b[i])) ? .5 : 1;
  }
  return t;
}

final _palabra = _re(r'\p{L}{3,}');
final _trasPreposicion = RegExp(
  r'(?:^|\s)(?:a|al|con|de|del|en|por|para|desde|proyecto|cuenta)\s+(?:(?:el|la|mi)\s+)?$',
);

/// Cambia una palabra mal oída por un nombre suyo que se le parece. Si se
/// parece a dos, la deja como vino y avisa por [parejos] cuáles eran.
String corregirNombres(
  String texto,
  NombresPropios suyos, {
  void Function(String oida, List<String> cuales)? parejos,
}) {
  if (suyos.isEmpty) return texto;
  List<String> partes(List<String> xs) => {
    for (final x in xs)
      for (final m in _palabra.allMatches(x)) m[0]!,
  }.toList();
  final personas = partes(suyos.personas), cosas = partes(suyos.cosas);
  final comunes = partes(suyos.comunes);
  final ya = {
    for (final p in [...personas, ...cosas, ...comunes]) normFecha(p),
  };
  return texto.replaceAllMapped(_palabra, (m) {
    final w = m[0]!, n = normFecha(w);
    if (ya.contains(n) || RegExp(r'[aei]r(?:me|le|lo|la|se)?$').hasMatch(n)) {
      return w;
    }
    final suena = comoSuena(w);
    final antes = normFecha(texto.substring(0, m.start));
    final sitio = _trasPreposicion.hasMatch(antes);
    final despues = normFecha(texto.substring(m.end));
    final persona =
        sitio ||
        RegExp(r'^\s+(?:ya\s+)?me\s+(?:deb|pag|prest|yape|pline|dio|devolv)').hasMatch(despues);
    final iguales = {
      if (persona)
        for (final p in personas)
          if (comoSuena(p) == suena) p,
      if (sitio)
        for (final c in [...cosas, ...comunes])
          if (comoSuena(c) == suena) c,
    };
    if (iguales.length == 1) return iguales.single;
    if (iguales.length == 2) parejos?.call(w, iguales.toList());
    if (iguales.isNotEmpty || !sitio || n.length < 6) return w;
    // "tanbora" por "Tambora": palabras largas, del mismo largo y principio.
    final parecidas = {
      for (final c in cosas)
        if (c.length >= 6 &&
            (c.length - n.length).abs() <= 1 &&
            normFecha(c).substring(0, 2) == n.substring(0, 2) &&
            // "ahorro" y "Ahorros", "casera" y "Casero": otra palabra.
            normFecha(c).substring(0, 5) != n.substring(0, 5) &&
            lejos(comoSuena(c), suena) <= 1)
          c,
    };
    if (parecidas.length == 2) parejos?.call(w, parecidas.toList());
    return parecidas.length == 1 ? parecidas.single : w;
  });
}
