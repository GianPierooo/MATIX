import 'package:flutter/foundation.dart';

import '../../finanzas/domain/movimiento.dart';

/// Un gasto candidato leído del texto de un recibo o de una captura de
/// Yape/Plin (ver `lector_recibo.dart`, sin IA ni red). Es editable en la hoja de revisión antes de guardarse
/// como movimiento (gasto) en Finanzas. Nada se crea hasta confirmar.
///
/// Todo es opcional: si el OCR no dio un total claro, [monto] viene
/// `null` y la app deja escribirlo a mano — no se inventan cifras.
/// De dónde salió la propuesta: una boleta/factura, una captura de Yape o
/// Plin, o nada reconocible (propuesta vacía para llenar a mano).
enum OrigenRecibo { recibo, yape, plin, nada }

@immutable
class ReciboPropuesto {
  const ReciboPropuesto({
    this.monto,
    this.fecha,
    this.comercio,
    this.categoria,
    this.origen = OrigenRecibo.recibo,
    this.tipo = TipoMovimiento.gasto,
    this.categoriaId,
    this.cuentaId,
    this.hora,
    this.ruc,
    this.subtotal,
    this.igv,
    this.cuadra,
    this.avisos = const [],
  });

  final double? monto;
  final DateTime? fecha;

  /// Comercio (recibo) o persona (Yape/Plin).
  final String? comercio;

  /// Nombre de la categoría sugerida (texto libre, del catálogo si calzó).
  final String? categoria;

  final OrigenRecibo origen;

  /// Gasto, salvo un Yape/Plin recibido (ingreso).
  final TipoMovimiento tipo;
  final String? categoriaId;
  final String? cuentaId;

  /// "HH:MM" (24 h) si la captura la trae.
  final String? hora;
  final String? ruc;
  final double? subtotal;
  final double? igv;

  /// subtotal + IGV = total. null si no hay con qué comparar.
  final bool? cuadra;

  /// Lo que conviene revisar a mano (total que no cuadra, sin monto…).
  final List<String> avisos;

  bool get vacia => monto == null && fecha == null && comercio == null;

  /// Parse del JSON del cerebro (`{monto, fecha, comercio, categoria}`).
  /// `fecha` llega como `YYYY-MM-DD` o `null`; si es inválida la
  /// descartamos en vez de reventar. `monto` puede venir como número o
  /// (por robustez) como string; si no es un positivo claro, queda null.
  factory ReciboPropuesto.fromCerebro(Map<String, dynamic> j) {
    final montoCrudo = j['monto'];
    double? monto;
    if (montoCrudo is num) {
      monto = montoCrudo.toDouble();
    } else if (montoCrudo is String) {
      monto = double.tryParse(montoCrudo.replaceAll(',', '').trim());
    }
    if (monto != null && monto <= 0) monto = null;

    final fechaCruda = j['fecha'] as String?;
    DateTime? fecha;
    if (fechaCruda != null && fechaCruda.trim().isNotEmpty) {
      fecha = DateTime.tryParse(fechaCruda.trim());
    }

    String? texto(Object? v) =>
        v is String && v.trim().isNotEmpty ? v.trim() : null;

    return ReciboPropuesto(
      monto: monto,
      fecha: fecha,
      comercio: texto(j['comercio']),
      categoria: texto(j['categoria']),
    );
  }
}
