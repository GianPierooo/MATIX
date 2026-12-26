/// Lector de estados de cuenta y listas de movimientos (banco, tarjeta,
/// Yape exportado): cada renglón con fecha y monto se vuelve un movimiento
/// para revisar. Puro, sin red ni IA.
///
/// Reglas:
/// - un renglón cuenta si EMPIEZA con una fecha (12/03, 12-03-2026,
///   12 MAR) y trae al menos un monto con céntimos;
/// - si el renglón tiene dos montos y la tabla trae SALDO, el último es el
///   saldo: el signo sale de cómo cambió el saldo respecto del renglón
///   anterior (baja = gasto, sube = ingreso), que es lo más confiable;
/// - si no, el signo sale de la marca ('-' delante o detrás, CR/DB, cargo,
///   abono) o de palabras como abono, depósito, sueldo o devolución;
/// - montos '1,234.50', '1.234,50' y "1'234.50" valen lo mismo (`montoDe`);
/// - US$, USD o $ en el renglón (o un encabezado en dólares) = dólares;
/// - una fecha sin año toma el año que la deja más cerca de hoy sin pasarse.
library;

import '../../finanzas/domain/moneda.dart';
import '../../finanzas/domain/movimiento.dart';
import 'lector_recibo.dart' show montoDe;

/// Un movimiento leído del documento. [yaRegistrado] lo marca
/// [marcarRegistrados]: en la revisión arranca sin elegir.
class MovimientoLeido {
  const MovimientoLeido({
    required this.fecha,
    required this.descripcion,
    required this.monto,
    required this.esIngreso,
    this.moneda = Moneda.pen,
    this.yaRegistrado = false,
  });

  final DateTime fecha;
  final String descripcion;
  final double monto;
  final bool esIngreso;
  final Moneda moneda;
  final bool yaRegistrado;

  MovimientoLeido copyWith({
    DateTime? fecha,
    String? descripcion,
    double? monto,
    bool? esIngreso,
    Moneda? moneda,
    bool? yaRegistrado,
  }) => MovimientoLeido(
    fecha: fecha ?? this.fecha,
    descripcion: descripcion ?? this.descripcion,
    monto: monto ?? this.monto,
    esIngreso: esIngreso ?? this.esIngreso,
    moneda: moneda ?? this.moneda,
    yaRegistrado: yaRegistrado ?? this.yaRegistrado,
  );
}

const _mesCorto = {
  'ENE': 1, 'JAN': 1, 'FEB': 2, 'MAR': 3, 'ABR': 4, 'APR': 4, 'MAY': 5,
  'JUN': 6, 'JUL': 7, 'AGO': 8, 'AUG': 8, 'SET': 9, 'SEP': 9, 'OCT': 10,
  'NOV': 11, 'DIC': 12, 'DEC': 12,
};

final _reFechaInicio = RegExp(
  r'^\s*(\d{1,2})\s*(?:[/.\-]\s*(\d{1,2})(?:\s*[/.\-]\s*(\d{2,4}))?|\s*[\-/ ]?\s*([A-Za-z]{3})[A-Za-z]*\.?(?:[\-/]\s*(\d{2,4})|\s+(\d{4}))?)(?![\d/.\-])',
);

/// Montos con céntimos (con signo o marca de moneda opcionales). No toma
/// números sin céntimos: en un estado de cuenta son referencias o cuotas.
final _reMonto = RegExp(
  r"(?<![\w.,'])(-\s*)?(?:S/\.?|US\$|USD|\$)?\s*(-\s*)?(\d{1,3}(?:[.,'’]\d{3})+[.,]\d{2}|\d+[.,]\d{2})(?![\d.,])(\s*-)?(\s*(?:CR|DB|CRED|DEB)\b)?",
  caseSensitive: false,
);

