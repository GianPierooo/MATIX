/// Medidores, proyección del mes y filtros (Fase 3 · bloque D). Puro.
///
/// La proyección mejora lo que Wallet no hace: suma los pagos programados que
/// faltan en el mes, y proyecta solo el gasto VARIABLE (el que no vino de un
/// programado) al ritmo que llevas.
library;

import 'catalogo_finanzas.dart';
import 'consultas_finanzas.dart' show enCategoria;
import 'movimiento.dart';
import 'planificacion.dart';

DateTime _d(DateTime f) => DateTime(f.year, f.month, f.day);

/// Una cuenta sin saldo inicial que da negativo no está en rojo de verdad:
/// solo le falta su saldo. Se muestra "Poner saldo" en vez de rojo.
bool faltaSaldo(Cuenta c, double saldo) => c.saldoInicial == 0 && saldo < 0;

class ProyeccionMes {
  const ProyeccionMes({
    required this.ingresos,
    required this.gastos,
    required this.gastoVariable,
    required this.programadosGasto,
    required this.programadosIngreso,
    required this.variableRestante,
    required this.diaActual,
    required this.diasMes,
  });

  /// Lo que ya entró / salió este mes.
  final double ingresos;
  final double gastos;

  /// De [gastos], lo que no vino de un pago programado.
  final double gastoVariable;

  /// Pagos programados que faltan este mes (desde hoy, incluido).
  final double programadosGasto;
  final double programadosIngreso;

  /// Gasto variable que falta si sigues al mismo ritmo.
  final double variableRestante;
  final int diaActual;
  final int diasMes;

  double get gastoFinal => gastos + programadosGasto + variableRestante;
  double get ingresoFinal => ingresos + programadosIngreso;
  double get balanceFinal => ingresoFinal - gastoFinal;

  /// Gasto variable por día a la fecha.
  double get variablePorDia => diaActual <= 0 ? 0 : gastoVariable / diaActual;
}

ProyeccionMes proyeccionMes(
  Iterable<Movimiento> movimientos,
  Iterable<Programado> programados,
  DateTime hoy,
) {
  final h = _d(hoy);
  final inicio = DateTime(h.year, h.month);
  final fin = DateTime(h.year, h.month + 1, 0);
  var ingresos = 0.0, gastos = 0.0, variable = 0.0;
  for (final m in movimientos) {
    final f = _d(m.fecha);
    if (f.isBefore(inicio) || f.isAfter(fin)) continue;
    if (m.tipo.esIngreso) ingresos += m.monto;
    if (m.tipo.esGasto) {
      gastos += m.monto;
      if (m.programadoId == null) variable += m.monto;
    }
  }
  var progGasto = 0.0, progIngreso = 0.0;
  for (final p in programados) {
    // Lo vencido también falta: aún no se registró.
    for (final _ in p.fechasHasta(fin)) {
      if (p.tipo.esGasto) progGasto += p.monto;
      if (p.tipo.esIngreso) progIngreso += p.monto;
    }
  }
  final dia = h.day;
  final restantes = fin.day - dia;
  final porDia = dia <= 0 ? 0.0 : variable / dia;
  return ProyeccionMes(
    ingresos: ingresos,
    gastos: gastos,
    gastoVariable: variable,
    programadosGasto: progGasto,
    programadosIngreso: progIngreso,
    variableRestante: porDia * restantes,
    diaActual: dia,
    diasMes: fin.day,
  );
}

/// Gasto de este mes hasta hoy contra el del mes pasado hasta el mismo día
/// (positivo = gastas más). null si el mes pasado no tiene datos.
double? diferenciaVsMesPasado(Iterable<Movimiento> movimientos, DateTime hoy) {
  final h = _d(hoy);
  final ini = DateTime(h.year, h.month);
  final iniAnt = DateTime(h.year, h.month - 1);
  final finAntMes = DateTime(h.year, h.month, 0);
  final mismoDiaAnt = DateTime(
    iniAnt.year,
    iniAnt.month,
    h.day > finAntMes.day ? finAntMes.day : h.day,
  );
  var este = 0.0, antes = 0.0;
  var hayAntes = false;
  for (final m in movimientos) {
    final f = _d(m.fecha);
    if (!f.isBefore(iniAnt) && !f.isAfter(finAntMes)) hayAntes = true;
    if (!m.tipo.esGasto) continue;
    if (!f.isBefore(ini) && !f.isAfter(h)) este += m.monto;
    if (!f.isBefore(iniAnt) && !f.isAfter(mismoDiaAnt)) antes += m.monto;
  }
  return hayAntes ? este - antes : null;
}

