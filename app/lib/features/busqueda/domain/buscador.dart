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

class Encontrado {
  const Encontrado(this.item, this.puntaje, {this.repeticiones = 1});
  final ItemBusqueda item;
  final double puntaje;

  /// Cuántas copias tiene (eventos que se repiten); 1 si es único.
  final int repeticiones;
}

class ResultadoBusqueda {
  const ResultadoBusqueda(this.consulta, this.resultados, {this.quisisteDecir});
  final ConsultaBusqueda consulta;
  final List<Encontrado> resultados;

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
    final pegues = <Map<String, double>>[];
    for (var i = 0; i < c.palabras.length; i++) {
      final q = c.palabras[i];
      final ultima = i == c.palabras.length - 1;
      final m = <String, double>{};
      for (final w in _vocab) {
        final p = _pega(q, w, ultima: ultima);
        if (p > 0) m[w] = p;
      }
      pegues.add(m);
    }

    final porSerie = <String, List<(_Fila, double)>>{};
    final sueltos = <(_Fila, double)>[];
    for (final f in _filas) {
      if (!_pasaFiltros(f.item, c, soloTipos, ahora)) continue;
      final rel = _relevancia(f, pegues);
      if (rel <= 0) continue;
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

    return ResultadoBusqueda(
      c,
      res,
      quisisteDecir: res.isEmpty ? _sugerir(c, pegues) : null,
    );
  }

  /// Promedio de lo que pega cada palabra (el título vale más que el
  /// resto). 0 si alguna palabra no aparece: todas tienen que estar.
  double _relevancia(_Fila f, List<Map<String, double>> pegues) {
    if (pegues.isEmpty) return 1;
    var suma = 0.0;
    for (final m in pegues) {
      var mejor = 0.0;
      for (final w in f.titulo) {
        final p = m[w];
        if (p != null && p > mejor) mejor = p;
      }
      if (mejor < 1) {
        for (final w in f.extras) {
          final p = m[w];
          if (p != null && p * 0.7 > mejor) mejor = p * 0.7;
        }
      }
      if (mejor == 0) return 0;
      suma += mejor;
    }
    return suma / pegues.length;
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
double _pega(String q, String w, {required bool ultima}) {
  if (q == w) return 1;
  if (q.length >= 4 && w.length >= 4 && (w.startsWith(q) || q.startsWith(w))) {
    return 0.9;
  }
  if (ultima && q.length >= 3 && w.startsWith(q)) return 0.8;
  if (q.length < 3 || w.length < 3) return 0;
  final largo = math.max(q.length, w.length);
  final tope = largo <= 5 ? 1 : 2;
  if ((q.length - w.length).abs() > tope) return 0;
  final d = distanciaEdicion(q, w);
  if (d > tope) return 0;
  return d == 1 ? 0.85 : 0.7;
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
