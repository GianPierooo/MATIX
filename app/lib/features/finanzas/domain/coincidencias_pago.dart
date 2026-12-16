/// «¿Esto es tu luz?» (bloque 2 de Plata). Puro.
///
/// Busca gastos ya anotados (entraron solos o a mano) que se parecen a un
/// pago por hacer. Si el dueño dice que sí, el gasto se enlaza con el pago
/// (RPC `fin_enlazar_programado`, 0120) y la próxima fecha avanza sin crear
/// otro movimiento: el pago no cuenta dos veces.
///
/// Solo pagos programados (luz, internet, Netflix): las deudas se pagan con
/// un abono propio y no se adivinan.
library;

import 'package:flutter/foundation.dart';

import 'catalogo_finanzas.dart' show normalizarTexto;
import 'movimiento.dart';
import 'pagos.dart';
import 'planificacion.dart' show fechaIso;

@immutable
class CoincidenciaPago {
  const CoincidenciaPago({
    required this.movimiento,
    required this.pago,
    required this.puntos,
  });

  final Movimiento movimiento;
  final PagoPrevisto pago;

  /// Qué tan parecido es (más = mejor). Solo para ordenar.
  final int puntos;

  /// Única por gasto + pago + fecha: si dices «no», no vuelve a preguntar.
  String get clave =>
      'pago:${movimiento.id}:${pago.id}:${fechaIso(pago.fecha)}';
}

DateTime _d(DateTime f) => DateTime(f.year, f.month, f.day);

/// Palabras del nombre del pago que sirven para reconocerlo (3+ letras y
/// sin las de relleno).
Set<String> _palabras(String s) => {
  for (final w in normalizarTexto(s).split(RegExp(r'[^a-z0-9]+')))
    if (w.length >= 3 && !_relleno.contains(w)) w,
};

const _relleno = {'pago', 'del', 'los', 'las', 'para', 'por', 'recibo', 'mes'};

/// Los gastos de los últimos [diasAtras] días que parecen un pago por hacer,
/// el más claro primero. Cada gasto y cada pago aparecen una sola vez.
List<CoincidenciaPago> coincidenciasPago({
  required Iterable<Movimiento> movimientos,
  required Iterable<PagoPrevisto> pagos,
  required DateTime hoy,
  Set<String> descartadas = const {},
  int diasAtras = 7,
}) {
  final h = _d(hoy);
  final desde = h.subtract(Duration(days: diasAtras));
  final candidatos = [
    for (final p in pagos)
      if (p.origen == OrigenPago.programado && p.sePuedePagar)
        if (!p.fecha.isAfter(h.add(const Duration(days: 12)))) p,
  ];
  if (candidatos.isEmpty) return const [];
  final todas = <CoincidenciaPago>[];
  for (final m in movimientos) {
    if (m.tipo != TipoMovimiento.gasto || m.programadoId != null) continue;
    final f = _d(m.fecha);
    if (f.isBefore(desde) || f.isAfter(h)) continue;
    final texto = _palabras('${m.nota} ${m.categoria}');
    for (final p in candidatos) {
      final puntos = _puntos(m, f, texto, p);
      if (puntos == null) continue;
      final c = CoincidenciaPago(movimiento: m, pago: p, puntos: puntos);
      if (descartadas.contains(c.clave)) continue;
      todas.add(c);
    }
  }
  todas.sort((a, b) => b.puntos.compareTo(a.puntos));
  final usadosMov = <String>{};
  final usadosPago = <String>{};
  final out = <CoincidenciaPago>[];
  for (final c in todas) {
    if (usadosMov.contains(c.movimiento.id)) continue;
    if (usadosPago.contains(c.pago.id)) continue;
    usadosMov.add(c.movimiento.id);
    usadosPago.add(c.pago.id);
    out.add(c);
  }
  return out;
}

/// null si no se parecen. El monto debe acercarse (20 % o S/ 2) y además
/// coincidir el nombre o la categoría; un monto exacto en fecha cercana
/// basta solo.
int? _puntos(Movimiento m, DateTime f, Set<String> texto, PagoPrevisto p) {
  final dias = f.difference(p.fecha).inDays.abs();
  if (dias > 12) return null;
  final dif = (m.monto - p.monto).abs();
  final tolerancia = p.monto * 0.2 < 2 ? 2.0 : p.monto * 0.2;
  if (dif > tolerancia + 0.001) return null;
  final exacto = dif < 0.01;
  final nombre = texto.intersection(_palabras(p.nombre)).isNotEmpty;
  final categoria =
      m.categoriaId != null && m.categoriaId == p.programado?.categoriaId;
  if (!nombre && !categoria && !(exacto && dias <= 5)) return null;
  var puntos = 0;
  if (nombre) puntos += 30;
  if (categoria) puntos += 20;
  if (exacto) puntos += 20;
  // Más cerca en monto y en fecha, mejor.
  puntos += (10 - (dif / tolerancia * 10)).round();
  puntos += 12 - dias;
  return puntos;
}

/// «¿Esto es tu luz?»: la pregunta corta para la tarjeta.
String preguntaCoincidencia(CoincidenciaPago c, String Function(double) soles) {
  final m = c.movimiento;
  final que = m.nota.trim().isNotEmpty ? m.nota.trim() : m.categoria;
  return '¿Tu gasto de ${soles(m.monto)} en $que es tu pago de '
      '${c.pago.nombre}?';
}