// ── Filtros ──────────────────────────────────────────────────────────────────

class FiltroMovimientos {
  const FiltroMovimientos({
    this.texto = '',
    this.tipo,
    this.categoriaId,
    this.categoriaTexto,
    this.cuentaId,
    this.etiqueta,
    this.desde,
    this.hasta,
  });

  final String texto;
  final TipoMovimiento? tipo;

  /// Principal (incluye sus subcategorías) o subcategoría.
  final String? categoriaId;

  /// Para movimientos viejos sin id: el nombre de la principal.
  final String? categoriaTexto;
  final String? cuentaId;
  final String? etiqueta;
  final DateTime? desde;
  final DateTime? hasta;

  bool get vacio =>
      texto.trim().isEmpty &&
      tipo == null &&
      categoriaId == null &&
      categoriaTexto == null &&
      cuentaId == null &&
      etiqueta == null;

  FiltroMovimientos copyWith({
    String? texto,
    TipoMovimiento? Function()? tipo,
    String? Function()? categoriaId,
    String? Function()? cuentaId,
    String? Function()? etiqueta,
    DateTime? Function()? desde,
    DateTime? Function()? hasta,
  }) => FiltroMovimientos(
    texto: texto ?? this.texto,
    tipo: tipo != null ? tipo() : this.tipo,
    categoriaId: categoriaId != null ? categoriaId() : this.categoriaId,
    categoriaTexto: categoriaId != null ? null : categoriaTexto,
    cuentaId: cuentaId != null ? cuentaId() : this.cuentaId,
    etiqueta: etiqueta != null ? etiqueta() : this.etiqueta,
    desde: desde != null ? desde() : this.desde,
    hasta: hasta != null ? hasta() : this.hasta,
  );
}

List<Movimiento> filtrarMovimientos(
  Iterable<Movimiento> movimientos,
  FiltroMovimientos f,
  ArbolCategorias arbol,
) {
  final q = normalizarTexto(f.texto);
  final cat = arbol.porId(f.categoriaId);
  return movimientos.where((m) {
    final dia = _d(m.fecha);
    if (f.desde != null && dia.isBefore(_d(f.desde!))) return false;
    if (f.hasta != null && dia.isAfter(_d(f.hasta!))) return false;
    if (f.tipo != null && m.tipo != f.tipo) return false;
    if (cat != null && !enCategoria(m, cat, arbol)) return false;
    if (cat == null && f.categoriaTexto != null) {
      // Viejo sin id o principal por nombre (desde el dashboard).
      final porNombre = arbol.buscar(f.categoriaTexto!, TipoMovimiento.gasto);
      final ok = porNombre != null
          ? enCategoria(m, porNombre, arbol)
          : normalizarTexto(m.categoria) == normalizarTexto(f.categoriaTexto!);
      if (!ok) return false;
    }
    if (f.cuentaId != null &&
        m.cuentaId != f.cuentaId &&
        m.cuentaDestinoId != f.cuentaId) {
      return false;
    }
    if (f.etiqueta != null && !m.etiquetas.contains(f.etiqueta)) return false;
    if (q.isNotEmpty) {
      final hay = [
        m.nota,
        m.categoria,
        arbol.nombreCompleto(m.categoriaId),
        ...m.etiquetas,
        m.monto.toStringAsFixed(2),
      ].any((s) => normalizarTexto(s).contains(q));
      if (!hay) return false;
    }
    return true;
  }).toList();
}

/// Totales de una lista filtrada (transferencias aparte).
ResumenFinanzas totalesDe(Iterable<Movimiento> lista) => resumenDe(lista);
