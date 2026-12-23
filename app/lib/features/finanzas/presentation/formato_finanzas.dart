import 'dart:async';

import 'package:intl/intl.dart';

import '../../../api/matix_client.dart';
import '../data/movimientos_repository.dart';
import '../domain/moneda.dart';

final NumberFormat _montoFmt = NumberFormat('#,##0.00');

/// Formatea un monto en soles: `S/ 1,234.50`. Siempre con dos decimales.
String montoSoles(double monto) => 'S/ ${_montoFmt.format(monto.abs())}';

/// Saldo o balance con su signo si es negativo: `− S/ 50.00` o `S/ 50.00`.
/// Para «Te queda» y el balance (un negativo sin signo engaña).
String solesConSigno(double monto) =>
    monto < 0 ? '− ${montoSoles(monto)}' : montoSoles(monto);

/// Un monto en su moneda: `S/ 1,234.50` o `US\$ 25.00` (bloque 4).
String montoMoneda(double monto, Moneda moneda) =>
    moneda.esDolar ? 'US\$ ${_montoFmt.format(monto.abs())}' : montoSoles(monto);

/// Monto de un movimiento para la lista: en dólares, «US\$ 25.00 (S/ 93.75)».
String montoDeMovimiento(double soles, Moneda moneda, double? original) =>
    moneda.esDolar && original != null
        ? '${montoMoneda(original, moneda)} (${montoSoles(soles)})'
        : montoSoles(soles);

/// Como [montoSoles] pero con signo explícito (`+ S/ 100.00` / `− S/ 50.00`),
/// para la lista de movimientos y el balance.
String montoConSigno(double monto, {required bool esIngreso}) {
  final signo = esIngreso ? '+ ' : '− ';
  return '$signo${montoSoles(monto)}';
}

/// Frase para Gian cuando algo falla: nunca el texto técnico de la excepción
/// (SocketException, PostgrestException…). [accion] completa «No pude …».
String errorLegible(Object e, {String accion = 'guardarlo'}) {
  if (e is MovimientoNoEncontrado) return e.toString();
  if (e is MatixApiException) return e.message;
  final t = e.toString();
  final sinRed = e is TimeoutException ||
      t.contains('SocketException') ||
      t.contains('ClientException') ||
      t.contains('Failed host lookup') ||
      t.contains('Connection');
  return sinRed
      ? 'No pude $accion: parece que no hay internet. Inténtalo otra vez en un rato.'
      : 'No pude $accion. Inténtalo otra vez.';
}
