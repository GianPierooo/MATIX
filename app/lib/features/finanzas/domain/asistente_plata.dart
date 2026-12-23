/// Lógica pura del asistente de primer uso de Plata (3 pasos que se pueden
/// saltar): cuentas con saldo, día de pago y los pagos fijos del mes.
library;

import 'catalogo_finanzas.dart';

/// Cuentas típicas en Perú para elegir de un toque.
const cuentasSugeridas = <(String, TipoCuenta)>[
  ('Yape', TipoCuenta.billetera),
  ('Plin', TipoCuenta.billetera),
  ('BCP', TipoCuenta.banco),
  ('Interbank', TipoCuenta.banco),
  ('BBVA', TipoCuenta.banco),
  ('Efectivo', TipoCuenta.efectivo),
];

/// Pagos fijos típicos, con su categoría de gasto sugerida.
const pagosSugeridos = <(String, String)>[
  ('Alquiler', 'Casa'),
  ('Luz', 'Servicios'),
  ('Agua', 'Servicios'),
  ('Internet', 'Servicios'),
  ('Celular', 'Servicios'),
  ('Netflix', 'Suscripciones'),
  ('Spotify', 'Suscripciones'),
];

/// Máximo de pagos fijos que pide el asistente (el resto, después).
const maxPagosAsistente = 5;

/// La próxima fecha (hoy o después) que cae en el día [dia] del mes. Si el
/// mes no tiene ese día (31 en febrero), toma el último día del mes.
DateTime proximaFechaDelDia(int dia, DateTime hoy) {
  final h = DateTime(hoy.year, hoy.month, hoy.day);
  DateTime enMes(int anio, int mes) {
    final ultimo = DateTime(anio, mes + 1, 0).day;
    return DateTime(anio, mes, dia > ultimo ? ultimo : dia);
  }

  final este = enMes(h.year, h.month);
  return este.isBefore(h) ? enMes(h.year, h.month + 1) : este;
}

/// Días que faltan para el día de pago (0 = hoy).
int diasParaPago(int dia, DateTime hoy) => proximaFechaDelDia(dia, hoy)
    .difference(DateTime(hoy.year, hoy.month, hoy.day))
    .inDays;

/// Texto corto para la tarjeta del mes: «Te pagan hoy», «mañana», «en N días».
String textoDiaPago(int dia, DateTime hoy) {
  final n = diasParaPago(dia, hoy);
  return n == 0
      ? 'Te pagan hoy'
      : n == 1
          ? 'Te pagan mañana'
          : 'Te pagan en $n días';
}

/// Si conviene ofrecer el asistente: sin cuentas activas y sin haberlo
/// terminado o saltado antes.
bool ofrecerAsistente({required List<Cuenta> cuentas, required bool hecho}) =>
    !hecho && !cuentas.any((c) => !c.archivada);

/// El saldo inicial que deja a la cuenta con [deseado] hoy, sin tocar sus
/// movimientos: deseado − lo que ya movieron (saldo actual − saldo inicial).
double saldoInicialPara(Cuenta c, double saldoActual, double deseado) {
  final movido = ((saldoActual - c.saldoInicial) * 100).round();
  return ((deseado * 100).round() - movido) / 100;
}

/// Cómo te pagan en el paso 2 del asistente.
enum ModoPago { mensual, quincena, irregular }

/// «Falta el monto de Internet y Netflix…» si algún pago fijo elegido no
/// tiene monto (antes se descartaban en silencio). null si todos lo tienen.
String? avisoPagosSinMonto(List<String> nombres) {
  if (nombres.isEmpty) return null;
  final lista = nombres.length == 1
      ? nombres.single
      : '${nombres.sublist(0, nombres.length - 1).join(', ')} y ${nombres.last}';
  return 'Falta el monto de $lista. Ponlo o quítalo con la X para seguir.';
}
