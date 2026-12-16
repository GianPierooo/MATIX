/// Cuadrar el saldo de una cuenta con un toque (bloque 2 de Plata). Puro.
///
/// Dices cuánto hay de verdad y Matix calcula la diferencia. Puedes
/// anotarla como un gasto o ingreso sin detalle (lo que se te pasó anotar)
/// o solo corregir el saldo (cambia el saldo inicial; la historia queda).
library;

import 'package:flutter/foundation.dart';

import 'catalogo_finanzas.dart';
import 'movimiento.dart';

@immutable
class Cuadre {
  const Cuadre(this.diferencia, {this.tarjeta = false});

  /// Lo real menos lo que dice Matix (en una tarjeta el saldo es −deuda).
  final double diferencia;
  final bool tarjeta;

  bool get cuadra => diferencia.abs() < 0.005;
  double get monto => diferencia.abs();

  /// Qué se anotaría para cuadrar, o null si no hay nada que anotar. En una
  /// tarjeta que debe menos falta un pago (una transferencia que no se
  /// adivina): ahí solo se corrige el saldo.
  TipoMovimiento? get tipoAnotar {
    if (cuadra) return null;
    if (diferencia < 0) return TipoMovimiento.gasto;
    return tarjeta ? null : TipoMovimiento.ingreso;
  }
}

/// [real] es lo que tienes (o, en una tarjeta, lo que debes, en positivo).
Cuadre cuadreDe(Cuenta c, {required double enApp, required double real}) {
  final realSaldo = c.esTarjeta ? -real.abs() : real;
  final dif = ((realSaldo - enApp) * 100).round() / 100;
  return Cuadre(dif, tarjeta: c.esTarjeta);
}

/// La explicación de la diferencia, en una línea.
String textoCuadre(Cuadre q, String Function(double) soles) {
  if (q.cuadra) return 'Cuadra. No falta anotar nada.';
  final d = soles(q.monto);
  if (q.tarjeta) {
    return q.diferencia < 0
        ? 'Debes $d más de lo que dice Matix: faltan compras por anotar.'
        : 'Debes $d menos de lo que dice Matix: falta anotar un pago.';
  }
  return q.diferencia < 0
      ? 'Tienes $d menos de lo que dice Matix: faltan gastos por anotar.'
      : 'Tienes $d más de lo que dice Matix: falta un ingreso por anotar.';
}

/// Nota y etiqueta del movimiento de cuadre, para reconocerlo después.
const notaCuadre = 'Cuadre de saldo';
const etiquetaCuadre = 'cuadre';
