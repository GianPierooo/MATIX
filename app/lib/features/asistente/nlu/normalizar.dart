import '../../matix/domain/respuesta_asistente.dart' show quitarLlamado;

/// Paso 1 del asistente sin IA (docs/Asistente_Sin_IA.md §4): deja la frase
/// lista para los comandos SIN cambiar su sentido. Es puro y determinista.
///
/// - quita el llamado ("Oye Matix, ...") y las muletillas ("porfa", "a ver",
///   "este,", "pe" al final);
/// - pasa números en palabras a dígitos ("veinte soles" → "20 soles",
///   "a las cinco y media" → "a las 5:30", "a la una" → "a la 1");
/// - cambia jerga peruana y abreviaturas por la palabra que los parsers
///   conocen ("20 lucas" → "20 soles", "la chamba" → "el trabajo",
///   "pa hoy" → "para hoy", "q" → "que").
///
/// Conserva tildes y mayúsculas del resto: los parsers de cada área ya las
/// manejan. Si al limpiar no queda nada, devuelve la frase original.
///
/// Con [sinonimos] en false no reescribe el pedido (lo usa `entender`, que
/// primero separa la frase y mira el verbo de cada trozo).
String prepararFrase(String texto, {bool sinonimos = true}) {
  final original = texto.trim();
  var s = quitarLlamado(original);
  // "Hola Matix" es solo el saludo: queda "Hola".
  if (s.isEmpty) {
    final saludo = RegExp(
      r'^(hola|buen[oa]s?\s+(?:dias|días|tardes|noches))\b',
      caseSensitive: false,
    ).firstMatch(original);
    return saludo?.group(1) ?? original;
  }
  s = _quitarMuletillas(s);
  s = _jerga(s);
  // "18 por ciento" antes de pasar números: si no, "ciento" se vuelve 100.
  s = s.replaceAll(RegExp(r'\s*por\s+ciento\b', caseSensitive: false), '%');
  s = numerosEnPalabras(s);
  s = _quitarEntrada(s);
  if (sinonimos) s = _sinonimosPedido(s);
  s = s.replaceAll(RegExp(r'\s+'), ' ').trim();
  return s.isEmpty ? original : s;
}

// ── Cómo empieza ───────────────────────────────────────────────────────────

const _finT = r'(?![\p{L}\d])';
RegExp _reU(String s) => RegExp(s, caseSensitive: false, unicode: true);

/// "ah y también ...", "se me olvidó anotar que ...": no dicen nada de la
/// cosa, y con ellas delante se perdía el día.
final _ahY = _reU('^(?!ay (?:que|una?|algo) )(?:(?:ah|ay|uy|oh|eh)$_finT[\\s,]*)+(?:y$_finT\\s*)?(?:tambi[eé]n$_finT\\s*)?(?=\\p{L})');
final _olvidoAnotar = _reU(
  '^(?:(?:casi|ya)\\s+)?(?:(?:se\\s+me|me)\\s+(?:olvid[oóeé]|pas[oó]|estaba\\s+olvidando|hab[ií]a\\s+olvidado)|olvid[eé]|(?:me\\s+)?falt[oóa])\\s+(?:de\\s+)?'
  '(?:anotar|apuntar|registrar|decir|contar|avisar|poner|agregar|guardar)(?:te|lo|me)?$_finT[\\s,:]*(?:que$_finT\\s*)?(?=\\p{L}|\\d)',
);

/// "anota que ayer gasté 35": lo que manda es lo que sigue.
final _anotaPasado = _reU(
  '^(?:an[oó]ta(?:me|lo)?|ap[uú]nta(?:me|lo)?|registra(?:me)?|agrega(?:me)?|guarda(?:me)?|pon(?:me)?)\\s+(?:de\\s+)?que\\s+'
  '(?=(?:(?:ayer|anteayer|antier|anoche|hoy|antes\\s+de\\s+ayer|el\\s+(?:lunes|martes|mi[eé]rcoles|jueves|viernes|s[aá]bado|domingo)(?:\\s+pasado)?|en\\s+la\\s+(?:ma[ñn]ana|tarde|noche)|esta\\s+(?:ma[ñn]ana|tarde|noche))\\s+)+'
  '(?:ya\\s+)?(?:(?:me|le|les|nos)\\s+)?(?:gast|pag|compr|com[ií]|almor|desayun|cen[eéa]|corr[ií]|entren|cobr|dorm|tom[eé]|yape|pline|prest|deposit|dieron|gan[eé]|vend[ií]|camin|nad[eé]|hice|fui|pes[eé]))',
);

