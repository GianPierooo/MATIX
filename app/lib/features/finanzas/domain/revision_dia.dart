/// Revisar en el Cierre del día lo que entró solo (bloque 2 de Plata). Puro.
///
/// Junta lo que espera una decisión (por revisar y sin categoría, de
/// cualquier día) y lo que hoy se guardó solo, para que antes de dormir
/// veas en un vistazo si todo cuadra.
library;

import 'package:flutter/foundation.dart';

import '../../../core/comandos/fechas_es.dart' show ahoraLima;
import 'captura_auto.dart';
import 'movimiento.dart';

@immutable
class RevisionDelDia {
  const RevisionDelDia({
    this.porRevisar = const [],
    this.sinCategoria = const [],
    this.guardadasHoy = const [],
    this.gastadoSoloHoy = 0,
  });

  /// Esperan que digas si se guardan (de cualquier día).
  final List<Captura> porRevisar;

  /// Ya guardadas, pero sin categoría.
  final List<Captura> sinCategoria;

  /// Entraron solas hoy y ya están anotadas (para mirar que cuadren).
  final List<Captura> guardadasHoy;

  /// Lo que suman los gastos que entraron solos hoy.
  final double gastadoSoloHoy;

  int get pendientes => porRevisar.length + sinCategoria.length;
  bool get vacia => pendientes == 0 && guardadasHoy.isEmpty;
}

bool _mismoDia(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// [hoy] es la fecha de pared de Lima. Las horas de las capturas son
/// instantes reales: se pasan a Lima antes de comparar el día.
RevisionDelDia revisionDelDia(
  Iterable<Captura> capturas,
  Iterable<Movimiento> movimientos,
  DateTime hoy,
) {
  final porRevisar = <Captura>[];
  final guardadasHoy = <Captura>[];
  var gastado = 0;
  for (final c in capturas) {
    final deHoy = _mismoDia(ahoraLima(c.cuando), hoy);
    if (c.estado == EstadoCaptura.porRevisar) {
      porRevisar.add(c);
    } else if (c.estado == EstadoCaptura.guardado && deHoy) {
      guardadasHoy.add(c);
      if (c.tipo == null || c.tipo == TipoMovimiento.gasto) {
        gastado += ((c.monto ?? 0) * 100).round();
      }
    }
  }
  return RevisionDelDia(
    porRevisar: porRevisar,
    sinCategoria: sinCategoria(capturas, movimientos),
    guardadasHoy: guardadasHoy,
    gastadoSoloHoy: gastado / 100,
  );
}

/// La frase de arriba de la tarjeta, honesta y corta.
String textoRevisionDelDia(RevisionDelDia r, String Function(double) soles) {
  final partes = <String>[];
  final n = r.guardadasHoy.length;
  if (n > 0) {
    partes.add(
      n == 1
          ? 'Hoy se anotó solo 1 movimiento'
          : 'Hoy se anotaron solos $n movimientos',
    );
    if (r.gastadoSoloHoy > 0) {
      partes.last += ', ${soles(r.gastadoSoloHoy)} en gastos';
    }
    partes.last += '.';
  }
  final p = r.porRevisar.length;
  if (p > 0) {
    partes.add(
      p == 1
          ? '1 espera que me digas si lo guardo.'
          : '$p esperan que me digas si los guardo.',
    );
  }
  final s = r.sinCategoria.length;
  if (s > 0) {
    partes.add(s == 1 ? '1 no tiene categoría.' : '$s no tienen categoría.');
  }
  if (partes.isEmpty) return 'Hoy no entró nada solo.';
  if (p == 0 && s == 0) partes.add('Todo está en orden.');
  return partes.join(' ');
}