final _reIngreso = RegExp(
  r'\b(abono|abonado|deposito|depósito|dep\.?|sueldo|haber|remuneraci[oó]n|devoluci[oó]n|reembolso|extorno|transf(?:erencia)?\.?\s*recib|recibid[oa]|pago\s+recibido|su\s+pago|pago\s+tarjeta|intereses?\s+ganad|cashback)\b',
  caseSensitive: false,
);
final _reGasto = RegExp(
  r'\b(cargo|consumo|compra|retiro|comisi[oó]n|itf|cobro|d[eé]bito|pago\s+de|pago\s+a|transf(?:erencia)?\.?\s*enviad)\b',
  caseSensitive: false,
);
final _reDolares = RegExp(r'US\$|\bUSD\b|(?<!S/)(?<![A-Z])\$', caseSensitive: false);
final _reCabeceraDolares = RegExp(r'd[oó]lares|\bUS\$|\bUSD\b', caseSensitive: false);
final _reCabeceraSoles = RegExp(r'\bsoles\b|\bS/|\bPEN\b', caseSensitive: false);
final _rePalabrasEstado = RegExp(
  r'estado\s+de\s+cuenta|movimientos|saldo\s+(?:anterior|inicial|final|disponible|contable)|cargos?\s*/\s*abonos?|fecha\s+(?:de\s+)?(?:operaci[oó]n|proceso|valor)|detalle\s+de\s+(?:consumos|movimientos)',
  caseSensitive: false,
);

/// ¿El texto es un estado de cuenta o una lista de movimientos? Hace falta
/// al menos 3 renglones con fecha y monto, y además una pista (las palabras
/// de un estado de cuenta) o 5 o más renglones así.
bool pareceEstadoDeCuenta(String texto, DateTime hoy) {
  final n = movimientosDeTexto(texto, hoy).length;
  if (n < 3) return false;
  return n >= 5 || _rePalabrasEstado.hasMatch(texto);
}

/// Los movimientos del documento, en el orden en que aparecen. Hasta 500.
List<MovimientoLeido> movimientosDeTexto(String texto, DateTime hoy) {
  final lineas = [
    for (final l in texto.split(RegExp(r'\r?\n')))
      if (l.trim().isNotEmpty) l.trim(),
  ];
  final cabecera = lineas.take(20).join('\n');
  final enDolares = _reCabeceraDolares.hasMatch(cabecera) &&
      !_reCabeceraSoles.hasMatch(cabecera);
  final conSaldo = RegExp(r'\bsaldo\b', caseSensitive: false).hasMatch(texto);

  final out = <MovimientoLeido>[];
  double? saldoPrevio = _saldoInicial(lineas);
  for (final linea in lineas) {
    final f = _reFechaInicio.firstMatch(linea);
    if (f == null) continue;
    final fecha = _fecha(f, hoy);
    if (fecha == null) continue;
    var resto = linea.substring(f.end);
    // Fecha de proceso o valor justo después de la de operación.
    final f2 = _reFechaInicio.firstMatch(resto);
    if (f2 != null && _fecha(f2, hoy) != null) resto = resto.substring(f2.end);

    final montos = _reMonto.allMatches(resto).toList();
    if (montos.isEmpty) continue;
    final valores = [for (final m in montos) montoDe(m[3]) ?? 0];

    final primero = montos.first;
    var descripcion = resto
        .substring(0, primero.start)
        .replaceAll(RegExp(r'\s{2,}'), ' ')
        .replaceAll(RegExp(r'^[\s\-–|:]+|[\s\-–|:]+$'), '')
        .trim();
    if (descripcion.isEmpty) descripcion = 'Movimiento';

    final monto = valores.first.abs();
    if (monto <= 0) continue;
    double? saldo;
    if (conSaldo && valores.length >= 2) saldo = valores.last;

    bool? ingreso;
    if (saldo != null && saldoPrevio != null) {
      final cambio = saldo - saldoPrevio;
      if ((cambio.abs() - monto).abs() < 0.015) ingreso = cambio > 0;
    }
    ingreso ??= _signo(primero, linea);
    if (saldo != null) saldoPrevio = saldo;

    final moneda =
        _reDolares.hasMatch(linea) && !linea.contains('S/') || (enDolares && !linea.contains('S/'))
            ? Moneda.usd
            : Moneda.pen;
    out.add(MovimientoLeido(
      fecha: fecha,
      descripcion: descripcion,
      monto: double.parse(monto.toStringAsFixed(2)),
      esIngreso: ingreso,
      moneda: moneda,
    ));
    if (out.length == 500) break;
  }
  return out;
}