/// "compra pan", "cómprame leche": un pedido, no algo ya comprado. "Compra
/// de útiles 80" y "compra 20 en el mercado" sí son plata.
final _mandaComprar = _reU(
  '(^(?:(?:hoy|pasado\\s+ma[ñn]ana|ma[ñn]ana|(?:el|este)\\s+(?:lunes|martes|mi[eé]rcoles|jueves|viernes|s[aá]bado|domingo))\\s+)?|[,.;]\\s*|\\s(?:y|que)\\s+)(compra|c[oó]mpra(?:me|nos|te|le|les)|tr[aá]e(?:me|nos|te|le)?|cons[ií]gue(?:me|nos|te|le)?)'
  '(?=\\s+(?!(?:de|del|en|por|con|a|al|online|total|fue)$_finT|\\d+(?:[.,]\\d+)?\\s*(?:soles?|en|de|por|\$))\\p{L}|\\s+\\d+\\s+(?!soles?$_finT|en$_finT|de$_finT|por$_finT)\\p{L})',
);

String _quitarEntrada(String s) {
  final r = s
      .replaceFirst(_ahY, '')
      .replaceFirst(_olvidoAnotar, '')
      .replaceFirst(_anotaPasado, '');
  // Con precio al final ("compra pan 5 soles") es una compra hecha.
  if (_reU('\\d+(?:[.,]\\d+)?\\s*(?:soles?)?\\s*\$').hasMatch(r) &&
      _reU('^compra$_finT').hasMatch(r)) {
    return r;
  }
  return r.replaceAllMapped(_mandaComprar, (m) {
    final v = m[2]!.toLowerCase();
    // "si Ana compra pan", "que trae torta" no son pedidos.
    if (m[1]!.trim() == 'que') return m[0]!;
    final inf = v.startsWith('c') && v.contains('mpra')
        ? 'comprar'
        : v.startsWith('t')
        ? 'traer'
        : 'conseguir';
    return '${m[1]}$inf';
  });
}

// ── Sinónimos de pedido ────────────────────────────────────────────────────

/// Formas distintas de pedir lo mismo, llevadas a la que los parsers de cada
/// área ya conocen (sin tocar lo que sigue). Aprendidas del banco
/// `docs/fixtures/asistente_es.json`.
final List<(RegExp, String)> _sinonimos = [
  // Apuntes.
  (
    RegExp(
      r'^(?:ap[uú]nta(?:me)?|an[oó]ta(?:me)?\s+esto|an[oó]tame)\b\s*:?\s*',
      caseSensitive: false,
    ),
    'anota: ',
  ),
  (RegExp(r'^anota:\s+que\s+(?=(?:mi|mis|el|la|los|las|tu|su|en|no|hay|tengo)\s)|^an[oó]ta\s+que\s+', caseSensitive: false), 'anota: '),
  // Ver tareas.
  (
    RegExp(
      r'^(?:cu[aá]les\s+son\s+mis\s+tareas|mu[eé]strame\s+mis\s+tareas|'
      r'(?:qu[eé]|que)\s+tareas\s+me\s+faltan|(?:qu[eé]|que)\s+tengo\s+pendiente|'
      r'mis\s+tareas|ver\s+mis\s+tareas)\s*[?.!]*$',
      caseSensitive: false,
    ),
    'mis pendientes',
  ),
  // Crear tareas.
  (
    RegExp(
      r'^(?:crear\s+(?:una\s+)?tarea|agrega(?:me)?\s+a\s+mis\s+pendientes|'
      r'a[nñ]ade\s+a\s+mis\s+pendientes)\b(?!\s+con\s+eso\b)\s*:?',
      caseSensitive: false,
    ),
    'crea tarea ',
  ),
  // Hora.
  (
    RegExp(
      r'^(?:dime|me\s+das|dame)\s+la\s+hora\b|'
      r'^(?:qu[eé]|que)\s+hora\s+es\s+ahorita\b',
      caseSensitive: false,
    ),
    'qué hora es',
  ),
  // Saludos escritos rápido.
  (RegExp(r'^(?:gracia+s+|graxias)[!.]*$', caseSensitive: false), 'gracias'),
  (RegExp(r'^(?:oki+|okey|okas|oka)[!.]*$', caseSensitive: false), 'ok'),
  // Órdenes sobre tareas.
  (
    RegExp(r'^termina\s+la\s+tarea\b', caseSensitive: false),
    'completa la tarea',
  ),
  (RegExp(r'^quita\s+la\s+tarea\b', caseSensitive: false), 'borra la tarea'),
  (
    RegExp(r'^saca\s+de\s+la\s+papelera\b', caseSensitive: false),
    'restaura la tarea',
  ),
  (
    RegExp(
      r'^(?:posterga|aplaza|pospon(?:e|gamos)|reprograma)\b',
      caseSensitive: false,
    ),
    'mueve',
  ),
  (
    RegExp(
      r'^(?:listo|ya\s+est[aá]|ya\s+termin[eé]|ya\s+hice)\s+lo\s+de\b',
      caseSensitive: false,
    ),
    'completa lo de',
  ),
];

