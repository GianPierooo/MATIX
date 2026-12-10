import 'package:flutter/foundation.dart';

/// Tipo de un movimiento: un ingreso suma al balance, un gasto resta y una
/// transferencia mueve plata entre tus cuentas (no es gasto ni ingreso).
/// El signo lo da el tipo; el monto siempre es positivo.
enum TipoMovimiento { ingreso, gasto, transferencia }

TipoMovimiento tipoMovimientoDe(String? s) => switch (s) {
      'ingreso' => TipoMovimiento.ingreso,
      'transferencia' => TipoMovimiento.transferencia,
      _ => TipoMovimiento.gasto,
    };

extension TipoMovimientoX on TipoMovimiento {
  String get apiValue => name;
  String get label => switch (this) {
        TipoMovimiento.ingreso => 'Ingreso',
        TipoMovimiento.gasto => 'Gasto',
        TipoMovimiento.transferencia => 'Transferencia',
      };
  bool get esIngreso => this == TipoMovimiento.ingreso;
  bool get esGasto => this == TipoMovimiento.gasto;
  bool get esTransferencia => this == TipoMovimiento.transferencia;
}

/// Un movimiento de finanzas (Finanzas-1): ingreso o gasto, con monto,
/// categoría, fecha y una nota opcional. La imagen del recibo y el
/// dashboard con gráficos vienen en Finanzas-2/3.
@immutable
class Movimiento {
  const Movimiento({
    required this.id,
    required this.tipo,
    required this.monto,
    required this.categoria,
    required this.fecha,
    this.nota = '',
    required this.creadoEn,
    required this.actualizadoEn,
    this.categoriaId,
    this.cuentaId,
    this.cuentaDestinoId,
    this.etiquetas = const [],
    this.programadoId,
  });

  final String id;
  final TipoMovimiento tipo;
  final double monto;
  final String categoria;

  /// Día del movimiento (sin hora). El corte de finanzas es por mes.
  final DateTime fecha;
  final String nota;
  final DateTime creadoEn;
  final DateTime actualizadoEn;

  /// Categoría (principal o subcategoría) de `fin_categorias`. `null` en los
  /// movimientos viejos: entonces manda el texto [categoria].
  final String? categoriaId;

  /// Cuenta de la que sale (gasto/transferencia) o a la que entra (ingreso).
  final String? cuentaId;

  /// Solo transferencias: la cuenta que recibe.
  final String? cuentaDestinoId;

  /// Etiquetas libres para agrupar ("viaje", "uni"), aparte de la categoría.
  final List<String> etiquetas;

  /// Si vino de un pago programado (0068): no cuenta como gasto «variable» en
  /// la proyección del mes.
  final String? programadoId;

  factory Movimiento.fromJson(Map<String, dynamic> j) => Movimiento(
        id: j['id'] as String,
        tipo: tipoMovimientoDe(j['tipo'] as String?),
        monto: (j['monto'] as num).toDouble(),
        categoria: j['categoria'] as String? ?? 'General',
        fecha: DateTime.parse(j['fecha'] as String),
        nota: j['nota'] as String? ?? '',
        creadoEn: DateTime.parse(j['creado_en'] as String),
        actualizadoEn: DateTime.parse(j['actualizado_en'] as String),
        categoriaId: j['categoria_id'] as String?,
        cuentaId: j['cuenta_id'] as String?,
        cuentaDestinoId: j['cuenta_destino_id'] as String?,
        etiquetas: [
          for (final e in (j['etiquetas'] as List?) ?? const [])
            if (e is String) e,
        ],
        programadoId: j['programado_id'] as String?,
      );
}

/// Resumen de un conjunto de movimientos: totales y balance. Inmutable y
/// puro — la base del corte por mes y de la tarjeta de Inicio.
@immutable
class ResumenFinanzas {
  const ResumenFinanzas({this.ingresos = 0, this.gastos = 0});

  final double ingresos;
  final double gastos;

  /// Ingresos menos gastos. Positivo = te sobró; negativo = gastaste de más.
  double get balance => ingresos - gastos;
  bool get vacio => ingresos == 0 && gastos == 0;
}

/// Suma ingresos y gastos de una lista de movimientos (cualquiera). Las
/// transferencias no cuentan: solo mueven plata entre tus cuentas.
ResumenFinanzas resumenDe(Iterable<Movimiento> movimientos) {
  var ingresos = 0.0;
  var gastos = 0.0;
  for (final m in movimientos) {
    switch (m.tipo) {
      case TipoMovimiento.ingreso:
        ingresos += m.monto;
      case TipoMovimiento.gasto:
        gastos += m.monto;
      case TipoMovimiento.transferencia:
        break;
    }
  }
  return ResumenFinanzas(ingresos: ingresos, gastos: gastos);
}

/// Los movimientos de un mes concreto ([anio], [mes] 1-12), ordenados por
/// fecha descendente y, a igual fecha, por creación descendente.
List<Movimiento> movimientosDeMes(
  List<Movimiento> todos,
  int anio,
  int mes,
) {
  final out = todos
      .where((m) => m.fecha.year == anio && m.fecha.month == mes)
      .toList()
    ..sort((a, b) {
      final c = b.fecha.compareTo(a.fecha);
      if (c != 0) return c;
      return b.creadoEn.compareTo(a.creadoEn);
    });
  return out;
}

/// El resumen (ingresos, gastos, balance) de un mes concreto.
ResumenFinanzas resumenDeMes(List<Movimiento> todos, int anio, int mes) =>
    resumenDe(todos.where((m) => m.fecha.year == anio && m.fecha.month == mes));

/// Categorías ya usadas, sin repetir y ordenadas, para sugerirlas en el
/// formulario (categorías simples editables).
List<String> categoriasUsadas(List<Movimiento> todos) {
  final set = <String>{
    for (final m in todos)
      if (!m.tipo.esTransferencia && m.categoria.trim().isNotEmpty)
        m.categoria.trim(),
  };
  final out = set.toList()..sort();
  return out;
}
