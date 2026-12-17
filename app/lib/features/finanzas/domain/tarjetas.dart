/// Tarjetas de crédito (hoja de ruta de Plata, bloque 1; migración 0083).
///
/// Una tarjeta es una cuenta de tipo `tarjeta`: su saldo negativo es lo que
/// debes. Con el día de cierre y el de pago se calcula el estado de cuenta:
/// cuánto pagar (lo facturado al último cierre menos lo que ya pagaste
/// después), cuándo vence, y el mejor día para comprar (el día después del
/// cierre: esa compra se paga casi dos meses después). Las compras son
/// gastos y el pago es una transferencia a la tarjeta, así que nada se cuenta
/// dos veces. Puro.
library;

import 'catalogo_finanzas.dart';
import 'movimiento.dart';

DateTime _d(DateTime f) => DateTime(f.year, f.month, f.day);

/// El día [dia] del mes, o el último si el mes es más corto (31 → 28 feb).
DateTime fechaEnMes(int anio, int mes, int dia) {
  final ultimo = DateTime(anio, mes + 1, 0).day;
  return DateTime(anio, mes, dia > ultimo ? ultimo : dia);
}

/// El último cierre que ya ocurrió (hoy incluido).
DateTime ultimoCierre(int diaCierre, DateTime hoy) {
  final h = _d(hoy);
  final c = fechaEnMes(h.year, h.month, diaCierre);
  return c.isAfter(h) ? fechaEnMes(h.year, h.month - 1, diaCierre) : c;
}

/// El cierre siguiente a [cierre].
DateTime cierreSiguiente(int diaCierre, DateTime cierre) =>
    fechaEnMes(cierre.year, cierre.month + 1, diaCierre);

/// Fecha de pago del estado de cuenta que cerró en [cierre]: el primer
/// [diaPago] después del cierre.
DateTime pagoDelCierre(int diaPago, DateTime cierre) {
  final p = fechaEnMes(cierre.year, cierre.month, diaPago);
  return p.isAfter(cierre)
      ? p
      : fechaEnMes(cierre.year, cierre.month + 1, diaPago);
}

/// Saldo de una cuenta al final del día [fecha].
double saldoCuentaAl(Cuenta c, Iterable<Movimiento> movs, DateTime fecha) {
  final f = _d(fecha);
  var cent = (c.saldoInicial * 100).round();
  for (final m in movs) {
    if (_d(m.fecha).isAfter(f)) continue;
    final v = (m.montoEn(c.moneda) * 100).round();
    switch (m.tipo) {
      case TipoMovimiento.ingreso:
        if (m.cuentaId == c.id) cent += v;
      case TipoMovimiento.gasto:
        if (m.cuentaId == c.id) cent -= v;
      case TipoMovimiento.transferencia:
        if (m.cuentaId == c.id) cent -= v;
        if (m.cuentaDestinoId == c.id) cent += v;
    }
  }
  return cent / 100;
}

class EstadoTarjeta {
  const EstadoTarjeta({
    required this.cuenta,
    required this.deuda,
    this.aPagar = 0,
    this.vence,
    this.atrasada = false,
    this.proximoCierre,
    this.siCompraHoyPagas,
    this.disponibleLinea,
  });

  final Cuenta cuenta;

  /// Lo que debes hoy en total.
  final double deuda;

  /// Lo que toca pagar del último estado de cuenta (0 = ya pagaste).
  final double aPagar;
  final DateTime? vence;
  final bool atrasada;
  final DateTime? proximoCierre;

  /// Una compra de hoy entra al próximo estado: se paga en esta fecha.
  final DateTime? siCompraHoyPagas;
  final double? disponibleLinea;

  bool get configurada => cuenta.diaCierre != null && cuenta.diaPago != null;

  /// Día del mes en que conviene comprar (el día después del cierre).
  int? get mejorDiaParaComprar =>
      proximoCierre?.add(const Duration(days: 1)).day;
}

EstadoTarjeta estadoTarjeta(
  Cuenta c,
  Iterable<Movimiento> movs,
  DateTime hoy, {
  double? saldoHoy,
}) {
  final h = _d(hoy);
  final saldo = saldoHoy ?? saldoCuentaAl(c, movs, h);
  final deuda = saldo < 0 ? -saldo : 0.0;
  final linea = c.lineaCredito;
  final disponible = linea == null ? null : linea - deuda;
  final dc = c.diaCierre;
  final dp = c.diaPago;
  if (dc == null || dp == null) {
    return EstadoTarjeta(cuenta: c, deuda: deuda, disponibleLinea: disponible);
  }
  final cierre = ultimoCierre(dc, h);
  final proximo = cierreSiguiente(dc, cierre);
  final facturado = -saldoCuentaAl(c, movs, cierre);
  // Lo que entró a la tarjeta después del cierre (pagos y devoluciones).
  var pagado = 0;
  for (final m in movs) {
    if (!_d(m.fecha).isAfter(cierre) || _d(m.fecha).isAfter(h)) continue;
    final entra =
        (m.tipo == TipoMovimiento.transferencia && m.cuentaDestinoId == c.id) ||
        (m.tipo == TipoMovimiento.ingreso && m.cuentaId == c.id);
    if (entra) pagado += (m.montoEn(c.moneda) * 100).round();
  }
  final aPagarCent = (facturado * 100).round() - pagado;
  final aPagar = aPagarCent > 0 ? aPagarCent / 100 : 0.0;
  final vence = pagoDelCierre(dp, cierre);
  return EstadoTarjeta(
    cuenta: c,
    deuda: deuda,
    aPagar: aPagar,
    vence: aPagar > 0 ? vence : pagoDelCierre(dp, proximo),
    atrasada: aPagar > 0 && vence.isBefore(h),
    proximoCierre: proximo,
    siCompraHoyPagas: pagoDelCierre(dp, proximo),
    disponibleLinea: disponible,
  );
}