/// Los que reordenan la frase (lo dicho al final pasa adelante).
final List<(RegExp, String Function(Match))> _reordenar = [
  // "ya pagué la luz, márcala como hecha" → "completa pagué la luz" (la
  // búsqueda difusa encuentra "pagar la luz").
  (
    RegExp(
      r'^(?:ya\s+)?(.+?),?\s+m[aá]rca(?:la|lo)\s+como\s+'
      r'(?:hecha|hecho|lista|listo|completada|completado)$',
      caseSensitive: false,
    ),
    (m) => 'completa ${m[1]}',
  ),
  // "la tarea X no está hecha, reábrela".
  (
    RegExp(
      r'^(?:la\s+tarea\s+)?(.+?)\s+no\s+est[aá]\s+(?:hecha|lista),?\s+'
      r're[aá]bre(?:la|lo)$',
      caseSensitive: false,
    ),
    (m) => 'reabre la tarea ${m[1]}',
  ),
  // "alarga la reunión a 2 horas" → "que la reunión dure 2 horas".
  (
    RegExp(
      r'^(?:alarga|extiende|estira|acorta)\s+(.+?)\s+(?:a|hasta)\s+'
      r'((?:una|media|\d).*)$',
      caseSensitive: false,
    ),
    (m) => 'que ${m[1]} dure ${m[2]}',
  ),
];

String _sinonimosPedido(String s) {
  var r = s;
  for (final (re, rep) in _sinonimos) {
    r = r.replaceFirst(re, rep);
  }
  for (final (re, f) in _reordenar) {
    r = r.replaceFirstMapped(re, f);
  }
  return r;
}

// ── Muletillas ─────────────────────────────────────────────────────────────

final RegExp _muletillaInicio = RegExp(
  r'^(?:(?:oye|oe|ey|hey|a\s+ver|mira|bueno|este|eh+|em+|pucha|oiga)\s*[,.]\s*|'
  r'(?:oye|oe|a\s+ver|pucha|oiga)\s+)+',
  caseSensitive: false,
);

final RegExp _cortesia = RegExp(
  r'[,\s]*\b(?:por\s+favor|porfa(?:vor)?|por\s+fa|porfis|plis|please|pls)\b[,.!]*',
  caseSensitive: false,
);

final RegExp _muletillaFinal = RegExp(
  r'[,\s]+(?:pe|pes|pues|ps|ya|nomas|nomás|no\?)\s*[.!?]*$',
  caseSensitive: false,
);

String _quitarMuletillas(String s) {
  var r = s.replaceAll(_cortesia, ' ').trim();
  for (var i = 0; i < 3; i++) {
    final antes = r;
    r = r.replaceFirst(_muletillaInicio, '').trim();
    r = r.replaceFirst(_muletillaFinal, '').trim();
    if (r == antes) break;
  }
  // "...," o ", ..." que quedaron colgando.
  return r.replaceAll(RegExp(r'^[,.\s]+|[,\s]+$'), '');
}

// ── Jerga y abreviaturas ───────────────────────────────────────────────────

/// Lo que va delante de Lucas cuando es una persona.
final _lucasPersona = RegExp(
  r'(?:^|(?<!\d\s)(?<!\p{L})(?:a|con|de|para|por|y|e|que|don|mi|primo|hermano|amigo|mellizos|gemelos|hermanos))\s*$',
  caseSensitive: false,
  unicode: true,
);

