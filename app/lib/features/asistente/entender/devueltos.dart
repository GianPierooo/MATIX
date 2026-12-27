part of 'compartida.dart';

/// Un solo verbo para varias personas, cada una con lo suyo: "le devolví 100 a
/// Ana y 20 a Luis", "Ana me pagó 50 y Luis 30". Sale una frase completa por
/// persona, y cada una se lee como si la hubiera dicho sola.
Compartida? leerDevueltos(
  String texto,
  DateTime ahora,
  List<Cosa> Function(String) leer,
) {
  final s = _enOrden(prepararDicho(texto, ahora));
  final n = normFecha(s);
  if (n.length != s.length || RegExp(r'\d').allMatches(n).length < 2) return null;
  final tiempos = tiemposDe(n);

  /// "100 dólares a Ana", "a Ana 100", "Ana 50" o "50 Ana", desde [i].
  ({String quien, String monto, int fin})? par(int i, {required bool a}) {
    final conA = a ? r'(?:a|al)\s+' : '';
    final m = _montoDe.firstMatch(n.substring(i));
    if (m != null) {
      final en = RegExp('^\\s+$conA').firstMatch(n.substring(i + m.end));
      final p = en == null
          ? null
          : _persona(s, n, i + m.end + en.end) ?? (a ? _cualquiera(s, n, i + m.end + en.end) : null);
      if (p == null) return null;
      return (quien: _quien(n, i + m.end + en!.end, p), monto: _montoDicho(m), fin: _queDebia(n, p.fin));
    }
    final en = RegExp('^$conA').firstMatch(n.substring(i));
    final p = en == null
        ? null
        : _persona(s, n, i + en.end) ?? _oficio(s, n, i + en.end) ?? (a ? _cualquiera(s, n, i + en.end) : null);
    if (p == null) return null;
    final v = RegExp(r'^\s+(?:(?:ya\s+)?me\s+(?:devolvio|pago|abono|cancelo|yapeo|debe)\s+)?').firstMatch(n.substring(p.fin));
    final x = v == null ? null : _montoDe.firstMatch(n.substring(p.fin + v.end));
    if (x == null) return null;
    return (
      quien: _quien(n, i + en!.end, p),
      monto: _montoDicho(x),
      fin: _queDebia(n, p.fin + v!.end + x.end),
    );
  }

  Compartida? desde(int ini, int i, {required bool mio, String verbo = 'devolví'}) {
    final pares = <({String quien, String monto, int fin})>[];
    var j = i;
    while (true) {
      final x = par(j, a: mio);
      if (x == null) break;
      pares.add(x);
      final sep = RegExp(r'^(?:\s*,\s*(?:y\s+)?|\s+(?:y|e)\s+)(?:(?:tambien|al\s+toque|luego|despues|otros?|de\s+ahi)\s+)*')
          .firstMatch(n.substring(x.fin));
      if (sep == null) {
        // "Hilda 12 Norma 15", sin la coma.
        if (mio || !n.startsWith(' ', x.fin) || par(x.fin + 1, a: false) == null) break;
        j = x.fin + 1;
        continue;
      }
      j = x.fin + sep.end;
      // "y le devolví 20 a Luis", con el verbo otra vez.
      final otra = mio ? _yoDevolvi.firstMatch(n.substring(j)) : null;
      if (otra != null) j += otra.end;
    }
    if (pares.length < 2) return null;
    // "100 dólares a Ana y 50 a Luis": los 50 también son dólares.
    final us = pares.first.monto.endsWith('dólares') &&
        !RegExp(r'(?:soles|s/)').hasMatch(n.substring(i, pares.last.fin));
    if (!const {'devolví', 'debe'}.contains(verbo) && !us) return null;
    String monto(String m) => us && !m.endsWith('dólares') ? '$m dólares' : m;
    var fin = pares.last.fin;
    // El día, pegado antes o después, vale para todos.
    var de = ini;
    var dia = '';
    for (final t in tiempos.where((t) => t.dia)) {
      if (t.fin <= ini && n.substring(t.fin, ini).trim().isEmpty) {
        de = t.ini;
        if (n.substring(t.ini, t.fin) != 'hoy') dia = ' ${s.substring(t.ini, t.fin)}';
      } else if (t.ini >= fin && n.substring(fin, t.ini).trim().isEmpty) {
        fin = t.fin;
        if (n.substring(t.ini, t.fin) != 'hoy') dia = ' ${s.substring(t.ini, t.fin)}';
      }
    }
    // "por la torta", "de los pasajes a Tarapoto": para qué fue, de todos.
    var nota = '';
    final cola = RegExp(
      r'^\s+(?:por|del?)\s+((?:(?:el|la|los|las|lo\s+del?)\s+)?[a-z]+(?:\s+del?\s+(?:(?:el|la|los|las)\s+)?[a-z]+)?)(?:\s+que\s+(?:les?|nos)\s+[a-z]+)?(?=\s*$|\s*[,.]|\s+y\s)',
    ).firstMatch(n.substring(fin));
    if (cola != null && !tiempos.any((t) => t.dia && t.ini >= fin && t.ini < fin + cola.end)) {
      nota = s.substring(n.indexOf(cola[1]!, fin), n.indexOf(cola[1]!, fin) + cola[1]!.length);
      fin += cola.end;
    } else {
      final antes = RegExp(
        r'(?:^|\s)(?:por|del?)\s+((?:(?:el|la|los|las)\s+)?[a-z]+(?:\s+(?:a|al|del?)\s+(?:(?:el|la|los|las)\s+)?[a-z]+)?)\s*,?\s*$',
      ).firstMatch(n.substring(0, de));
      if (antes != null && dia.isEmpty) {
        final a = n.indexOf(antes[1]!, antes.start);
        nota = s.substring(a, a + antes[1]!.length);
        de = antes.start;
      }
    }
    if (verbo == 'debe') {
      return Compartida(
        _bordes(s.substring(0, de)),
        [for (final p in pares) _prestamo(p.quien, monto(p.monto), nota)],
        _bordes(s.substring(fin)),
      );
    }
    final cosas = [
      for (final p in pares)
        ...leer(
          mio
              ? 'le $verbo ${monto(p.monto)} a ${p.quien}$dia'
              : '${p.quien} me devolvió ${monto(p.monto)}$dia',
        ),
    ];
    if (cosas.length != pares.length) return null;
    return Compartida(_bordes(s.substring(0, de)), cosas, _bordes(s.substring(fin)));
  }

  for (final w in RegExp(r'(?<![a-z0-9])[a-z]').allMatches(n)) {
    final i = w.start;
    if (tiempos.any((t) => i > t.ini && i < t.fin)) continue;
    final r = n.substring(i);
    final yo = _yoDevolvi.firstMatch(r);
    if (yo != null) {
      final k = desde(i, i + yo.end, mio: true);
      if (k != null) return k;
      continue;
    }
    final deuda = RegExp(r'^(?:le|les)\s+(debo|preste)\s+').firstMatch(r);
    if (deuda != null) {
      final k = desde(i, i + deuda.end, mio: true, verbo: deuda[1] == 'debo' ? 'debo' : 'presté');
      if (k != null) return k;
      continue;
    }
    final ellos = RegExp(r'^(?:ya\s+)?me\s+(?:devolvieron|pagaron|abonaron|devolvio|pago|(deben?))\s+(?:(?:plata|dinero)\s+)?').firstMatch(r);
    if (ellos != null) {
      final k = desde(i, i + ellos.end, mio: false, verbo: ellos[1] == null ? 'devolví' : 'debe');
      if (k != null) return k;
      continue;
    }
    final p = _persona(s, n, i);
    if (p != null &&
        RegExp(r'^\s+(?:ya\s+)?me\s+(?:devolvio|pago|abono|cancelo|yapeo|debe)\s+(?:los\s+)?(?:s/\s*)?\d').hasMatch(n.substring(p.fin))) {
      final debe = RegExp(r'^\s+(?:ya\s+)?me\s+debe').hasMatch(n.substring(p.fin));
      final k = desde(i, i, mio: false, verbo: debe ? 'debe' : 'devolví');
      if (k != null) return k;
    }
  }
  return null;
}

