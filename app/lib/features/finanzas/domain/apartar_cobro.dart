/// Apartar para tus metas cuando te pagan (bloque 2 de Plata). Puro.
///
/// Cuando entra un ingreso grande (tu sueldo o un ingreso programado),
/// Plata sugiere cuánto apartar para cada meta activa: lo que le toca al mes
/// para llegar a su fecha, o un 10 % del ingreso repartido si no tiene
/// fecha. Nunca más de la mitad del ingreso ni más de lo libre de la cuenta
/// de cada meta. Apartar no mueve plata (ver metas.dart).
library;

import 'package:flutter/foundation.dart';

import 'metas.dart';
import 'movimiento.dart';

@immutable
class SugerenciaApartar {
  const SugerenciaApartar({required this.ingreso, required this.repartos});

  final Movimiento ingreso;
  final List<({MetaCompra meta, double monto})> repartos;

  double get total => repartos.fold<double>(0, (s, r) => s + r.monto);

  /// Una por ingreso: si dices «ahora no», no vuelve a preguntar por él.
  String get clave => 'apartar:${ingreso.id}';
}

DateTime _d(DateTime f) => DateTime(f.year, f.month, f.day);

/// El ingreso de los últimos [dias] días que merece la sugerencia (el más
/// grande), o null. Cuenta si vino de un programado o pasa de [minimo].
Movimiento? ingresoParaApartar(
  Iterable<Movimiento> movimientos,
  DateTime hoy, {
  int dias = 3,
  double minimo = 300,
}) {
  final h = _d(hoy);
  final desde = h.subtract(Duration(days: dias));
  Movimiento? mejor;
  for (final m in movimientos) {
    if (m.tipo != TipoMovimiento.ingreso) continue;
    final f = _d(m.fecha);
    if (f.isBefore(desde) || f.isAfter(h)) continue;
    if (m.programadoId == null && m.monto < minimo) continue;
    if (m.etiquetas.contains('cuadre')) continue;
    if (mejor == null || m.monto > mejor.monto) mejor = m;
  }
  return mejor;
}

/// La sugerencia de hoy, o null si no hay ingreso, metas o plata libre.
/// [librePorCuenta] = saldo − lo ya apartado, por cuenta.
SugerenciaApartar? sugerirApartar({
  required Iterable<Movimiento> movimientos,
  required Iterable<MetaCompra> metas,
  required Map<String, double> librePorCuenta,
  required DateTime hoy,
  Set<String> descartadas = const {},
}) {
  final ingreso = ingresoParaApartar(movimientos, hoy);
  if (ingreso == null || descartadas.contains('apartar:${ingreso.id}')) {
    return null;
  }
  final activas = [
    for (final m in metas)
      if (m.activa && m.falta > 0) m,
  ];
  if (activas.isEmpty) return null;
  final sinFecha = activas.where((m) => m.fechaMeta == null).length;
  final deseado = <MetaCompra, double>{};
  for (final m in activas) {
    final p = progresoMeta(m, hoy);
    final v =
        p.porMes ??
        (m.fechaMeta == null ? ingreso.monto * 0.10 / sinFecha : m.falta);
    deseado[m] = v < m.falta ? v : m.falta;
  }
  // Tope: la mitad del ingreso, repartida en proporción.
  final suma = deseado.values.fold<double>(0, (s, v) => s + v);
  final tope = ingreso.monto * 0.5;
  final escala = suma > tope ? tope / suma : 1.0;
  final libre = Map<String, double>.of(librePorCuenta);
  final repartos = <({MetaCompra meta, double monto})>[];
  for (final m in activas) {
    var v = deseado[m]! * escala;
    final cuenta = m.cuentaId;
    if (cuenta != null) {
      final l = libre[cuenta] ?? 0;
      if (v > l) v = l;
    }
    // Montos redondos: soles enteros hacia abajo (sin pasarse de lo que
    // falta), salvo que lo que falte sea menos de un sol.
    final redondo = v >= 1 ? v.floorToDouble() : 0.0;
    final monto = redondo > m.falta ? m.falta : redondo;
    if (monto < 1) continue;
    if (cuenta != null) libre[cuenta] = (libre[cuenta] ?? 0) - monto;
    repartos.add((meta: m, monto: monto));
  }
  if (repartos.isEmpty) return null;
  return SugerenciaApartar(ingreso: ingreso, repartos: repartos);
}

/// La frase de la tarjeta.
String textoApartar(SugerenciaApartar s, String Function(double) soles) {
  final que = s.ingreso.nota.trim().isNotEmpty
      ? s.ingreso.nota.trim()
      : s.ingreso.categoria;
  final para = s.repartos.length == 1
      ? 'para ${s.repartos.single.meta.nombre}'
      : 'para tus metas';
  return 'Te entraron ${soles(s.ingreso.monto)} de $que. '
      '¿Apartas ${soles(s.total)} $para?';
}
