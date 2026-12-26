/// El buscador de la búsqueda global: palabras en cualquier orden, sin
/// tildes ni artículos, singular o plural, con un error de tecleo; filtros
/// dichos normal (ver `consulta_busqueda.dart`); orden por relevancia y por
/// cercanía de fecha (lo pendiente y lo próximo primero); los eventos que
/// se repiten salen una sola vez, con su próxima fecha. Puro y sin IA.
///
/// [IndiceBusqueda] prepara las palabras de cada item una sola vez; cada
/// búsqueda compara la consulta contra el vocabulario (no contra cada
/// item), así con miles de cosas sigue siendo inmediato.
library;

import 'dart:math' as math;

import '../../asistente/nlu/difuso.dart' show distanciaEdicion;
import 'consulta_busqueda.dart';
import 'item_busqueda.dart';
import 'sinonimos.dart';

class Encontrado {
  const Encontrado(this.item, this.puntaje, {this.repeticiones = 1});
  final ItemBusqueda item;
  final double puntaje;

  /// Cuántas copias tiene (eventos que se repiten); 1 si es único.
  final int repeticiones;
}

class ResultadoBusqueda {
  const ResultadoBusqueda(
    this.consulta,
    this.resultados, {
    this.quisisteDecir,
    this.total,
  });
  final ConsultaBusqueda consulta;
  final List<Encontrado> resultados;

  /// Suma de los gastos encontrados, cuando se buscan gastos o se pregunta
  /// "¿cuánto gasté…?". null si no aplica.
  final double? total;

  /// Si no hubo nada y una palabra se parece a algo que sí existe.
  final String? quisisteDecir;
}

class _Fila {
  _Fila(this.item, this.titulo, this.extras, this.serie);
  final ItemBusqueda item;
  final List<String> titulo;
  final List<String> extras;

  /// Clave de la serie (eventos con el mismo título).
  final String? serie;
}

class IndiceBusqueda {
  IndiceBusqueda(Iterable<ItemBusqueda> items) {
    for (final it in items) {
      final t = raices(it.titulo);
      final e = [for (final x in it.extras) ...raices(x)];
      _filas.add(
        _Fila(it, t, e, it.tipo == TipoBusqueda.evento ? t.join(' ') : null),
      );
      _vocab.addAll(t);
      _vocab.addAll(e);
      // Para "¿Quisiste decir…?": la palabra como se ve, no su raíz.
      for (final w in _palabrasVisibles(it.titulo)) {
        _visible.putIfAbsent(raiz(w), () => w);
      }
    }
  }

  final _filas = <_Fila>[];
  final _vocab = <String>{};
  final _visible = <String, String>{};

  int get tamano => _filas.length;

  /// [soloTipos]: los filtros tocables (vacío = todos).
  ResultadoBusqueda buscar(
    String texto,
    DateTime ahora, {
    Set<TipoBusqueda> soloTipos = const {},
  }) {
    final c = leerConsulta(texto, ahora);
    if (c.vacia) return ResultadoBusqueda(c, const []);

    // Cuánto pega cada palabra de la consulta con cada palabra conocida.
    // Lo que pega solo por sinónimo queda aparte: va después de lo exacto.
    final pegues = <Map<String, double>>[];
    final porSinonimo = <Set<String>>[];
    for (var i = 0; i < c.palabras.length; i++) {
      final q = c.palabras[i];
      final ultima = i == c.palabras.length - 1;
      final m = <String, double>{};
      for (final w in _vocab) {
        final p = _pega(q, w, ultima: ultima);
        if (p > 0) m[w] = p;
      }
      final sin = <String>{};
      for (final s in sinonimosDe[q] ?? const <String>{}) {
        if (_vocab.contains(s) && !m.containsKey(s)) {
          m[s] = _pegueSinonimo;
          sin.add(s);
        }
      }
      pegues.add(m);
      porSinonimo.add(sin);
    }

    final porSerie = <String, List<(_Fila, double)>>{};
    final sueltos = <(_Fila, double)>[];
    for (final f in _filas) {
      if (!_pasaFiltros(f.item, c, soloTipos, ahora)) continue;
      final (r0, sinonimo) = _relevancia(f, pegues, porSinonimo);
      if (r0 <= 0) continue;
      final rel = sinonimo ? r0 - _castigoSinonimo : r0;
      if (f.serie != null && f.serie!.isNotEmpty) {
        (porSerie[f.serie!] ??= []).add((f, rel));
      } else {
        sueltos.add((f, rel));
      }
    }

    final res =
        <Encontrado>[
          for (final (f, rel) in sueltos)
            Encontrado(f.item, rel * 100 + _tiempo(f.item, ahora)),
          for (final copias in porSerie.values) _representante(copias, ahora),
        ]..sort((a, b) {
          final p = b.puntaje.compareTo(a.puntaje);
          if (p != 0) return p;
          return a.item.titulo.compareTo(b.item.titulo);
        });

    final sumar = c.pideTotal || c.soloGastos == true;
    return ResultadoBusqueda(
      c,
      res,
      quisisteDecir: res.isEmpty ? _sugerir(c, pegues) : null,
      total: sumar
          ? res.fold<double>(
              0,
              (t, e) =>
                  e.item.tipo == TipoBusqueda.movimiento && !e.item.ingreso
                  ? t + (e.item.monto ?? 0)
                  : t,
            )
          : null,
    );
  }

