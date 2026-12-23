/// Preguntas de plata SIN IA (Fase 3 · bloque B): «¿cuánto gasté en comida
/// este mes?», «¿en qué gasté más?», «¿cuánto tengo en Yape?», «mi balance».
///
/// Puro: [detectarConsultaFinanzas] entiende la frase y [responderConsulta]
/// calcula la respuesta con la lista de movimientos y el catálogo.
library;

import 'package:intl/intl.dart';

import 'catalogo_finanzas.dart';
import 'movimiento.dart';
import '../../../core/formatos.dart';

enum TipoConsulta { gasto, ingreso, mayoresGastos, saldo, balance }

enum PeriodoConsulta { hoy, ayer, semana, mes, mesPasado, anio }

class ConsultaFinanzas {
  const ConsultaFinanzas(this.tipo, this.periodo, this.filtro);
  final TipoConsulta tipo;
  final PeriodoConsulta periodo;

  /// Lo que se nombró después de «en» (categoría o cuenta), sin tildes; ''
  /// si nada.
  final String filtro;

  @override
  String toString() => 'Consulta($tipo, $periodo, "$filtro")';
}

final RegExp _reGasto = RegExp(
  r'^(?:cuanto|que\s+tanto|cuanta\s+plata)\s+(?:(?:he|e)\s+)?'
  r'(?:me\s+)?(?:gaste|gastado|gasto|gastamos|llevo\s+gastado)\b(.*)$'
  r'|^(?:mis|los)\s+gastos\b(.*)$',
);
final RegExp _reMayores = RegExp(
  r'^(?:en\s+que|donde)\s+(?:(?:he|e)\s+)?(?:gaste|gastado|gasto)\s*(?:mas)?\b(.*)$',
);
final RegExp _reIngreso = RegExp(
  r'^(?:cuanto|que\s+tanto|cuanta\s+plata)\s+(?:(?:he|e)\s+)?'
  r'(?:ingrese|gane|ganado|recibi|cobre|me\s+pagaron|me\s+entro|entro|'
  r'ingreso|me\s+ingreso)\b(.*)$',
);
final RegExp _reSaldo = RegExp(
  r'^(?:(?:cuanto|cuanta)\s+(?:plata\s+|dinero\s+)?'
  r'(?:tengo|me\s+queda|queda|hay)|'
  r'que\s+(?:plata|dinero)\s+(?:tengo|me\s+queda|queda|hay)|'
  r'(?:mis?\s+)?saldos?)\b(.*)$',
);
final RegExp _reBalance = RegExp(
  r'^(?:(?:mi|el|como\s+va\s+(?:mi|el))\s+)?balance\b(.*)$|'
  r'^como\s+(?:voy|van|estoy)\s+(?:con\s+)?(?:la\s+plata|mis\s+finanzas|'
  r'las\s+finanzas|de\s+plata)\b(.*)$|'
  // "cómo cerré el mes", "resumen del mes": el balance (del mes pasado si
  // habla en pasado).
  r'^(?:como\s+cerre|resumen(?:\s+de\s+plata)?)\s+(?:del?|el)\s+(mes.*)$',
);

const List<(String, PeriodoConsulta)> _periodos = [
  (r'\b(?:el\s+)?mes\s+pasado\b', PeriodoConsulta.mesPasado),
  (r'\b(?:este|el)\s+mes\b|\bmes\b', PeriodoConsulta.mes),
  (r'\b(?:esta|la)\s+semana\b|\bsemana\b', PeriodoConsulta.semana),
  (r'\b(?:este|el)\s+ano\b', PeriodoConsulta.anio),
  (r'\bayer\b', PeriodoConsulta.ayer),
  (r'\bhoy\b', PeriodoConsulta.hoy),
];