/// Saldo anterior / inicial impreso antes de la tabla, para leer el signo
/// del primer renglón por el cambio de saldo.
double? _saldoInicial(List<String> lineas) {
  final re = RegExp(r'saldo\s+(?:anterior|inicial)', caseSensitive: false);
  for (final l in lineas) {
    if (!re.hasMatch(l) || _reFechaInicio.hasMatch(l)) continue;
    final ms = _reMonto.allMatches(l).toList();
    if (ms.isNotEmpty) {
      final v = montoDe(ms.last[3]);
      final neg = ms.last[1] != null || ms.last[2] != null || ms.last[4] != null;
      return v == null ? null : (neg ? -v : v);
    }
  }
  return null;
}

bool _signo(RegExpMatch m, String linea) {
  final marcaNegativa = m[1] != null || m[2] != null || m[4] != null;
  final marca = m[5]?.trim().toUpperCase();
  if (marca != null) return marca.startsWith('CR');
  if (marcaNegativa) return false;
  if (_reIngreso.hasMatch(linea)) return true;
  if (_reGasto.hasMatch(linea)) return false;
  // Sin pista: casi todo en un estado de cuenta es gasto.
  return false;
}

DateTime? _fecha(RegExpMatch m, DateTime hoy) {
  final dia = int.parse(m[1]!);
  int? mes;
  String? anioTxt;
  if (m[2] != null) {
    mes = int.parse(m[2]!);
    anioTxt = m[3];
  } else {
    mes = _mesCorto[m[4]!.toUpperCase().substring(0, 3)];
    anioTxt = m[5] ?? m[6];
  }
  if (mes == null || mes < 1 || mes > 12 || dia < 1 || dia > 31) return null;
  if (anioTxt != null) {
    var a = int.parse(anioTxt);
    if (a < 100) a += 2000;
    final f = DateTime(a, mes, dia);
    return f.month == mes ? f : null;
  }
  // Sin año: el más cercano a hoy que no quede en el futuro.
  var f = DateTime(hoy.year, mes, dia);
  if (f.month != mes) return null;
  if (f.isAfter(DateTime(hoy.year, hoy.month, hoy.day).add(const Duration(days: 1)))) {
    f = DateTime(hoy.year - 1, mes, dia);
  }
  return f;
}

/// Marca como ya registrados los leídos que coinciden con un movimiento que
/// ya está en Finanzas: mismo tipo, mismo monto (en su moneda) y a dos días
/// o menos. Cada movimiento existente empareja con uno solo.
List<MovimientoLeido> marcarRegistrados(
  List<MovimientoLeido> leidos,
  List<Movimiento> existentes,
) {
  final usados = <int>{};
  return [
    for (final l in leidos)
      () {
        for (var i = 0; i < existentes.length; i++) {
          if (usados.contains(i)) continue;
          final e = existentes[i];
          if (e.tipo.esTransferencia) continue;
          if (e.tipo.esIngreso != l.esIngreso) continue;
          final montoE = l.moneda.esDolar
              ? (e.enDolares ? e.montoOriginal! : null)
              : (e.enDolares ? null : e.monto);
          if (montoE == null || (montoE - l.monto).abs() > 0.009) continue;
          final dias = DateTime(e.fecha.year, e.fecha.month, e.fecha.day)
              .difference(l.fecha)
              .inDays
              .abs();
          if (dias > 2) continue;
          usados.add(i);
          return l.copyWith(yaRegistrado: true);
        }
        return l;
      }(),
  ];
}
