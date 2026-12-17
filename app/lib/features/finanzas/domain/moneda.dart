/// Soles y dólares (hoja de ruta de Plata, bloque 4; migración 0121).
///
/// Cada movimiento guarda su monto en soles (`monto`) y, si fue en dólares,
/// el monto original y el tipo de cambio de ese día: el histórico no cambia
/// aunque el dólar se mueva. Los saldos de una cuenta en dólares se llevan en
/// dólares, y los totales (y el «Hoy puedes gastar») los pasan a soles con el
/// tipo de cambio del día. Sin servidor ni IA. Puro.
library;

import 'package:flutter/foundation.dart';

enum Moneda { pen, usd }

Moneda monedaDe(String? s) =>
    (s ?? '').toUpperCase() == 'USD' ? Moneda.usd : Moneda.pen;

extension MonedaX on Moneda {
  /// Código que se guarda en la base: 'PEN' o 'USD'.
  String get codigo => this == Moneda.usd ? 'USD' : 'PEN';
  String get simbolo => this == Moneda.usd ? 'US\$' : 'S/';
  String get nombre => this == Moneda.usd ? 'Dólares' : 'Soles';
  bool get esDolar => this == Moneda.usd;
}

/// De dónde salió el tipo de cambio que se está usando.
enum FuenteCambio {
  /// Bajado hoy de internet.
  hoy,

  /// El último que se guardó (no hay internet o aún no se actualiza).
  guardado,

  /// Nunca se pudo bajar uno: un valor de referencia, solo para no dejar los
  /// totales en blanco. Se avisa siempre.
  referencia,
}

/// Valor de respaldo si el teléfono nunca pudo bajar el tipo de cambio.
const double tipoCambioReferencia = 3.75;

@immutable
class TipoCambio {
  const TipoCambio({
    required this.valor,
    required this.fecha,
    required this.fuente,
  });

  /// Soles por dólar.
  final double valor;

  /// Día (Lima) al que corresponde el valor.
  final DateTime? fecha;
  final FuenteCambio fuente;

  bool get esDeHoy => fuente == FuenteCambio.hoy;

  static const referencia = TipoCambio(
    valor: tipoCambioReferencia,
    fecha: null,
    fuente: FuenteCambio.referencia,
  );

  /// «S/ 3.745 por dólar».
  String get texto => 'S/ ${valor.toStringAsFixed(3)} por dólar';

  /// Texto corto para el widget, listo para pintar: «Dólar S/ 3.74» o, si no
  /// es el de hoy, «Dólar S/ 3.74 (de ayer)», «(del 14 dic)» o «(aprox.)».
  String corto(DateTime hoy) {
    final base = 'Dólar S/ ${valor.toStringAsFixed(2)}';
    if (fuente == FuenteCambio.hoy) return base;
    final f = fecha;
    if (f == null) return '$base (aprox.)';
    final ayer = _d(hoy).subtract(const Duration(days: 1));
    return _d(f) == ayer ? '$base (de ayer)' : '$base (del ${_dia(f)})';
  }

  /// Una línea para las tarjetas: «Dólar a S/ 3.745 hoy» o el aviso si no
  /// es el de hoy.
  String get linea => aviso ?? 'Dólar a S/ ${valor.toStringAsFixed(3)} hoy';

  /// Aviso honesto cuando no es el de hoy (null si es de hoy).
  String? get aviso => switch (fuente) {
    FuenteCambio.hoy => null,
    FuenteCambio.guardado =>
      'Sin internet: uso el tipo de cambio del ${_dia(fecha)} '
          '(S/ ${valor.toStringAsFixed(3)}).',
    FuenteCambio.referencia =>
      'Aún no pude bajar el tipo de cambio: uso S/ '
          '${valor.toStringAsFixed(2)} de referencia hasta que haya internet.',
  };
}

String _dia(DateTime? f) {
  if (f == null) return 'último día guardado';
  const meses = [
    'ene', 'feb', 'mar', 'abr', 'may', 'jun',
    'jul', 'ago', 'set', 'oct', 'nov', 'dic', //
  ];
  return '${f.day} ${meses[f.month - 1]}';
}

DateTime _d(DateTime f) => DateTime(f.year, f.month, f.day);

/// El tipo de cambio a usar hoy a partir del último guardado.
TipoCambio tipoCambioVigente({
  required double? guardado,
  required DateTime? fechaGuardado,
  required DateTime hoy,
}) {
  if (guardado == null || guardado <= 0) return TipoCambio.referencia;
  final esHoy = fechaGuardado != null && _d(fechaGuardado) == _d(hoy);
  return TipoCambio(
    valor: guardado,
    fecha: fechaGuardado,
    fuente: esHoy ? FuenteCambio.hoy : FuenteCambio.guardado,
  );
}

/// Lee los soles por dólar de la respuesta de open.er-api.com
/// (`{"result":"success","rates":{"PEN":3.74}}`) o de la de currency-api
/// (`{"usd":{"pen":3.74}}`). Null si no trae un valor razonable.
double? leerTipoCambio(Object? json) {
  if (json is! Map) return null;
  Object? v;
  final rates = json['rates'];
  if (rates is Map) v = rates['PEN'];
  final usd = json['usd'];
  if (v == null && usd is Map) v = usd['pen'];
  if (v is! num) return null;
  final d = v.toDouble();
  // Un sol por dólar fuera de 1..20 es un dato roto, no un tipo de cambio.
  return d >= 1 && d <= 20 ? d : null;
}

/// Lo que se manda al guardar un movimiento en dólares: el monto en
/// dólares y el tipo de cambio usado (el `monto` en soles va aparte).
typedef Divisa = ({Moneda moneda, double montoOriginal, double tipoCambio});

/// Cómo guardar un monto escrito en [escrita] en una cuenta (o par de
/// cuentas) que usa dólares si [cuentaEnDolares]: los soles van en `monto` y,
/// si algo es en dólares, la divisa lleva el monto en dólares y el [tc]. Así
/// una cuenta en dólares siempre suma dólares exactos, aunque escribas soles.
({double soles, Divisa? divisa}) montoAGuardar({
  required double escrito,
  required Moneda escrita,
  required bool cuentaEnDolares,
  required double tc,
}) {
  if (escrita.esDolar) {
    return (
      soles: centavos(escrito * tc),
      divisa: (moneda: Moneda.usd, montoOriginal: escrito, tipoCambio: tc),
    );
  }
  if (cuentaEnDolares) {
    return (
      soles: escrito,
      divisa: (
        moneda: Moneda.usd,
        montoOriginal: centavos(escrito / tc),
        tipoCambio: tc,
      ),
    );
  }
  return (soles: escrito, divisa: null);
}

/// Redondea a centavos.
double centavos(double v) => (v * 100).roundToDouble() / 100;

/// Pasa [monto] de [moneda] a soles con [tc].
double aSoles(double monto, Moneda moneda, double tc) =>
    moneda.esDolar ? centavos(monto * tc) : monto;

/// Pasa un saldo de cada cuenta a soles: las de dólares por [tc].
Map<String, double> saldosEnSoles(
  Map<String, double> saldos,
  Map<String, Moneda> monedas,
  double tc,
) => {
  for (final e in saldos.entries)
    e.key: aSoles(e.value, monedas[e.key] ?? Moneda.pen, tc),
};
