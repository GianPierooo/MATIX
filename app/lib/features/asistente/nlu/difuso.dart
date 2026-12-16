/// Búsqueda difusa por título (docs/Asistente_Sin_IA.md §4.5): encuentra
/// "llamar al dentista" aunque digan "dentsta" o "el dentista". Pura.
///
/// Compara palabra por palabra (sin tildes ni palabras vacías): una palabra
/// de la consulta "pega" con una del título si es igual, si una empieza con
/// la otra (≥4 letras) o si difieren en pocas letras (distancia de edición
/// ≤1 hasta 5 letras, ≤2 desde 6). El puntaje es la fracción de palabras de
/// la consulta que pegaron.
double similitud(String consulta, String titulo) {
  final q = palabrasClave(consulta);
  if (q.isEmpty) return 0;
  final t = palabrasClave(titulo);
  if (t.isEmpty) return 0;
  var pegan = 0.0;
  for (final p in q) {
    var mejor = 0.0;
    for (final w in t) {
      final s = _pegan(p, w);
      if (s > mejor) mejor = s;
      if (mejor == 1) break;
    }
    pegan += mejor;
  }
  return pegan / q.length;
}

/// Los [items] cuyo título se parece a [consulta] con al menos [umbral],
/// del más parecido al menos.
List<T> buscarDifuso<T>(
  Iterable<T> items,
  String consulta,
  String Function(T) titulo, {
  double umbral = 0.6,
}) {
  final puntuados = [
    for (final it in items) (it, similitud(consulta, titulo(it))),
  ].where((x) => x.$2 >= umbral).toList()..sort((a, b) => b.$2.compareTo(a.$2));
  return [for (final x in puntuados) x.$1];
}

double _pegan(String a, String b) {
  if (a == b) return 1;
  if (a.length >= 4 && b.length >= 4 && (a.startsWith(b) || b.startsWith(a))) {
    return 0.9;
  }
  final largo = a.length > b.length ? a.length : b.length;
  final tope = largo <= 5 ? 1 : 2;
  if ((a.length - b.length).abs() > tope) return 0;
  final d = distanciaEdicion(a, b);
  if (d <= tope) return d == 1 ? 0.85 : 0.7;
  return 0;
}

/// Levenshtein clásico.
int distanciaEdicion(String a, String b) {
  if (a == b) return 0;
  if (a.isEmpty) return b.length;
  if (b.isEmpty) return a.length;
  var prev = List<int>.generate(b.length + 1, (i) => i);
  for (var i = 1; i <= a.length; i++) {
    final cur = List<int>.filled(b.length + 1, 0)..[0] = i;
    for (var j = 1; j <= b.length; j++) {
      final costo = a[i - 1] == b[j - 1] ? 0 : 1;
      final del = prev[j] + 1;
      final ins = cur[j - 1] + 1;
      final sus = prev[j - 1] + costo;
      cur[j] = del < ins ? (del < sus ? del : sus) : (ins < sus ? ins : sus);
    }
    prev = cur;
  }
  return prev[b.length];
}

const _vacias = {
  'el',
  'la',
  'los',
  'las',
  'un',
  'una',
  'de',
  'del',
  'al',
  'a',
  'en',
  'con',
  'por',
  'para',
  'y',
  'o',
  'que',
  'lo',
  'mi',
  'mis',
  'tu',
  'su',
  'se',
  'me',
  'tarea',
  'evento',
};

/// Palabras que cuentan: minúsculas, sin tildes, sin signos ni vacías.
List<String> palabrasClave(String s) {
  final n = s
      .toLowerCase()
      .replaceAll('á', 'a')
      .replaceAll('é', 'e')
      .replaceAll('í', 'i')
      .replaceAll('ó', 'o')
      .replaceAll(RegExp(r'[úü]'), 'u')
      .replaceAll(RegExp(r'[^a-zñ0-9\s]'), ' ');
  return n
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty && !_vacias.contains(w))
      .toList();
}
