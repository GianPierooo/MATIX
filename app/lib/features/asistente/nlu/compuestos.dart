/// Paso 2 del asistente sin IA: separa un pedido compuesto en pedidos
/// sueltos. "agéndame dentista el lunes a las 10 y recuérdame llevar las
/// placas" → ["agéndame dentista el lunes a las 10", "recuérdame llevar las
/// placas"].
///
/// Solo corta en "y", "además", "también", "luego", "después" o ";" cuando
/// lo que sigue EMPIEZA con un verbo de acción (imperativo o pasado de
/// registro). Así no rompe "pan con palta y café" ni "pasé 100 del banco a
/// yape y ...cosa sin verbo". El chat además confirma que cada parte se
/// entienda sola antes de usar el corte.
List<String> separarCompuesto(String frase) {
  final partes = <String>[];
  var resto = frase.trim();
  while (true) {
    final m = _corte.firstMatch(resto);
    if (m == null) break;
    final izq = resto.substring(0, m.start).trim();
    final der = resto.substring(m.end).trim();
    if (izq.isEmpty || der.isEmpty) break;
    partes.add(_limpiar(izq));
    resto = der;
  }
  partes.add(_limpiar(resto));
  return partes.where((p) => p.isNotEmpty).toList();
}

String _limpiar(String s) =>
    s.replaceAll(RegExp(r'^[,;.\s]+|[,;\s]+$'), '').trim();

/// Verbos que abren un pedido nuevo (sin tildes y con tildes).
const _verbos = [
  'recu[eé]rdame',
  'recu[eé]rdale',
  'ag[eé]ndame',
  'agenda',
  'ag[eé]ndalo',
  'anota',
  'an[oó]tame',
  'apunta',
  'ap[uú]ntame',
  'crea',
  'cr[eé]ame',
  'agrega',
  'agr[eé]game',
  'pon',
  'ponme',
  'a[nñ]ade',
  'programa',
  'completa',
  'marca',
  'borra',
  'elimina',
  'quita',
  'cancela',
  'mueve',
  'pasa',
  'cambia',
  'restaura',
  'reabre',
  'av[ií]same',
  'gast[eé]',
  'pagu[eé]',
  'compr[eé]',
  'cobr[eé]',
  'yape[eé]',
  'pas[eé]',
  'me\\s+pagaron',
  'me\\s+yapearon',
  'transfer[ií]',
  'com[ií]',
  'almorc[eé]',
  'desayun[eé]',
  'cen[eé]',
  'tom[eé]',
  'pes[oé]',
  'dorm[ií]',
  'entren[eé]',
  'corr[ií]',
  'qu[eé]\\s+tengo',
  'cu[aá]nto',
  'cu[aá]ndo',
];

final RegExp _corte = RegExp(
  r'(?:\s*[,;]?\s+(?:y|e|adem[aá]s|tambi[eé]n|luego|despu[eé]s|y\s+tambi[eé]n|'
  r'y\s+adem[aá]s|y\s+luego|y\s+despu[eé]s)\s+|\s*[;,]\s*)'
  // \\b no sirve tras «é»: Dart solo ve letras ASCII como palabra.
  '(?=(?:${_verbos.join('|')})(?![a-záéíóúñü]))',
  caseSensitive: false,
);