/// null si la frase no es una pregunta de plata.
ConsultaFinanzas? detectarConsultaFinanzas(String texto) {
  var n = normalizarTexto(
    texto,
  ).replaceAll(RegExp(r'[¿?¡!.,]'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
  if (n.isEmpty || n.length > 90) return null;

  TipoConsulta? tipo;
  String resto = '';
  for (final (re, t) in [
    (_reMayores, TipoConsulta.mayoresGastos),
    (_reGasto, TipoConsulta.gasto),
    (_reIngreso, TipoConsulta.ingreso),
    (_reBalance, TipoConsulta.balance),
    (_reSaldo, TipoConsulta.saldo),
  ]) {
    final m = re.firstMatch(n);
    if (m == null) continue;
    tipo = t;
    resto = '';
    for (var g = 1; g <= m.groupCount; g++) {
      if (m.group(g) != null) {
        resto = m.group(g)!;
        break;
      }
    }
    // "cómo cerré el mes": ya cerró, es el mes pasado.
    if (n.startsWith('como cerre') && !resto.contains('pasado')) {
      resto = 'mes pasado';
    }
    break;
  }
  if (tipo == null) return null;

  var periodo = PeriodoConsulta.mes;
  for (final (re, p) in _periodos) {
    final r = RegExp(re);
    if (r.hasMatch(resto)) {
      periodo = p;
      resto = resto.replaceFirst(r, ' ');
      break;
    }
  }
  // Filtro: lo que queda tras «en / de / con» («en comida», «en yape»).
  n = resto.replaceAll(RegExp(r'\s+'), ' ').trim();
  n = n.replaceFirst(
    RegExp(r'^(?:en|de|con|por|para|del|mas|total|al|a)\s+'),
    '',
  );
  n = n.replaceFirst(RegExp(r'^(?:la|el|los|las|mi|mis)\s+'), '').trim();
  if (n == 'total' || n == 'en total' || n == 'mas') n = '';
  // "cuánto tengo en mis cuentas": todas, no una que se llame "cuentas".
  if (RegExp(r'^(?:todas\s+(?:mis\s+)?)?cuentas?$').hasMatch(n)) n = '';
  // Una frase larga después del tipo ya no es una consulta simple.
  if (n.split(' ').length > 4) return null;
  return ConsultaFinanzas(tipo, periodo, n);
}

// ── Respuestas ──────────────────────────────────────────────────────────────

final NumberFormat _fmt = NumberFormat('#,##0.00');
String _soles(double v) => 'S/ ${_fmt.format(v.abs())}';
String _solesConSigno(double v) => v < 0 ? '- ${_soles(v)}' : _soles(v);

/// [desde, hasta] (días, incluidos) del periodo.
(DateTime, DateTime) rangoDe(PeriodoConsulta p, DateTime hoy) {
  final d = DateTime(hoy.year, hoy.month, hoy.day);
  return switch (p) {
    PeriodoConsulta.hoy => (d, d),
    PeriodoConsulta.ayer => (
      DateTime(d.year, d.month, d.day - 1),
      DateTime(d.year, d.month, d.day - 1),
    ),
    PeriodoConsulta.semana => (
      DateTime(d.year, d.month, d.day - (d.weekday - 1)),
      d,
    ),
    PeriodoConsulta.mes => (
      DateTime(d.year, d.month),
      DateTime(d.year, d.month + 1, 0),
    ),
    PeriodoConsulta.mesPasado => (
      DateTime(d.year, d.month - 1),
      DateTime(d.year, d.month, 0),
    ),
    PeriodoConsulta.anio => (DateTime(d.year), DateTime(d.year, 12, 31)),
  };
}

String _textoPeriodo(PeriodoConsulta p) => switch (p) {
  PeriodoConsulta.hoy => 'Hoy',
  PeriodoConsulta.ayer => 'Ayer',
  PeriodoConsulta.semana => 'Esta semana',
  PeriodoConsulta.mes => 'Este mes',
  PeriodoConsulta.mesPasado => 'El mes pasado',
  PeriodoConsulta.anio => 'Este año',
};

bool _enRango(Movimiento m, (DateTime, DateTime) r) {
  final f = DateTime(m.fecha.year, m.fecha.month, m.fecha.day);
  return !f.isBefore(r.$1) && !f.isAfter(r.$2);
}

/// La categoría que nombra el filtro (por nombre del catálogo).
CategoriaFin? categoriaDeFiltro(
  String filtro,
  ArbolCategorias arbol,
  TipoMovimiento tipo,
) {
  if (filtro.isEmpty) return null;
  final exacta = arbol.buscar(filtro, tipo);
  if (exacta != null) return exacta;
  // Plural o singular suelto («comidas», «taxis»).
  final sinS = filtro.endsWith('s')
      ? filtro.substring(0, filtro.length - 1)
      : '${filtro}s';
  return arbol.buscar(sinS, tipo);
}

Cuenta? cuentaDeFiltro(String filtro, List<Cuenta> cuentas) {
  if (filtro.isEmpty) return null;
  for (final c in cuentas) {
    if (normalizarTexto(c.nombre) == filtro) return c;
  }
  return null;
}

/// True si el movimiento cae en la categoría (o en una de sus hijas). Los
/// viejos sin `categoria_id` se comparan por el texto.
bool enCategoria(Movimiento m, CategoriaFin c, ArbolCategorias arbol) {
  if (m.categoriaId != null) {
    if (m.categoriaId == c.id) return true;
    return arbol.porId(m.categoriaId)?.padreId == c.id;
  }
  return normalizarTexto(m.categoria) == normalizarTexto(c.nombre);
}

String responderConsulta(
  ConsultaFinanzas c, {
  required List<Movimiento> movimientos,
  required ArbolCategorias arbol,
  required List<Cuenta> cuentas,
  required DateTime hoy,
  Map<String, double> ajusteSaldos = const {},
  double tipoCambio = tipoCambioReferencia,
}) {
  final rango = rangoDe(c.periodo, hoy);
  final cuando = _textoPeriodo(c.periodo);
  switch (c.tipo) {
    case TipoConsulta.saldo:
      final base = saldosPorCuenta(cuentas, movimientos);
      final saldos = {
        for (final e in base.entries)
          e.key: e.value + (ajusteSaldos[e.key] ?? 0),
      };
      final activas = cuentas.where((x) => !x.archivada).toList();
      if (activas.isEmpty) {
        return 'Aún no tienes cuentas. Créalas en Plata, en «Tus cuentas».';
      }
      // Cada cuenta en su moneda; el total en soles (bloque 4).
      String enSuMoneda(Cuenta x) {
        final v = saldos[x.id] ?? 0;
        if (!x.moneda.esDolar) return _solesConSigno(v);
        return '${v < 0 ? '- ' : ''}US\$ ${numeroMatix(v.abs(), decimales: 2)}';
      }

      final una = cuentaDeFiltro(c.filtro, activas);
      if (una != null) {
        return 'En ${una.nombre} tienes ${enSuMoneda(una)}.';
      }
      final total = activas.fold<double>(
        0,
        (s, x) => s + aSoles(saldos[x.id] ?? 0, x.moneda, tipoCambio),
      );
      final detalle = activas
          .map((x) => '${x.nombre} ${enSuMoneda(x)}')
          .join(', ');
      return 'Tienes ${_solesConSigno(total)} en total: $detalle.';

    case TipoConsulta.balance:
      final r = resumenDe(movimientos.where((m) => _enRango(m, rango)));
      if (r.vacio) return '$cuando no tienes movimientos registrados.';
      return '$cuando entraron ${_soles(r.ingresos)} y salieron '
          '${_soles(r.gastos)}. Balance: ${_solesConSigno(r.balance)}.';

    case TipoConsulta.mayoresGastos:
      final gastos = movimientos
          .where((m) => m.tipo.esGasto && _enRango(m, rango))
          .toList();
      if (gastos.isEmpty) return '$cuando no tienes gastos registrados.';
      final porPrincipal = <String, double>{};
      for (final m in gastos) {
        final nombre = m.categoriaId != null
            ? (arbol.principalDe(m.categoriaId)?.nombre ?? m.categoria)
            : m.categoria;
        porPrincipal[nombre] = (porPrincipal[nombre] ?? 0) + m.monto;
      }
      final orden = porPrincipal.entries.toList()
        ..sort((a, b) => b.value.compareTo(a.value));
      final total = gastos.fold<double>(0, (s, m) => s + m.monto);
      final top = orden.take(3).map((e) => '${e.key} ${_soles(e.value)}');
      return '$cuando gastaste ${_soles(total)}. Lo que más: ${top.join(', ')}.';

    case TipoConsulta.gasto:
    case TipoConsulta.ingreso:
      final tipoMov = c.tipo == TipoConsulta.gasto
          ? TipoMovimiento.gasto
          : TipoMovimiento.ingreso;
      var lista = movimientos
          .where((m) => m.tipo == tipoMov && _enRango(m, rango))
          .toList();
      var donde = '';
      if (c.filtro.isNotEmpty) {
        final cat = categoriaDeFiltro(c.filtro, arbol, tipoMov);
        final cta = cat == null ? cuentaDeFiltro(c.filtro, cuentas) : null;
        if (cat != null) {
          lista = lista.where((m) => enCategoria(m, cat, arbol)).toList();
          donde = ' en ${cat.nombre}';
        } else if (cta != null) {
          lista = lista.where((m) => m.cuentaId == cta.id).toList();
          donde = ' con ${cta.nombre}';
        } else {
          // Texto libre: busca en la nota y la categoría.
          lista = lista
              .where(
                (m) =>
                    normalizarTexto(m.nota).contains(c.filtro) ||
                    normalizarTexto(m.categoria).contains(c.filtro),
              )
              .toList();
          donde = ' en «${c.filtro}»';
        }
      }
      final verbo = tipoMov.esGasto ? 'gastaste' : 'te entraron';
      if (lista.isEmpty) {
        return tipoMov.esGasto
            ? '$cuando no tienes gastos$donde.'
            : '$cuando no tienes ingresos$donde.';
      }
      final total = lista.fold<double>(0, (s, m) => s + m.monto);
      final n = lista.length;
      return '$cuando $verbo ${_soles(total)}$donde '
          '($n ${n == 1 ? 'movimiento' : 'movimientos'}).';
  }
}