final _yoDevolvi = RegExp(
  r'^(?:(?:ya|yo)\s+)*(?:(?:le|les)\s+(?:ya\s+)?(?:devolvi|pague|abone|cancele|yapee)|devolvi)\s+(?:l[oa]s?\s+del?\s+(?:(?:el|la|los)\s+)?[a-z]+\s+)?',
);
final _montoDe = RegExp('^$_cuanto(?![a-z0-9])');

String _montoDicho(Match m) =>
    '${m[1]}${_enDolares.hasMatch(m[0]!) ? ' dólares' : ''}';

/// "que le debía": ya se sabe, no es parte de la que sigue.
int _queDebia(String n, int fin) {
  final m = RegExp(
    r'^\s+que\s+(?:yo\s+)?(?:(?:me|le|les)\s+)?(?:debian?|debe|debo|habian?\s+prestado|presto|preste)(?![a-z])',
  ).firstMatch(n.substring(fin));
  return m == null ? fin : fin + m.end;
}

/// "al vecino" es "el vecino".
String _quien(String n, int i, _Quien p) =>
    RegExp(r'(?:^|\s)al\s+$').hasMatch(n.substring(0, i)) && !p.nombre.contains(RegExp(r'^[A-ZÁÉÍÓÚÑ]'))
    ? 'el ${p.nombre}'
    // "su hermano Bruno": con el nombre basta.
    : p.nombre.replaceFirst(RegExp(r'^su\s+[a-zñ]+\s+(?=\S)', caseSensitive: false), '');