  /// Promedio de lo que pega cada palabra (el título vale más que el
  /// resto). 0 si alguna palabra no aparece: todas tienen que estar.
  /// Con el promedio va si alguna palabra solo entró por sinónimo.
  (double, bool) _relevancia(
    _Fila f,
    List<Map<String, double>> pegues,
    List<Set<String>> porSinonimo,
  ) {
    if (pegues.isEmpty) return (1, false);
    var suma = 0.0;
    var sinonimo = false;
    for (var i = 0; i < pegues.length; i++) {
      final m = pegues[i];
      var mejor = 0.0;
      String? cual;
      for (final w in f.titulo) {
        final p = m[w];
        if (p != null && p > mejor) {
          mejor = p;
          cual = w;
        }
      }
      if (mejor < 1) {
        for (final w in f.extras) {
          final p = m[w];
          // En notas y etiquetas un error de tecleo solo cuenta en palabras
          // largas ("luz" no es "Luis").
          if (p == _pegueTecleo && w.length < 5) continue;
          if (p != null && p * 0.7 > mejor) {
            mejor = p * 0.7;
            cual = w;
          }
        }
      }
      if (mejor == 0) return (0, false);
      if (porSinonimo[i].contains(cual)) sinonimo = true;
      suma += mejor;
    }
    return (suma / pegues.length, sinonimo);
  }

  /// La copia que se muestra de un evento repetido: la próxima; si todas
  /// pasaron, la última.
  Encontrado _representante(List<(_Fila, double)> copias, DateTime ahora) {
    (_Fila, double)? proxima;
    (_Fila, double)? ultima;
    for (final c in copias) {
      final f = c.$1.item.fecha;
      if (f == null) continue;
      if (!f.isBefore(ahora)) {
        if (proxima == null || f.isBefore(proxima.$1.item.fecha!)) proxima = c;
      } else if (ultima == null || f.isAfter(ultima.$1.item.fecha!)) {
        ultima = c;
      }
    }
    final elegida = proxima ?? ultima ?? copias.first;
    return Encontrado(
      elegida.$1.item,
      elegida.$2 * 100 + _tiempo(elegida.$1.item, ahora),
      repeticiones: copias.length,
    );
  }

  String? _sugerir(ConsultaBusqueda c, List<Map<String, double>> pegues) {
    if (c.palabras.isEmpty) return null;
    var frase = c.normalizada;
    var cambio = false;
    for (var i = 0; i < c.palabras.length; i++) {
      if (pegues[i].isNotEmpty) continue;
      final q = c.palabras[i];
      String? mejor;
      var dist = 3;
      var dLargo = 99;
      for (final w in _visible.keys) {
        final dl = (w.length - q.length).abs();
        if (dl >= dist) continue;
        final d = distanciaEdicion(q, w);
        // A igual distancia, la de largo más parecido ("avnaa" → avena,
        // no ana).
        if (d < dist || (d == dist && dl < dLargo)) {
          dist = d;
          dLargo = dl;
          mejor = w;
        }
      }
      if (mejor == null || dist > q.length / 1.5) return null;
      frase = frase.replaceAll(
        RegExp('\\b${RegExp.escape(c.originales[i])}\\b'),
        _visible[mejor]!,
      );
      cambio = true;
    }
    return cambio ? frase : null;
  }
}