/// Reemplazos de palabra completa (sin importar mayúsculas). El orden importa
/// poco: ninguno produce otro.
const Map<String, String> _jergaPalabras = {
  'lucas': 'soles',
  'luca': 'sol',
  'cocos': 'dólares',
  'chamba': 'trabajo',
  'chambear': 'trabajar',
  'jato': 'casa',
  'jama': 'comida',
  'profe': 'profesor',
  'q': 'que',
  'k': 'que',
  'xq': 'porque',
  'pq': 'porque',
  'tmb': 'también',
  'tb': 'también',
  'dsp': 'después',
  'dps': 'después',
  'hrs': 'horas',
  'hr': 'hora',
  'mñn': 'mañana',
  'mñna': 'mañana',
  'mnn': 'mañana',
  'pa': 'para',
  "pa'": 'para',
  'pal': 'para el',
  'finde': 'fin de semana',
};

final RegExp _palabra = RegExp(r"[A-Za-zÁÉÍÓÚÜÑáéíóúüñ']+");

String _jerga(String s) {
  // "la chamba" → "el trabajo", "de la chamba" → "del trabajo".
  var r = s.replaceAllMapped(
    RegExp(r'\b(?:(de|a)\s+)?la\s+chamba\b', caseSensitive: false),
    (m) => switch (m[1]?.toLowerCase()) {
      'de' => 'del trabajo',
      'a' => 'al trabajo',
      _ => 'el trabajo',
    },
  );
  r = r.replaceAllMapped(_palabra, (m) {
    final w = m.group(0)!;
    final rep = _jergaPalabras[w.toLowerCase()];
    // "con Lucas", "Lucas y Adrián": la persona, no la plata.
    if (w.toLowerCase() == 'lucas' && _lucasPersona.hasMatch(m.input.substring(0, m.start))) return w;
    return rep ?? w;
  });
  // "la U" (la universidad) solo con artículo, para no tocar otras "u".
  r = r.replaceAllMapped(
    RegExp(r'\b(la|a la|de la|en la)\s+[uU]\b(?![\wáéíóúñÑ])'),
    (m) => '${m.group(1)} universidad',
  );
  return r;
}

// ── Números en palabras ────────────────────────────────────────────────────

const Map<String, int> _unidades = {
  'cero': 0,
  'uno': 1,
  'dos': 2,
  'tres': 3,
  'cuatro': 4,
  'cinco': 5,
  'seis': 6,
  'siete': 7,
  'ocho': 8,
  'nueve': 9,
  'diez': 10,
  'once': 11,
  'doce': 12,
  'trece': 13,
  'catorce': 14,
  'quince': 15,
  'dieciseis': 16,
  'diecisiete': 17,
  'dieciocho': 18,
  'diecinueve': 19,
  'veinte': 20,
  'veintiuno': 21,
  'veintiun': 21,
  'veintidos': 22,
  'veintitres': 23,
  'veinticuatro': 24,
  'veinticinco': 25,
  'veintiseis': 26,
  'veintisiete': 27,
  'veintiocho': 28,
  'veintinueve': 29,
};

const Map<String, int> _decenas = {
  'treinta': 30,
  'cuarenta': 40,
  'cincuenta': 50,
  'sesenta': 60,
  'setenta': 70,
  'ochenta': 80,
  'noventa': 90,
};

const Map<String, int> _centenas = {
  'cien': 100,
  'ciento': 100,
  'doscientos': 200,
  'trescientos': 300,
  'cuatrocientos': 400,
  'quinientos': 500,
  'seiscientos': 600,
  'setecientos': 700,
  'ochocientos': 800,
  'novecientos': 900,
};

String _sinTildes(String s) => s
    .toLowerCase()
    .replaceAll('á', 'a')
    .replaceAll('é', 'e')
    .replaceAll('í', 'i')
    .replaceAll('ó', 'o')
    .replaceAll('ú', 'u');

class _Tok {
  _Tok(this.texto, this.inicio, this.fin) : norm = _sinTildes(texto);
  final String texto;
  final int inicio;
  final int fin;
  final String norm;
}