/// "el practicante", solo dentro de una lista con montos.
_Quien? _oficio(String s, String n, int i) {
  final m = RegExp(r'^(?:el|la)\s+[a-z]{3,}(?=\s+(?:s/\s*)?\d)').firstMatch(n.substring(i));
  return m == null ? null : (nombre: s.substring(i, i + m.end), fin: i + m.end);
}

/// "a Iker": un nombre que no está en la lista. Solo cuenta porque viene tras
/// la "a" y con su monto, y tiene que haber por lo menos dos así.
_Quien? _cualquiera(String s, String n, int i) {
  final m = RegExp(
    r'^(?!(?:la|el|los|las|mi|mis|su|sus|un|una|cada|todos|todas|medias|cuenta|casa|cambio|fin|tiempo|mano)(?![a-z]))[a-z]{3,}(?![a-z])',
  ).firstMatch(n.substring(i));
  if (m == null) return null;
  final t = s.substring(i, i + m.end);
  return (nombre: '${t[0].toUpperCase()}${t.substring(1)}', fin: i + m.end);
}

String _bordes(String x) => x
    .replaceFirst(RegExp(r'^[\s,.;]+(?:y\s+)?'), '')
    .replaceFirst(RegExp(r'(?:[\s,.;]+|\s+(?:y|e|que)|^(?:este|oye|anota|apunta))+$', caseSensitive: false), '')
    .trim();

Cosa _prestamo(String quien, String monto, String nota) {
  final us = monto.endsWith('dólares');
  final v = _valor(monto.replaceFirst(' dólares', ''))!;
  final t = '$quien me debe $monto';
  return Cosa(
    tipo: TipoCosa.deuda,
    texto: t,
    titulo: t,
    monto: v,
    deuda: OrdenDeuda(
      AccionDeuda.prestamo,
      DireccionDeuda.meDeben,
      _nombre(quien),
      us ? enSoles(v) : v,
      nota: us ? notaEnDolares(v, nota) : nota,
      dolares: us ? v : null,
    ),
  );
}

String _fechaDicha(String iso) {
  const meses = [
    'enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', //
    'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre',
  ];
  return '${int.parse(iso.substring(8, 10))} de ${meses[int.parse(iso.substring(5, 7)) - 1]}';
}

/// Lo mismo dicho en otro orden: "le debemos a la agencia 900" es "le debemos
/// 900 a la agencia". Se acomoda una vez y lo demás se lee igual.
String _enOrden(String s) {
  for (final (re, como) in [..._sinonimos, ..._sinonimos, ..._ordenes]) {
    final n = normFecha(s);
    if (n.length != s.length) return s;
    final m = re.firstMatch(n);
    if (m == null) continue;
    // Los grupos, con sus tildes: se buscan uno tras otro.
    var x = m.start;
    final g = <String>[];
    for (var k = 1; k <= m.groupCount; k++) {
      final v = m[k];
      if (v == null) {
        g.add('');
        continue;
      }
      final a = n.indexOf(v, x);
      g.add(s.substring(a, a + v.length));
      x = a + v.length;
    }
    s = '${s.substring(0, m.start)}${como(g)}${s.substring(m.end)}';
  }
  return s;
}

