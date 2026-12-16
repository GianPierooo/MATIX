/// Resumen del domingo (bloque 3 de Plata). Puro.
///
/// El domingo (y el lunes, por si no lo viste) Plata cuenta cómo te fue la
/// semana de lunes a domingo: cuánto gastaste contra tu promedio, los gastos
/// hormiga, cuánto se fue el fin de semana y qué categoría se disparó este
/// mes contra el mismo tramo del mes pasado. Sin IA: solo sumas.
library;

import 'package:flutter/foundation.dart';

import 'cuadre.dart' show etiquetaCuadre;
import 'movimiento.dart';
import 'planificacion.dart' show fechaIso;

/// Un gasto hormiga es uno chiquito (menos de esto) que no es un pago fijo.
const topeHormiga = 15.0;

@immutable
class CategoriaDisparada {
  const CategoriaDisparada(this.categoria, this.ahora, this.antes);
  final String categoria;
  final double ahora;
  final double antes;
}

@immutable
class ResumenSemana {
  const ResumenSemana({
    required this.lunes,
    required this.gastado,
    required this.promedio,
    required this.nHormiga,
    required this.hormiga,
    required this.finde,
    this.disparadas = const [],
  });

  final DateTime lunes;
  DateTime get domingo => lunes.add(const Duration(days: 6));
  final double gastado;

  /// Promedio de las 4 semanas anteriores (0 si no hay historia).
  final double promedio;
  final int nHormiga;
  final double hormiga;

  /// Lo gastado sábado y domingo.
  final double finde;
  final List<CategoriaDisparada> disparadas;

  bool get vacio => gastado == 0;

  /// Una por semana: si la descartas, vuelve la próxima.
  String get clave => 'resumen:${fechaIso(lunes)}';
}

DateTime _d(DateTime f) => DateTime(f.year, f.month, f.day);
int _c(double v) => (v * 100).round();

/// El lunes de la semana a resumir: la que termina hoy si es domingo, la de
/// ayer si es lunes. Otro día no hay resumen (null).
DateTime? lunesDelResumen(DateTime hoy) {
  final h = _d(hoy);
  if (h.weekday == DateTime.sunday) return h.subtract(const Duration(days: 6));
  if (h.weekday == DateTime.monday) return h.subtract(const Duration(days: 7));
  return null;
}

bool _cuenta(Movimiento m) =>
    m.tipo == TipoMovimiento.gasto && !m.etiquetas.contains(etiquetaCuadre);

/// Gastado de [desde] a [hasta] (incluidos).
int _gastado(Iterable<Movimiento> movs, DateTime desde, DateTime hasta) {
  var c = 0;
  for (final m in movs) {
    if (!_cuenta(m)) continue;
    final f = _d(m.fecha);
    if (f.isBefore(desde) || f.isAfter(hasta)) continue;
    c += _c(m.monto);
  }
  return c;
}

/// El resumen de la semana, o null si hoy no toca (ni domingo ni lunes).
ResumenSemana? resumenSemana(Iterable<Movimiento> movimientos, DateTime hoy) {
  final lunes = lunesDelResumen(hoy);
  if (lunes == null) return null;
  final domingo = lunes.add(const Duration(days: 6));
  final sabado = lunes.add(const Duration(days: 5));
  var gastado = 0, finde = 0, hormiga = 0, nHormiga = 0;
  for (final m in movimientos) {
    if (!_cuenta(m)) continue;
    final f = _d(m.fecha);
    if (f.isBefore(lunes) || f.isAfter(domingo)) continue;
    final c = _c(m.monto);
    gastado += c;
    if (!f.isBefore(sabado)) finde += c;
    if (m.monto < topeHormiga && m.programadoId == null) {
      hormiga += c;
      nHormiga++;
    }
  }
  // Promedio de las 4 semanas anteriores (solo las que tienen gastos, para
  // no hundirlo antes de que empezaras a anotar).
  var suma = 0, semanas = 0;
  for (var i = 1; i <= 4; i++) {
    final ini = lunes.subtract(Duration(days: 7 * i));
    final g = _gastado(movimientos, ini, ini.add(const Duration(days: 6)));
    if (g > 0) {
      suma += g;
      semanas++;
    }
  }
  return ResumenSemana(
    lunes: lunes,
    gastado: gastado / 100,
    promedio: semanas == 0 ? 0 : suma / semanas / 100,
    nHormiga: nHormiga,
    hormiga: hormiga / 100,
    finde: finde / 100,
    disparadas: categoriasDisparadas(movimientos, domingo),
  );
}