/// Lee un número en palabras desde [i]. Devuelve (valor, tokens usados) o
/// null. "treinta y cinco", "ciento veinte", "dos mil quinientos", "mil".
(int, int)? _leerNumero(List<_Tok> t, int i) {
  var total = 0;
  var actual = 0;
  var j = i;
  var algo = false;
  while (j < t.length) {
    final w = t[j].norm;
    if (_centenas.containsKey(w)) {
      actual += _centenas[w]!;
    } else if (_decenas.containsKey(w)) {
      actual += _decenas[w]!;
      // "treinta y cinco"
      if (j + 2 < t.length &&
          t[j + 1].norm == 'y' &&
          (_unidades[t[j + 2].norm] ?? 99) < 10 &&
          (_unidades[t[j + 2].norm] ?? 0) > 0) {
        actual += _unidades[t[j + 2].norm]!;
        j += 2;
      }
    } else if (_unidades.containsKey(w)) {
      // "uno" solo cuenta dentro de un número mayor ("ciento uno").
      if (w == 'uno' && !algo) return null;
      actual += _unidades[w]!;
    } else if (w == 'mil') {
      total += (actual == 0 ? 1 : actual) * 1000;
      actual = 0;
    } else {
      break;
    }
    algo = true;
    j++;
    // Dos unidades seguidas ("dos tres") no forman un número: cortamos.
    if (j < t.length &&
        _unidades.containsKey(t[j].norm) &&
        !_centenas.containsKey(w) &&
        !_decenas.containsKey(w) &&
        w != 'mil') {
      break;
    }
  }
  if (!algo) return null;
  return (total + actual, j - i);
}

final RegExp _tokenRe = RegExp(r'[A-Za-zÁÉÍÓÚÜÑáéíóúüñ]+|\d+(?:[.,:]\d+)?|\S');

/// Tras esto el número cuenta otra cosa: «mil 3 veces», «mil 15 de enero».
const _noEsResto =
    r'mil|veces|cuotas?|meses|mes|semanas?|d[ií]as?|horas?|minutos?|min|am|pm|por ciento|'
    r'de (?:enero|febrero|marzo|abril|mayo|junio|julio|agosto|sep?tiembre|octubre|noviembre|diciembre)';

final _palabraNumero = [
  ..._unidades.keys,
  ..._decenas.keys,
  ..._centenas.keys,
  'dieciséis', 'veintidós', 'veintitrés', 'veintiséis', 'veintiún',
].where((w) => w != 'cero' && w != 'uno').join('|');

final _comaDeMiles = RegExp(r'(?<![\d.,:/])[1-9]\d{0,2}(?:,\d{3})+(?![\d,]\d|\d)');

/// «mil 200», «dos mil 300», «treinta y cinco mil 50»: el dictado mezcla
/// palabra y cifra.
final _milYCifra = RegExp(
  '(?<![\\p{L}\\d.,:/])(?<!\\d )(?:((?:(?:$_palabraNumero) (?:y )?)+))?mil (?=\\d{2,3}(?!\\d))',
  caseSensitive: false,
  unicode: true,
);

final _miles = RegExp(
  '(?<![\\p{L}\\d.,:/])(\\d{1,3}) mil(?: (\\d{2,3}(?:[.,]\\d{1,2})?)(?![\\d.,:]\\d|\\d|%| (?:$_noEsResto)(?!\\p{L}))| ((?:cien(?:to)?|\\p{L}+cientos|quinientos)(?: \\p{L}+(?: y \\p{L}+)?)?)(?!\\p{L}))?(?!\\p{L})',
  caseSensitive: false,
  unicode: true,
);

/// «10 mil», «2 mil 500», «3 mil quinientos» → 10000, 2500, 3500. Con dígitos
/// delante, "mil" solo valía mil: «gasté 2 mil» se anotaba como S/ 1000.
String milesDichos(String dicho) {
  final s = dicho.replaceAllMapped(_milYCifra, (m) {
    final w = m[1]?.trim();
    if (w == null) return '1 mil ';
    // «el quince mil 200»: el 15 es el día.
    if (RegExp(r'(?:^|\s)(?:el|d[ií]a|las?)\s$', caseSensitive: false)
        .hasMatch(dicho.substring(0, m.start))) {
      return '$w, 1 mil ';
    }
    final n = int.tryParse(_numerosEnPalabras(w));
    return n == null || n > 999 ? m[0]! : '$n mil ';
  });
  // «1,200»: la coma es de miles, no separa dos cosas.
  return _juntarMiles(
    s.replaceAllMapped(_comaDeMiles, (m) => m[0]!.replaceAll(',', '')),
  );
}