const _plata = r'((?:s/\s*)?\d[\d.,]*\d|\d)(?!\d)(\s+(?:soles|sol|lucas|dolares|dolar|usd)(?![a-z]))?';
const _aAlguien = r'(al?\s+(?!medias)(?:[a-z]+\s+){1,5}?)';
final _ordenes = <(RegExp, String Function(List<String>))>[
  // "almuerzo con Teresa 64, pagué yo".
  (RegExp('(?<![a-z])(almuerzo|cena|desayuno|lonche|taxi|pizza|pollo|chifa|cine)\\s+(con\\s+[a-z]+(?:\\s+[a-z]+){0,3}?)\\s+$_plata(?=.*(?:pague\\s+yo|yo\\s+pague))'), (g) => '${g[0]} ${g[2]}${g[3]} ${g[1]}'),
  // "los 120 que les di a Renato y Camila todavía me los deben".
  (RegExp('(?:los\\s+)?$_plata\\s+que\\s+(les?)\\s+(?:di|preste|pase)\\s+(a\\s+[a-z ]+?)\\s+(?:(?:todavia|aun)\\s+)?me\\s+l[oa]s\\s+deben?(?![a-z])'), (g) => '${g[2]} presté ${g[0]}${g[1]} ${g[3]}'),
  // "quedaron en devolverme 45 Liz y Martín".
  (RegExp(r'(?<![a-z])(quedaron|quedo)\s+en\s+(?:devolverme|pagarme|darme)\s+(?=(?:s/\s*)?\d)'), (g) => g[0].toLowerCase() == 'quedo' ? 'me debe ' : 'me deben '),
  // "28 soles que me debe Pamela y otros 28 Jairo".
  (RegExp('(?<=^|anota\\s|apunta\\s|que\\s)$_plata\\s+que\\s+(me\\s+deben?)\\s+(?=[a-z])'), (g) => '${g[2]} ${g[0]}${g[1]} '),
  // "cada uno de los mellizos Lucas y Adrián me debe 15".
  (RegExp('cada\\s+uno\\s+de\\s+(?:los\\s+[a-z]+\\s+)?([a-z]+\\s+y\\s+[a-z]+)\\s+me\\s+debe\\s+$_plata'), (g) => '${g[0]} me deben ${g[1]}${g[2]} cada uno'),
  // "del préstamo Magaly ya me dio 200".
  (RegExp(r'(?<![a-z])(?:del\s+prestamo|de\s+la\s+deuda|de\s+su\s+deuda)\s*,?\s+([a-z]+)\s+(?:ya\s+)?me\s+dio(?=\s+(?:s/\s*)?\d)'), (g) => '${g[0]} me devolvió'),
  // "Edson por fin se puso al día con los 40 de su deuda".
  (RegExp('(?:por\\s+fin\\s+)?se\\s+puso\\s+al\\s+dia\\s+con\\s+(?:los\\s+)?$_plata(?:\\s+de\\s+su\\s+deuda)?(?:\\s+conmigo)?'), (g) => 'me devolvió ${g[0]}${g[1]}'),
  // "entre tres no entre cuatro".
  (RegExp(r'entre\s+\d+\s*,?\s+no\s*,?\s+(entre\s+\d+)'), (g) => g[0]),
  // "le debo 80 a Gonzalo y a mí me debe 30 Elvira".
  (RegExp(r'\s+y\s+a\s+mi\s+me\s+(deben?)(?![a-z])'), (g) => ', me ${g[0]}'),
  // "les presté 200, les presté a…".
  (RegExp('((?:le|les)\\s+(?:preste|debo|fie))\\s+$_plata\\s*,?\\s+(?:le|les)\\s+(?:preste|debo|fie)(?=\\s+a\\s)'), (g) => '${g[0]} ${g[1]}${g[2]}'),
  // "le debemos plata a Gustavo entre Edith y yo, son 500".
  (RegExp('(debemos)\\s+(?:plata\\s+|dinero\\s+)?$_aAlguien((?:entre\\s+[a-z ]+?\\s+)?)(?:\\d+\\s+meses\\s+)?,?\\s*(?:son\\s+|como\\s+)?$_plata'),
    (g) => '${g[0]} ${g[3]}${g[4]} ${g[1].trim()} ${g[2].trim()}'.trimRight()),
  // "a don Teófilo le debemos 1000".
  (RegExp('(?<![a-z])$_aAlguien,?\\s*((?:le|les)\\s+debemos)\\s+$_plata'), (g) => '${g[1]} ${g[2]}${g[3]} ${g[0].trim()}'),
  // "a la bodega Rosita y Pancho le debo 18".
  (RegExp('(?<![a-z])(a\\s+(?:la|el)\\s+${_negocio.pattern.substring(1, _negocio.pattern.length - 1)}\\s+[a-z ]+?)\\s+(le\\s+debo)\\s+$_plata'), (g) => '${g[1]} ${g[2]}${g[3]} ${g[0]}'),
  // "nos prestó 400 el señor Cipriano a mí y a Dayana".
  (RegExp('(nos\\s+(?:presto|fio))\\s+$_plata\\s+((?!a\\s|para\\s|por\\s|y\\s)[a-z]+(?:\\s+(?!a\\s|para\\s|por\\s|y\\s)[a-z]+){0,2})'), (g) => '${g[3]} ${g[0]} ${g[1]}${g[2]}'),
  // "el regalo de la profe entre 5, yo puse todo, los 85".
  (RegExp('(entre\\s+(?:los\\s+)?\\d{1,2}(?:\\s+personas)?)\\s*,?\\s+(yo\\s+(?:puse|pague)(?:\\s+todo)?)\\s*,?\\s+(?:los\\s+)?$_plata'), (g) => '${g[2]}${g[3]} ${g[0]} ${g[1]}'),
  // "es de parte de seis".
  (RegExp(r'(?:es\s+|va\s+)?de\s+parte\s+de\s+(\d{1,2})(?!\d)'), (g) => 'somos ${g[0]}'),
  // "una para mí, una para Lorena y otra para Dilan".
  (RegExp(r'un[ao]\s+para\s+mi\s*,?\s+(?:y\s+)?(?:una?|otr[ao])\s+para\s+([a-z]+)\s*,?\s*(?:y\s+)?(?:una?|otr[ao])\s+para\s+([a-z]+)'), (g) => 'entre ${g[0]}, ${g[1]} y yo'),
  (RegExp(r'un[ao]\s+para\s+mi\s*,?\s+(?:y\s+)?(?:una?|otr[ao])\s+para\s+([a-z]+)(?![a-z])'), (g) => 'entre ${g[0]} y yo'),
];