/// Categorías que este mes (del 1 a [hasta]) van 30 % y S/ 50 por encima del
/// mismo tramo del mes pasado, la que más subió primero (máximo 2).
List<CategoriaDisparada> categoriasDisparadas(
  Iterable<Movimiento> movimientos,
  DateTime hasta,
) {
  final h = _d(hasta);
  final ini = DateTime(h.year, h.month, 1);
  final iniAntes = DateTime(h.year, h.month - 1, 1);
  final ultimoAntes = DateTime(h.year, h.month, 0).day;
  final finAntes = DateTime(
    iniAntes.year,
    iniAntes.month,
    h.day > ultimoAntes ? ultimoAntes : h.day,
  );
  final ahora = <String, int>{};
  final antes = <String, int>{};
  for (final m in movimientos) {
    if (!_cuenta(m)) continue;
    final f = _d(m.fecha);
    final cat = m.categoria.trim().isEmpty ? 'Otros' : m.categoria.trim();
    if (!f.isBefore(ini) && !f.isAfter(h)) {
      ahora[cat] = (ahora[cat] ?? 0) + _c(m.monto);
    } else if (!f.isBefore(iniAntes) && !f.isAfter(finAntes)) {
      antes[cat] = (antes[cat] ?? 0) + _c(m.monto);
    }
  }
  final out = <CategoriaDisparada>[];
  for (final e in ahora.entries) {
    final a = antes[e.key] ?? 0;
    final sube = e.value - a;
    final disparada = a == 0
        ? e.value >= 10000
        : sube >= 5000 && e.value >= a * 1.3;
    if (disparada) out.add(CategoriaDisparada(e.key, e.value / 100, a / 100));
  }
  out.sort((x, y) => (y.ahora - y.antes).compareTo(x.ahora - x.antes));
  return out.take(2).toList();
}

/// Las líneas del resumen, en orden.
List<String> lineasResumen(ResumenSemana r, String Function(double) soles) {
  final out = <String>[];
  if (r.vacio) {
    out.add('Esta semana no anotaste gastos.');
    return out;
  }
  var linea = 'Gastaste ${soles(r.gastado)}';
  if (r.promedio > 0) {
    final dif = r.gastado - r.promedio;
    if (dif.abs() <= r.promedio * 0.1) {
      linea += ', parecido a tu semana normal.';
    } else if (dif > 0) {
      linea += ', ${soles(dif)} más que tu semana normal.';
    } else {
      linea += ', ${soles(-dif)} menos que tu semana normal.';
    }
  } else {
    linea += '.';
  }
  out.add(linea);
  if (r.nHormiga >= 3) {
    out.add(
      'Gastos hormiga: ${r.nHormiga} gastitos de menos de '
      '${soles(topeHormiga)} que suman ${soles(r.hormiga)}.',
    );
  }
  if (r.finde > 0) {
    final pct = (r.finde / r.gastado * 100).round();
    out.add('El fin de semana se fue el $pct % (${soles(r.finde)}).');
  }
  for (final d in r.disparadas) {
    out.add(
      d.antes == 0
          ? 'Este mes van ${soles(d.ahora)} en ${d.categoria}, y a esta '
                'altura del mes pasado no tenías nada.'
          : 'Se disparó ${d.categoria}: ${soles(d.ahora)} este mes contra '
                '${soles(d.antes)} a esta altura del mes pasado.',
    );
  }
  return out;
}
