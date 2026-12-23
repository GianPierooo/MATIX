import '../../../core/comandos/fechas_es.dart';
import 'alimento.dart';

/// Búsqueda tolerante en el catálogo (en el teléfono, sin IA): ignora tildes
/// y mayúsculas, mira sinónimos (cebiche/ceviche, palta/aguacate) y aguanta
/// un error de tipeo por palabra.

String normalizar(String s) => normFecha(
  s,
).replaceAll(RegExp(r'[^a-z0-9 ]'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();

/// Distancia de Levenshtein acotada (corta si pasa de [max]).
int _distancia(String a, String b, int max) {
  if ((a.length - b.length).abs() > max) return max + 1;
  var prev = List<int>.generate(b.length + 1, (i) => i);
  for (var i = 1; i <= a.length; i++) {
    final cur = List<int>.filled(b.length + 1, 0);
    cur[0] = i;
    var minFila = cur[0];
    for (var j = 1; j <= b.length; j++) {
      final costo = a[i - 1] == b[j - 1] ? 0 : 1;
      cur[j] = [
        prev[j] + 1,
        cur[j - 1] + 1,
        prev[j - 1] + costo,
      ].reduce((x, y) => x < y ? x : y);
      if (cur[j] < minFila) minFila = cur[j];
    }
    if (minFila > max) return max + 1;
    prev = cur;
  }
  return prev[b.length];
}

/// ¿La palabra buscada calza con alguna palabra del texto? Por prefijo, o con
/// 1 error si la palabra tiene 4+ letras (2 errores si tiene 7+).
bool _calzaPalabra(String q, List<String> palabras) {
  final max = q.length >= 7 ? 2 : (q.length >= 4 ? 1 : 0);
  for (final p in palabras) {
    if (p.startsWith(q)) return true;
    if (max > 0) {
      final corte = p.length > q.length ? p.substring(0, q.length) : p;
      final d = _distancia(q, corte, max);
      // Con dos letras cambiadas, al menos la primera debe ser la misma
      // («lenteja» no es «entera»).
      if (d <= 1 || d <= max && p[0] == q[0]) return true;
    }
  }
  return false;
}

/// ¿Se puede dar por hecho que [consulta] es [a]? Pide palabras enteras (o
/// con una letra cambiada): al buscar, «agua» puede mostrar «aguacate», pero
/// al registrar no se puede anotar palta por agua.
bool esElAlimento(Alimento a, String consulta) {
  String raiz(String p) =>
      p.length > 3 && p.endsWith('s') ? p.substring(0, p.length - 1) : p;
  final terminos = normalizar(consulta).split(' ').map(raiz);
  return [a.nombre, ...a.sinonimos].any((t) {
    final palabras = normalizar(t).split(' ').map(raiz).toList();
    return terminos.every(
      (q) => palabras.any(
        (p) =>
            p == q ||
            q.length >= 4 && p.length >= 4 && _distancia(q, p, 1) <= 1 ||
            // «panes» → «pan», «pollito» no.
            q == '${p}e',
      ),
    );
  });
}

/// Puntaje de un alimento para la consulta (0 = no calza). Más alto, mejor.
double puntajeBusqueda(Alimento a, String consulta) {
  final q = normalizar(consulta);
  if (q.isEmpty) return 0;
  final terminos = q.split(' ');
  final nombre = normalizar(a.nombre);
  final textos = [nombre, ...a.sinonimos.map(normalizar)];
  double mejor = 0;
  for (final t in textos) {
    final palabras = t.split(' ');
    if (!terminos.every((w) => _calzaPalabra(w, palabras))) continue;
    var p = 1.0;
    if (t == q) {
      p = 4;
    } else if (t.startsWith(q)) {
      p = 3;
    } else if (t.contains(q)) {
      p = 2;
    }
    if (identical(t, nombre)) p += 0.5;
    if (p > mejor) mejor = p;
  }
  if (mejor > 0 && a.favorito) mejor += 0.25;
  return mejor;
}

/// Filtra y ordena el catálogo para la consulta. Empates: el nombre más
/// corto primero ("Arroz blanco cocido" antes que "Arroz chaufa de pollo"
/// si ambos calzan igual).
List<Alimento> buscarAlimentos(
  List<Alimento> catalogo,
  String consulta, {
  int limite = 30,
}) {
  final conPuntaje = <(Alimento, double)>[];
  for (final a in catalogo) {
    final p = puntajeBusqueda(a, consulta);
    if (p > 0) conPuntaje.add((a, p));
  }
  conPuntaje.sort((x, y) {
    final c = y.$2.compareTo(x.$2);
    return c != 0 ? c : x.$1.nombre.length.compareTo(y.$1.nombre.length);
  });
  return conPuntaje.take(limite).map((e) => e.$1).toList();
}