/// "los chicos de la oficina me deben 85 de la torta": sin nombres, el grupo
/// es quien debe.
Compartida? leerGrupo(String texto, DateTime ahora) {
  final s = prepararDicho(texto, ahora);
  final n = normFecha(s);
  if (n.length != s.length) return null;
  final m = RegExp(
    '(?<![a-z])((?:los|las|mis|unos|unas)\\s+(?!\\d)[a-z]+(?:\\s+(?!me\\s|le\\s|les\\s|que\\s+(?:me|le)\\s)[a-z]+){0,7}?)\\s+(?:(?:todavia|aun|ya)\\s+)?(?:me\\s+deben\\s+)+'
    '((?:(?:el|la|los|las|del?)\\s+)+[a-z]+(?:\\s+(?!s/)[a-z]+)?\\s+)?(?:como\\s+)?$_plata(?!\\s*(?:cada|a\\s+cada))'
    '(?:\\s+no\\s*,?\\s+$_plata)?(?:\\s+(?:todavia|aun))?(?:\\s+(?:del?|por|para)\\s+((?:(?:el|la|los|las|lo)\\s+)?[a-z]+(?:\\s+del?\\s+[a-z]+)?))?',
  ).firstMatch(n);
  if (m == null) return null;
  final v = _valor((m[5] ?? m[3]!).replaceFirst(RegExp(r's/\s*'), ''));
  if (v == null || v <= 0) return null;
  final us = _enDolares.hasMatch(m[0]!);
  String dicho(String x) {
    final a = n.indexOf(x, m.start);
    return s.substring(a, a + x.length).trim();
  }

  final g = dicho(m[1]!);
  final quien = '${g[0].toUpperCase()}${g.substring(1)}';
  final nota = (m[7] ?? m[2] ?? '').trim().replaceFirst(RegExp(r'^del?\s+'), '');
  final t = '${quien[0].toLowerCase()}${quien.substring(1)} me deben ${_num(v)}${us ? ' dólares' : ''}';
  return Compartida(
    s.substring(0, m.start).replaceFirst(RegExp(r'(?:[\s,.;]+|\s+(?:y|e|que))+$'), '').trim(),
    [
      Cosa(
        tipo: TipoCosa.deuda,
        texto: t,
        titulo: t,
        monto: v,
        deuda: OrdenDeuda(
          AccionDeuda.prestamo,
          DireccionDeuda.meDeben,
          quien,
          us ? enSoles(v) : v,
          nota: us ? notaEnDolares(v, nota) : nota,
          dolares: us ? v : null,
        ),
      ),
    ],
    s.substring(m.end).replaceFirst(RegExp(r'^[\s,.;]+(?:y\s+)?'), '').trim(),
  );
}

/// Si dicho en otro orden cambia, la frase acomodada; null si ya lo estaba.
String? acomodada(String dicho, DateTime ahora) {
  final s = prepararDicho(dicho, ahora), x = _enOrden(s);
  return x == s || _enOrden(prepararDicho(x, ahora)) != x ? null : x;
}