String _juntarMiles(String s) => s.replaceAllMapped(_miles, (m) {
  final cifras = (m[2] ?? '').split(RegExp('[.,]'));
  var resto = int.tryParse(cifras.first) ?? 0;
  var cola = cifras.length > 1 ? '.${cifras[1]}' : '';
  if (m[3] != null) {
    final x = _numerosEnPalabras(m[3]!);
    final d = RegExp(r'^\d+').firstMatch(x);
    resto = int.tryParse(d?[0] ?? '') ?? 0;
    cola = d == null ? ' ${m[3]}' : x.substring(d.end);
  }
  return '${int.parse(m[1]!) * 1000 + resto}$cola';
});

/// Pasa números escritos en palabras a dígitos y arma horas habladas:
/// "a las cinco y media" → "a las 5:30", "a las ocho menos cuarto" →
/// "a las 7:45", "a la una" → "a la 1", "gasté veinte" → "gasté 20".
String numerosEnPalabras(String s) => _numerosEnPalabras(milesDichos(s));

String _numerosEnPalabras(String s) {
  final toks = [
    for (final m in _tokenRe.allMatches(s)) _Tok(m.group(0)!, m.start, m.end),
  ];
  final out = StringBuffer();
  var cursor = 0;
  var i = 0;
  while (i < toks.length) {
    final t = toks[i];
    // "la una" (hora) → "la 1".
    if (t.norm == 'una' && i > 0 && toks[i - 1].norm == 'la') {
      out.write(s.substring(cursor, t.inicio));
      out.write('1');
      cursor = t.fin;
      i++;
      i = _horaHablada(s, toks, i, 1, out, (c) => cursor = c) ?? i;
      continue;
    }
    final n = _leerNumero(toks, i);
    if (n == null) {
      i++;
      continue;
    }
    final (valor, usados) = n;
    out.write(s.substring(cursor, t.inicio));
    out.write('$valor');
    cursor = toks[i + usados - 1].fin;
    i += usados;
    if (valor >= 1 && valor <= 12 && i - usados > 0) {
      final prev = toks[i - usados - 1].norm;
      if (prev == 'las' || prev == 'la') {
        i = _horaHablada(s, toks, i, valor, out, (c) => cursor = c) ?? i;
      }
    }
  }
  out.write(s.substring(cursor));
  return out.toString();
}

/// Tras una hora en dígitos ya escrita en [out], absorbe "y media", "y
/// cuarto", "menos cuarto", "y diez"... Devuelve el nuevo índice o null.
int? _horaHablada(
  String s,
  List<_Tok> t,
  int i,
  int hora,
  StringBuffer out,
  void Function(int) mover,
) {
  if (i + 1 >= t.length) return null;
  final a = t[i].norm;
  final b = t[i + 1].norm;
  int? minutos;
  var usados = 2;
  var restar = false;
  if (a == 'y' && b == 'media') {
    minutos = 30;
  } else if (a == 'y' && b == 'cuarto') {
    minutos = 15;
  } else if (a == 'menos' && b == 'cuarto') {
    minutos = 45;
    restar = true;
  } else if (a == 'y') {
    final n = _leerNumero(t, i + 1);
    if (n != null && n.$1 > 0 && n.$1 < 60) {
      minutos = n.$1;
      usados = 1 + n.$2;
    } else if (RegExp(r'^\d{1,2}$').hasMatch(t[i + 1].texto)) {
      final v = int.parse(t[i + 1].texto);
      if (v > 0 && v < 60) minutos = v;
    }
  }
  if (minutos == null) return null;
  // Reescribe la hora ya emitida: quita los dígitos del final de [out].
  final ya = out.toString();
  final sinHora = ya.substring(0, ya.length - '$hora'.length);
  out
    ..clear()
    ..write(sinHora);
  final h = restar ? (hora == 1 ? 12 : hora - 1) : hora;
  out.write('$h:${minutos.toString().padLeft(2, '0')}');
  mover(t[i + usados - 1].fin);
  return i + usados;
}