/// Lo que pega una palabra de la consulta [q] con una conocida [w], ambas
/// en raíz: igual (1), una empieza con la otra (0,9; o 0,8 si es la última
/// palabra que se está escribiendo) o un error de tecleo (0,85 o 0,7).
/// Mismos topes que `similitud` del asistente: distancia 1 hasta 5 letras
/// y 2 desde 6.
/// Lo que pega un sinónimo, y lo que se le resta al puntaje para que todo
/// lo encontrado por sinónimo quede debajo de lo exacto.
const _pegueSinonimo = 0.75;
const _castigoSinonimo = 3.0;
const _pegueTecleo = 0.85;

double _pega(String q, String w, {required bool ultima}) {
  if (q == w) return 1;
  // Lo escrito es el comienzo de la palabra ("zapat" → zapatillas).
  if (q.length >= 4 && w.startsWith(q)) return 0.9;
  if (ultima && q.length >= 3 && w.startsWith(q)) return 0.8;
  // La palabra guardada es el comienzo de lo escrito ("cumpleaños" →
  // cumple): pega, pero menos que lo exacto.
  if (w.length >= 4 && q.startsWith(w)) return 0.7;
  if (q.length < 3 || w.length < 3) return 0;
  // Un solo error de tecleo: una letra de más, de menos, cambiada, o dos
  // vecinas al revés ("regalso" → regalos).
  if ((q.length - w.length).abs() > 1) return 0;
  if (distanciaEdicion(q, w) == 1 || _vecinasAlReves(q, w)) return _pegueTecleo;
  return 0;
}

/// true si [a] y [b] solo difieren en dos letras vecinas intercambiadas.
bool _vecinasAlReves(String a, String b) {
  if (a.length != b.length) return false;
  var i = 0;
  while (i < a.length && a[i] == b[i]) {
    i++;
  }
  if (i >= a.length - 1) return false;
  return a[i] == b[i + 1] &&
      a[i + 1] == b[i] &&
      a.substring(i + 2) == b.substring(i + 2);
}

bool _pasaFiltros(
  ItemBusqueda it,
  ConsultaBusqueda c,
  Set<TipoBusqueda> soloTipos,
  DateTime ahora,
) {
  if (soloTipos.isNotEmpty && !soloTipos.contains(it.tipo)) return false;
  if (c.tipos.isNotEmpty && !c.tipos.contains(it.tipo)) return false;
  if (c.soloGastos != null && it.tipo == TipoBusqueda.movimiento) {
    if (it.ingreso == c.soloGastos) return false;
  }
  switch (c.estado) {
    case EstadoFiltro.todos:
      break;
    case EstadoFiltro.pendientes:
      if (it.hecho) return false;
    case EstadoFiltro.hechas:
      if (!it.hecho) return false;
    case EstadoFiltro.vencidas:
      if (it.hecho || it.fecha == null || !it.fecha!.isBefore(ahora)) {
        return false;
      }
  }
  if (c.desde != null) {
    final f = it.fecha;
    if (f == null || f.isBefore(c.desde!) || !f.isBefore(c.hasta!)) {
      return false;
    }
  }
  if (c.montoMin != null || c.montoMax != null) {
    final m = it.monto;
    if (m == null) return false;
    if (c.montoMin != null && m <= c.montoMin!) return false;
    if (c.montoMax != null && m >= c.montoMax!) return false;
  }
  return true;
}

/// Lo pendiente y lo próximo primero; lo hecho al final; del historial
/// (gastos, comidas, entrenos, eventos pasados) lo más reciente.
double _tiempo(ItemBusqueda it, DateTime ahora) {
  if (it.hecho) return 0;
  final f = it.fecha;
  if (f == null) return 12;
  final dias = f.difference(ahora).inMinutes / 1440;
  if (dias < 0) {
    if (it.tipo == TipoBusqueda.tarea) return 30; // atrasada: no se esconde
    return 10 - math.min(-dias, 30) / 3;
  }
  return dias <= 7 ? 30 - dias * 2 : 15;
}

/// Palabras del título como se ven (sin tildes ni artículos), para sugerir.
Iterable<String> _palabrasVisibles(String titulo) => palabrasNormales(titulo);
