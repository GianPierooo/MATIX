/// Compara lo que debía decir con lo que el teléfono le entendió. PURO.
///
/// NO califica la pronunciación: solo dice qué palabras reconoció el teléfono.
library;

import 'dart:math' as math;

class PalabraDicha {
  const PalabraDicha(this.texto, this.bien);

  /// Como está escrita en la frase, con su signo.
  final String texto;
  final bool bien;
}

class Comparacion {
  const Comparacion(this.palabras);
  final List<PalabraDicha> palabras;
  int get bien => palabras.where((p) => p.bien).length;
  int get total => palabras.length;
  double get parte => total == 0 ? 0 : bien / total;
  bool get completa => total > 0 && bien == total;
}

const _expande = {
  "i'm": 'i am',
  "can't": 'can not',
  'cannot': 'can not',
  "won't": 'will not',
  "let's": 'let us',
  'gonna': 'going to',
  'wanna': 'want to',
  'gotta': 'got to',
  'wifi': 'wi fi',
  'okay': 'ok',
  'colour': 'color',
  'favourite': 'favorite',
  '1': 'one',
  '2': 'two',
  '3': 'three',
  '4': 'four',
  '5': 'five',
  '6': 'six',
  '7': 'seven',
  '8': 'eight',
  '9': 'nine',
  '10': 'ten',
};

/// Una palabra escrita → las que se comparan ("I'm" = "I am"). El 's se
/// deja como "s": puede ser is, has o posesivo.
List<String> _partes(String cruda) {
  var p = cruda
      .toLowerCase()
      .replaceAll(RegExp('[’`´]'), "'")
      .replaceAll(RegExp(r"^[^a-z0-9']+|[^a-z0-9']+$"), '');
  p = p.replaceAll(RegExp(r':00$'), '');
  if (p.isEmpty || p == "'") return const [];
  final fija = _expande[p];
  if (fija != null) return fija.split(' ');
  if (p.endsWith("n't")) return [p.substring(0, p.length - 3), 'not'];
  for (final (fin, larga) in const [
    ("'re", 'are'),
    ("'ve", 'have'),
    ("'ll", 'will'),
    ("'d", 'd'),
    ("'s", 's'),
  ]) {
    if (p.endsWith(fin) && p.length > fin.length) {
      return [p.substring(0, p.length - fin.length), larga];
    }
  }
  return p.split(RegExp(r"[^a-z0-9']+")).where((x) => x.isNotEmpty).toList();
}

bool _igual(String a, String b) =>
    a == b ||
    (a == 's' && (b == 'is' || b == 'has')) ||
    (b == 's' && (a == 'is' || a == 'has')) ||
    (a == 'd' && (b == 'would' || b == 'had')) ||
    (b == 'd' && (a == 'would' || a == 'had'));

/// Marca cada palabra de [esperado] que aparece, en orden, en [oido].
Comparacion comparar(String esperado, String oido) {
  final crudas = esperado
      .split(RegExp(r'\s+'))
      .where((w) => _partes(w).isNotEmpty)
      .toList();
  final a = <String>[], duenia = <int>[];
  for (final (i, w) in crudas.indexed) {
    for (final p in _partes(w)) {
      a.add(p);
      duenia.add(i);
    }
  }
  final b = [for (final w in oido.split(RegExp(r'\s+'))) ..._partes(w)];

  // La subsecuencia común más larga.
  final t = List.generate(a.length + 1, (_) => List.filled(b.length + 1, 0));
  for (var i = a.length - 1; i >= 0; i--) {
    for (var j = b.length - 1; j >= 0; j--) {
      t[i][j] = _igual(a[i], b[j])
          ? t[i + 1][j + 1] + 1
          : math.max(t[i + 1][j], t[i][j + 1]);
    }
  }
  final faltan = <int>{};
  var i = 0, j = 0;
  while (i < a.length) {
    if (j < b.length && _igual(a[i], b[j]) && t[i][j] == t[i + 1][j + 1] + 1) {
      i++;
      j++;
    } else if (j < b.length && t[i][j + 1] >= t[i + 1][j]) {
      j++;
    } else {
      faltan.add(duenia[i]);
      i++;
    }
  }
  return Comparacion([
    for (final (k, w) in crudas.indexed) PalabraDicha(w, !faltan.contains(k)),
  ]);
}

/// De las versiones del reconocedor, la que más se parece a la frase.
String mejorVersion(String esperado, List<String> versiones) {
  var mejor = versiones.isEmpty ? '' : versiones.first;
  var parte = comparar(esperado, mejor).parte;
  for (final v in versiones.skip(1)) {
    final p = comparar(esperado, v).parte;
    if (p > parte) {
      mejor = v;
      parte = p;
    }
  }
  return mejor;
}
