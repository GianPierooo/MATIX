/// Lector local de recibos y capturas de Yape/Plin: convierte el texto que
/// ML Kit sacó de la foto en un [ReciboPropuesto]. Puro, sin red ni IA.
///
/// Las reglas del recibo vienen del lector de Raztrea
/// (`app/services/receipt_reader.py`), portadas a Dart sin Tesseract:
/// - el total es el monto con etiqueta TOTAL (IMPORTE TOTAL / TOTAL A PAGAR
///   pesan más que un TOTAL suelto y el último gana); SUBTOTAL, OP.
///   GRAVADA, IGV, DESCUENTO, etc. nunca son el total;
/// - las cifras van en columna o en la misma línea que su etiqueta;
/// - sin etiqueta, el mayor monto con céntimos impreso solo en su línea;
/// - base + IGV = total: la cifra que falte se completa y, si las tres
///   están impresas y no cuadran, se avisa;
/// - el RUC del emisor (no el del cliente), con su dígito verificador;
/// - fecha de emisión y comercio (primera línea que parezca un nombre).
library;

import '../../finanzas/domain/captura_rapida.dart' show categoriaDeTexto;
import '../../finanzas/domain/catalogo_finanzas.dart';
import '../../finanzas/domain/movimiento.dart';
import 'recibo_propuesto.dart';

/// Lee [texto]. Con [arbol] y [cuentas] sugiere categoría y cuenta; [hoy]
/// (día de Lima) sirve para fechas sin año y para no aceptar fechas futuras.
ReciboPropuesto leerRecibo(
  String texto, {
  ArbolCategorias? arbol,
  List<Cuenta> cuentas = const [],
  DateTime? hoy,
}) {
  final lineas = _lineas(texto);
  if (lineas.isEmpty) return _vacia;
  final dia = hoy ?? DateTime.now();
  return _leerYape(lineas, arbol, cuentas, dia) ??
      _leerBoleta(lineas, arbol, cuentas, dia) ??
      _vacia;
}

const ReciboPropuesto _vacia = ReciboPropuesto(
  origen: OrigenRecibo.nada,
  avisos: ['No reconocí un recibo ni una captura de Yape o Plin. Llénalo a mano.'],
);

// ── Texto ───────────────────────────────────────────────────────────────────

List<String> _lineas(String texto) => [
  for (final l in texto.split(RegExp(r'\r?\n')))
    if (l.replaceAll(' ', ' ').trim().isNotEmpty)
      l.replaceAll(' ', ' ').replaceAll(RegExp(r'\s+'), ' ').trim(),
];

/// Minúsculas y sin tildes, MISMA longitud que el original (para cortar el
/// original con los índices de un match sobre el plano).
String _plano(String s) {
  const con = 'áéíóúüñÁÉÍÓÚÜÑ';
  const sin = 'aeiouunaeiouun';
  final b = StringBuffer();
  for (final ch in s.split('')) {
    final i = con.indexOf(ch);
    b.write(i >= 0 ? sin[i] : ch.toLowerCase());
  }
  return b.toString();
}

// ── Montos (parse_amount de Raztrea) ──────────────────────────────────────

/// Un monto como lo imprimen los comprobantes peruanos: '1,180.00',
/// '1.180,00', 'S/ 1 180.00', "1'180.00" y '1180' son 1180. Una sola marca
/// seguida de exactamente tres dígitos agrupa miles ('1,180' es 1180).
double? montoDe(String? valor) {
  if (valor == null || valor.trim().isEmpty) return null;
  final texto = valor
      .replaceAll(RegExp(r'S/\.?|US\$|USD|PEN|SOLES|\$', caseSensitive: false), ' ')
      .trim();
  var negativo = texto.startsWith('-') || (texto.startsWith('(') && texto.endsWith(')'));
  String token;
  if (RegExp(r"^[-(]?\s*\d[\d.,' ’]*\)?$").hasMatch(texto)) {
    token = texto.replaceAll(RegExp(r"[\s'’()-]"), '');
  } else {
    final m = RegExp(r"\d{1,3}(?:[.,'’]\d{3})+(?:[.,]\d{1,4})?|\d+(?:[.,]\d{1,4})?")
        .firstMatch(texto);
    if (m == null) return null;
    token = m.group(0)!.replaceAll(RegExp(r"['’]"), '');
    negativo = texto.substring(0, m.start).trimRight().endsWith('-');
  }
  final n = _numeroDeToken(token);
  if (n == null) return null;
  return negativo ? -n : n;
}

/// La última de dos marcas distintas es la decimal ('1,180.00'); una marca
/// repetida agrupa miles; una coma sola antes de tres dígitos agrupa miles.
double? _numeroDeToken(String token) {
  var t = token.replaceAll(RegExp(r'^[.,]+|[.,]+$'), '');
  if (t.isEmpty) return null;
  final punto = t.lastIndexOf('.'), coma = t.lastIndexOf(',');
  String? decimal;
  if (punto >= 0 && coma >= 0) {
    decimal = punto > coma ? '.' : ',';
  } else if (punto >= 0 || coma >= 0) {
    final marca = punto >= 0 ? '.' : ',';
    final partes = t.split(marca);
    final agrupa = marca == ',' && partes.last.length == 3;
    decimal = partes.length > 2 || agrupa ? null : marca;
  }
  if (decimal != null) {
    final i = t.lastIndexOf(decimal);
    t = '${t.substring(0, i).replaceAll(RegExp(r'[.,]'), '')}.${t.substring(i + 1)}';
  } else {
    t = t.replaceAll(RegExp(r'[.,]'), '');
  }
  return double.tryParse(t);
}

double _r2(double v) => double.parse(v.toStringAsFixed(2));

bool _cerca(double v, double objetivo) {
  final tol = (objetivo.abs() * 0.005) > 0.05 ? objetivo.abs() * 0.005 : 0.05;
  return (v - objetivo).abs() <= tol;
}

// ── Etiquetas del resumen ────────────────────────────────────────────────────

final _reMontoEnTexto = RegExp(
  r"S/\.?\s*\d{1,3}(?:\s\d{3})+(?:[.,]\d{1,4})?(?!\d)"
  r"|\d{1,3}(?:[.,'’]\d{3})+(?:[.,]\d{1,4})?(?!\d)|\d+(?:[.,]\d{1,4})?(?!\d)",
  caseSensitive: false,
);
final _reSubtotal = RegExp(
  r'\b(?:SUB\s*-?\s*TOTAL|OP\.?\s*GRAVADAS?|OPERACI[OÓ]N(?:ES)?\s+GRAVADAS?|TOTAL\s+GRAVADO'
  r'|GRAVADAS?|VALOR\s+(?:DE\s+)?VENTA|BASE\s+IMPONIBLE)\b',
  caseSensitive: false,
);
final _reIgv = RegExp(r'\bI\.?\s*G\.?\s*V\b|\bIMPUESTO\b|\bTAX\b', caseSensitive: false);
final _reTotal = RegExp(
  r'\b(IMPORTE\s+TOTAL|TOTAL\s+A\s+PAGAR|TOTAL\s+VENTA|TOTAL\s+GENERAL|MONTO\s+TOTAL'
  r'|TOTAL\s+PAGADO|TOTAL)\b',
  caseSensitive: false,
);
final _reNoTotal = RegExp(
  r'SUB\s*-?\s*TOTAL|GRAVAD|INAFECT|EXONERAD|GRATUIT|DESCUENTO|DSCTO|ANTICIPO|\bISC\b|PERCEP'
  r'|DETRAC|RETENC|TOTAL\s+DE\s+(?:ITEMS|ÍTEMS|PRODUCTOS|UNIDADES|ART)|\bCANT|VALOR\s+VENTA',
  caseSensitive: false,
);

/// ('total'|'subtotal'|'igv', prioridad) de una línea de resumen.
(String, int)? _etiqueta(String linea) {
  final up = linea.toUpperCase();
  if (up.startsWith('SON') || (up.contains('%') && !_reIgv.hasMatch(up))) return null;
  if (_reSubtotal.hasMatch(up)) return ('subtotal', 1);
  if (_reIgv.hasMatch(up) && !RegExp(r'INCLU|INC\.').hasMatch(up)) return ('igv', 1);
  final m = _reTotal.firstMatch(up);
  if (m == null || _reNoTotal.hasMatch(up)) return null;
  return ('total', m.group(1)!.trim() != 'TOTAL' ? 2 : 1);
}

/// Montos de una línea; el porcentaje de una etiqueta (IGV 18%) no cuenta.
List<double> _montosDeLinea(String linea, bool conEtiqueta) {
  var t = linea.replaceAll(RegExp(r'\d+(?:[.,]\d+)?\s*%'), ' ');
  if (conEtiqueta && t.contains(':')) t = t.substring(t.indexOf(':') + 1);
  return [
    for (final m in _reMontoEnTexto.allMatches(t))
      ?montoDe(m.group(0)),
  ];
}

bool _esLineaDeMonto(String l) =>
    RegExp(r"^(?:S/\.?|PEN)?\s*[\d.,' ]+$", caseSensitive: false).hasMatch(l.trim());

/// Un monto con céntimos, como se imprimen los totales.
bool _esMontoConCentimos(String l) {
  final v = l.trim();
  if (RegExp(r'^S/', caseSensitive: false).hasMatch(v)) {
    return RegExp(r'^S/\.?\s*\d[\d.,]*$', caseSensitive: false).hasMatch(v);
  }
  return RegExp(r'^(?:\d{1,3}(?:,\d{3})*\.\d{2,4}|\d+\.\d{2,4}|\d{1,3}(?:\.\d{3})*,\d{2}|\d+,\d{2})$')
      .hasMatch(v);
}

/// Total, base e IGV, cada uno con su etiqueta. La cifra está en la línea de
/// la etiqueta, en la siguiente, o en columna tras una tanda de etiquetas.
Map<String, double> _resumen(List<String> lineas) {
  final hallado = <String, (int, double)>{};
  void guardar((String, int) e, double v) {
    final previo = hallado[e.$1];
    if (previo == null || e.$2 >= previo.$1) hallado[e.$1] = (e.$2, v);
  }

  var pendientes = <(String, int)>[];
  for (final l in lineas) {
    final e = _etiqueta(l);
    final montos = _montosDeLinea(l, e != null);
    if (e != null && montos.isNotEmpty) {
      guardar(e, montos.last);
      pendientes = [];
    } else if (e != null) {
      pendientes.add(e);
    } else if (pendientes.isNotEmpty && montos.length == 1 && _esLineaDeMonto(l)) {
      guardar(pendientes.removeAt(0), montos.first);
    } else if (pendientes.isNotEmpty &&
        !RegExp(r'^(?:S/\.?|PEN|SOLES|:)$', caseSensitive: false).hasMatch(l)) {
      pendientes = [];
    }
  }
  return {for (final e in hallado.entries) e.key: e.value.$2};
}

// ── RUC ──────────────────────────────────────────────────────────────────────

final _reRucEtiquetado = RegExp(
  r'R\.?\s*U\.?\s*C\.?\s*(?:N\s*[°º.o]\s*)?[:#.]?\s*(\d{11}|\d{2}[\s-]?\d{8}[\s-]?\d)(?!\d)',
  caseSensitive: false,
);
final _reCliente = RegExp(
  r'CLIENTE|SE[ÑN]OR|ADQUIRIENTE|DESTINATARIO|COMPRADOR|USUARIO',
  caseSensitive: false,
);

/// Dígito verificador de SUNAT.
bool rucValido(String v) {
  if (!RegExp(r'^(?:10|15|16|17|20)\d{9}$').hasMatch(v)) return false;
  const pesos = [5, 4, 3, 2, 7, 6, 5, 4, 3, 2];
  var suma = 0;
  for (var i = 0; i < 10; i++) {
    suma += int.parse(v[i]) * pesos[i];
  }
  var dv = 11 - suma % 11;
  if (dv == 10) dv = 0;
  if (dv == 11) dv = 1;
  return dv == int.parse(v[10]);
}

/// El RUC del emisor: el primero que no es del cliente, mejor si es válido.
/// Uno etiquetado que no pasa el verificador igual se ofrece (corregir un
/// dígito es más fácil que escribir once).
String? _rucEmisor(List<String> lineas) {
  final etiquetados = <(String, bool)>[], sueltos = <(String, bool)>[];
  for (var i = 0; i < lineas.length; i++) {
    final l = lineas[i];
    final previa = i > 0 ? lineas[i - 1] : '';
    final esCliente = _reCliente.hasMatch(l) ||
        (_reCliente.hasMatch(previa) && !RegExp(r'\d{8}').hasMatch(previa));
    for (final m in _reRucEtiquetado.allMatches(l)) {
      final d = m.group(1)!.replaceAll(RegExp(r'\D'), '');
      if (d.length == 11) etiquetados.add((d, esCliente));
    }
    for (final m in RegExp(r'(?<!\d)((?:10|15|16|17|20)\d{9})(?!\d)').allMatches(l)) {
      sueltos.add((m.group(1)!, esCliente));
    }
  }
  for (final grupo in [
    [for (final (r, c) in etiquetados) if (!c && rucValido(r)) r],
    [for (final (r, c) in sueltos) if (!c && rucValido(r)) r],
    [for (final (r, c) in etiquetados) if (!c) r],
    [for (final (r, _) in [...etiquetados, ...sueltos]) if (rucValido(r)) r],
    [for (final (r, _) in etiquetados) r],
  ]) {
    if (grupo.isNotEmpty) return grupo.first;
  }
  return null;
}

// ── Fechas ───────────────────────────────────────────────────────────────────

const _meses = {
  'ENE': 1, 'FEB': 2, 'MAR': 3, 'ABR': 4, 'MAY': 5, 'JUN': 6, 'JUL': 7,
  'AGO': 8, 'SET': 9, 'SEP': 9, 'OCT': 10, 'NOV': 11, 'DIC': 12, 'JAN': 1,
  'APR': 4, 'AUG': 8, 'DEC': 12,
};

DateTime? _fechaSegura(int anio, int mes, int dia) {
  if (anio < 2000 || anio > 2100 || mes < 1 || mes > 12 || dia < 1) return null;
  final f = DateTime(anio, mes, dia);
  return f.month == mes ? f : null;
}

/// 2025-06-24, 24/06/2025, 24-06-2025, 24.06.2025, 24/06/25 y 24 de junio
/// de 2025.
DateTime? fechaDe(String valor) {
  final t = _plano(valor).toUpperCase();
  var m = RegExp(r'(?<!\d)(\d{4})-(\d{1,2})-(\d{1,2})(?!\d)').firstMatch(t);
  if (m != null) {
    return _fechaSegura(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
  }
  m = RegExp(r'(?<![\d.,])(\d{1,2})([/.-])(\d{1,2})\2(\d{4}|\d{2})(?![\d.,]\d)').firstMatch(t);
  if (m != null && (m[4]!.length == 4 || m[2] == '/')) {
    final a = int.parse(m[4]!);
    return _fechaSegura(a > 99 ? a : 2000 + a, int.parse(m[3]!), int.parse(m[1]!));
  }
  m = RegExp(
    r'(?<!\d)(\d{1,2})\s*(?:DE\s+|[-/ ])?([A-Z]{3})[A-Z]*\.?,?\s*(?:DE\s+|DEL\s+|[-/ ])?(\d{4})(?!\d)',
  ).firstMatch(t);
  if (m != null && _meses.containsKey(m[2])) {
    return _fechaSegura(int.parse(m[3]!), _meses[m[2]]!, int.parse(m[1]!));
  }
  return null;
}

DateTime? _fechaEmision(List<String> lineas) {
  const etiquetas = ['FECHA EMISION', 'FECHA DE EMISION', 'F. EMISION', 'FECHA:'];
  for (var i = 0; i < lineas.length; i++) {
    final up = _plano(lineas[i]).toUpperCase();
    if (!etiquetas.any(up.contains)) continue;
    for (final c in lineas.skip(i).take(4)) {
      final f = fechaDe(c);
      if (f != null) return f;
    }
  }
  for (final l in lineas) {
    final f = fechaDe(l);
    if (f != null) return f;
  }
  return null;
}

/// "01:23 p. m." / "13:05" → "13:23" / "13:05".
String? horaDe(String texto) {
  final m = RegExp(r'(?<!\d)(\d{1,2}):(\d{2})(?::\d{2})?\s*([ap])?\.?\s*(m\.?)?', caseSensitive: false)
      .firstMatch(texto);
  if (m == null) return null;
  var h = int.parse(m[1]!);
  final mm = int.parse(m[2]!);
  final mer = m[3]?.toLowerCase();
  if (mer != null && m[4] == null) return null; // «a» suelta no es meridiano
  if (mer == 'p' && h < 12) h += 12;
  if (mer == 'a' && h == 12) h = 0;
  if (h > 23 || mm > 59) return null;
  return '${h.toString().padLeft(2, '0')}:${mm.toString().padLeft(2, '0')}';
}

// ── Comercio ─────────────────────────────────────────────────────────────────

final _reSerie = RegExp(r'\b[FBE][A-Z0-9]{3}\s*-\s*\d{1,8}\b', caseSensitive: false);

bool _pareceNombre(String l) {
  final up = _plano(l).toUpperCase();
  if (l.length < 4 || !RegExp(r'[A-Za-zÁÉÍÓÚÑáéíóúñ]').hasMatch(l)) return false;
  if (l.contains(':') || _reSerie.hasMatch(l)) return false;
  if (RegExp(r'R\.?\s*U\.?\s*C\b').hasMatch(up)) return false;
  if (RegExp(r'^(BOLETA|FACTURA|TICKET|COTIZ|NOTA DE|COMPROBANTE|REPRESENTACION|DIRECCION|SUCURSAL|TELEFONO|TELF|EMAIL|CLIENTE|EMISOR|FECHA|AV\.?\s|AV\.|JR\.?\s|CAL\.?\s|CALLE\s|MZ\.?\s)')
      .hasMatch(up)) {
    return false;
  }
  if (RegExp(r'\d{5,}').hasMatch(l)) return false; // teléfonos, números de serie
  return fechaDe(l) == null;
}

String? _comercio(List<String> lineas) {
  for (final l in lineas.take(25)) {
    if (_pareceNombre(l)) return l;
  }
  return null;
}

/// Razones sociales que no dicen la marca que Gian reconoce.
const _marcas = {
  'supermercados peruanos': 'Plaza Vea',
  'hipermercados tottus': 'Tottus',
  'tiendas tambo': 'Tambo',
  'cencosud retail peru': 'Wong',
  'inretail pharma': 'Inkafarma',
  'farmacias peruanas': 'Mifarma',
  'tiendas por departamento ripley': 'Ripley',
  'saga falabella': 'Saga Falabella',
  'tiendas peruanas': 'Oechsle',
  'homecenters peruanos': 'Promart',
  'sodimac peru': 'Sodimac',
  'mass': 'Mass',
};

/// "TIENDAS TAMBO S.A.C." → "Tambo"; "POLLERIA EL REY S.A.C." → "Polleria El Rey".
String bonitoComercio(String crudo) {
  final p = _plano(crudo);
  for (final e in _marcas.entries) {
    if (p.contains(e.key)) return e.value;
  }
  var t = crudo
      .replaceAll(
        RegExp(r'\b(S\.?\s?A\.?\s?C\.?|S\.?\s?A\.?\s?A\.?|S\.?\s?A\.?|E\.?\s?I\.?\s?R\.?\s?L\.?|S\.?\s?R\.?\s?L\.?)(?=\s|$|\.)\.?',
            caseSensitive: false),
        '',
      )
      .replaceAll(RegExp(r'[\s.,-]+$'), '')
      .trim();
  if (t.isEmpty) t = crudo.trim();
  if (t == t.toUpperCase()) {
    t = t
        .toLowerCase()
        .split(' ')
        .map((w) => w.isEmpty ? w : w[0].toUpperCase() + w.substring(1))
        .join(' ');
  }
  return t;
}

// ── Cuenta y categoría ───────────────────────────────────────────────────────

Cuenta? _cuentaPorNombre(List<Cuenta> cuentas, String clave) {
  for (final c in cuentas) {
    if (!c.archivada && normalizarTexto(c.nombre).contains(clave)) return c;
  }
  return null;
}

Cuenta? _unicaDeTipo(List<Cuenta> cuentas, TipoCuenta tipo) {
  final de = cuentas.where((c) => !c.archivada && c.tipo == tipo).toList();
  return de.length == 1 ? de.first : null;
}

/// Cómo se pagó un recibo: tarjeta, Yape/Plin o efectivo, si lo dice.
Cuenta? _cuentaDeRecibo(String plano, List<Cuenta> cuentas) {
  if (RegExp(r'\b(visa|mastercard|master card|amex|tarjeta|credito|debito)\b').hasMatch(plano)) {
    return _unicaDeTipo(cuentas, TipoCuenta.tarjeta);
  }
  if (RegExp(r'\byape\b').hasMatch(plano)) return _cuentaPorNombre(cuentas, 'yape');
  if (RegExp(r'\bplin\b').hasMatch(plano)) return _cuentaPorNombre(cuentas, 'plin');
  if (RegExp(r'\befectivo\b').hasMatch(plano)) {
    return _unicaDeTipo(cuentas, TipoCuenta.efectivo);
  }
  return null;
}

CategoriaFin? _categoria(ArbolCategorias? arbol, List<String> textos, TipoMovimiento tipo) {
  if (arbol == null) return null;
  for (final t in textos) {
    if (t.trim().isEmpty) continue;
    final c = categoriaDeTexto(t, arbol, tipo);
    if (c != null) return c;
  }
  return null;
}

// ── Boleta / factura ─────────────────────────────────────────────────────────

final _reDocumento = RegExp(
  r'\b(BOLETA|FACTURA|TICKET|COMPROBANTE|NOTA DE VENTA|R\.?\s*U\.?\s*C|I\.?\s*G\.?\s*V|VUELTO|OP\.?\s*GRAVADA)\b',
  caseSensitive: false,
);

ReciboPropuesto? _leerBoleta(
  List<String> lineas,
  ArbolCategorias? arbol,
  List<Cuenta> cuentas,
  DateTime hoy,
) {
  final res = _resumen(lineas);
  final texto = lineas.join('\n');
  final ruc = _rucEmisor(lineas);
  final esDocumento = _reDocumento.hasMatch(texto) || ruc != null;
  var total = res['total'];
  // Sin TOTAL etiquetado, el mayor monto con céntimos solo en su línea; pero
  // solo si el texto ya parece un comprobante (si no, es cualquier cosa).
  if (total == null && esDocumento) {
    final sueltos = [
      for (final l in lineas)
        if (_esMontoConCentimos(l)) montoDe(l),
    ].whereType<double>();
    if (sueltos.isNotEmpty) total = sueltos.reduce((a, b) => a > b ? a : b);
  }
  if (!esDocumento && res.isEmpty) return null;

  var subtotal = res['subtotal'], igv = res['igv'];
  bool? cuadra;
  final avisos = <String>[];
  if (total != null && subtotal != null && igv != null) {
    cuadra = _cerca(subtotal + igv, total);
    if (!cuadra) {
      avisos.add('El subtotal más el IGV (S/ ${(subtotal + igv).toStringAsFixed(2)}) '
          'no da el total (S/ ${total.toStringAsFixed(2)}). Revisa el monto.');
    }
  }
  // base + IGV = total: la que falta sale de las otras dos.
  if (total == null && subtotal != null && igv != null) total = subtotal + igv;
  if (igv == null && total != null && subtotal != null && total >= subtotal) {
    igv = total - subtotal;
  }
  if (subtotal == null && total != null && igv != null && total >= igv) {
    subtotal = total - igv;
  }
  if (total != null && total <= 0) total = null;
  if (total == null) avisos.add('No encontré el total. Escríbelo.');

  var fecha = _fechaEmision(lineas);
  if (fecha != null && fecha.isAfter(hoy)) {
    avisos.add('La fecha del recibo parece futura; revísala.');
  }
  final crudo = _comercio(lineas);
  final comercio = crudo == null ? null : bonitoComercio(crudo);
  final cat = _categoria(arbol, [
    ?comercio,
    ?crudo,
    lineas.take(12).join(' '),
  ], TipoMovimiento.gasto);
  return ReciboPropuesto(
    origen: OrigenRecibo.recibo,
    monto: total == null ? null : _r2(total),
    fecha: fecha,
    hora: _horaEnLineas(lineas),
    comercio: comercio,
    categoria: cat?.nombre,
    categoriaId: cat?.id,
    cuentaId: _cuentaDeRecibo(_plano(texto), cuentas)?.id,
    ruc: ruc,
    subtotal: subtotal == null ? null : _r2(subtotal),
    igv: igv == null ? null : _r2(igv),
    cuadra: cuadra,
    avisos: avisos,
  );
}

String? _horaEnLineas(List<String> lineas) {
  for (final l in lineas) {
    if (RegExp(r'\d{1,2}:\d{2}').hasMatch(l)) {
      final h = horaDe(l);
      if (h != null) return h;
    }
  }
  return null;
}

// ── Yape / Plin ──────────────────────────────────────────────────────────────

final _reEnvie = RegExp(r'\b(yapeaste|plineaste|enviaste|pagaste|transferiste)\b');
final _reRecibi = RegExp(
  r'\b(te\s+yapeo|te\s+yapearon|te\s+plineo|te\s+plinearon|recibiste|te\s+envio|te\s+pago|yape\s+recibido)\b',
);

const _ruidoYape = {
  'yape', 'plin', 'yapeaste', 'plineaste', 'destino', 'origen', 'compartir',
  'datos de la transaccion', 'nro de operacion', 'n de operacion',
  'codigo de seguridad', 'mensaje', 'pago exitoso', 'listo', 'te yapeo',
  'enviaste', 'recibiste', 'ver detalle', 'volver al inicio', 'inicio',
};

bool _esPersona(String l) {
  final p = _plano(l).replaceAll(RegExp(r'[¡!¿?.*:]'), '').trim();
  if (p.length < 3 || _ruidoYape.contains(p)) return false;
  if (RegExp(r'\d|s/|@|yape|plin|operacion|celular|destino|fecha|hora|monto|seguridad|mensaje|banco|cuenta')
      .hasMatch(p)) {
    return false;
  }
  final palabras = p.split(' ');
  return palabras.length <= 6 && RegExp(r'^[a-z ]+$').hasMatch(p);
}

String _limpiarPersona(String s) => s
    .replaceAll(RegExp(r'[¡!¿?:]'), '')
    .replaceAll(RegExp(r'\s+'), ' ')
    .replaceAll(RegExp(r'^[\s.,]+|[\s.,]+$'), '')
    .trim();

ReciboPropuesto? _leerYape(
  List<String> lineas,
  ArbolCategorias? arbol,
  List<Cuenta> cuentas,
  DateTime hoy,
) {
  final texto = lineas.join('\n');
  final plano = _plano(texto);
  final envie = _reEnvie.firstMatch(plano);
  final recibi = _reRecibi.firstMatch(plano);
  final esPlin = RegExp(r'plin').hasMatch(plano);
  final esYape = RegExp(r'yape').hasMatch(plano);
  if ((envie == null && recibi == null) || (!esYape && !esPlin)) return null;
  // Lo que aparezca primero manda («Yapeaste» en la pantalla de éxito).
  final ingreso = envie == null || (recibi != null && recibi.start < envie.start);
  final origen = esPlin && !esYape ? OrigenRecibo.plin : OrigenRecibo.yape;

  final mMonto = RegExp(r's/\.?\s*(\d[\d.,]*)').firstMatch(plano);
  final monto = mMonto == null ? null : montoDe(mMonto[1]);

  // Persona: «… a Juan Pérez», «Juan Pérez te yapeó», o la línea con
  // nombre que sigue al monto.
  String? persona;
  final reA = RegExp(
    r'(?:yapeaste|plineaste|enviaste|pagaste|transferiste)(?:\s+s/\.?\s*[\d.,]+)?\s+a\s+([a-z][a-z .*]{1,40})',
  );
  final reDe = RegExp(r'(?:^|\n)\s*([a-z][a-z .*]{1,40}?)\s+te\s+(?:yapeo|plineo|envio|pago)');
  final a = reA.firstMatch(plano);
  final de = reDe.firstMatch(plano);
  if (!ingreso && a != null) {
    persona = texto.substring(a.end - a[1]!.length, a.end).split('\n').first;
  } else if (ingreso && de != null) {
    final i = de.start + de[0]!.indexOf(de[1]!);
    persona = texto.substring(i, i + de[1]!.length);
  } else {
    var desde = 0;
    if (mMonto != null) {
      desde = texto.substring(0, mMonto.start).split('\n').length - 1;
    }
    for (final l in lineas.skip(desde + 1).take(4)) {
      if (_esPersona(l)) {
        persona = l;
        break;
      }
    }
  }
  if (persona != null) {
    persona = _limpiarPersona(persona);
    if (persona.isEmpty || persona.split(' ').length > 6) persona = null;
  }

  var fecha = _fechaEmision(lineas) ?? _fechaSinAnio(plano, hoy);
  final avisos = <String>[
    if (monto == null || monto <= 0) 'No encontré el monto. Escríbelo.',
  ];
  if (fecha != null && fecha.isAfter(hoy)) {
    avisos.add('La fecha de la captura parece futura; revísala.');
  }

  final cuenta = _cuentaPorNombre(cuentas, origen == OrigenRecibo.plin ? 'plin' : 'yape') ??
      _unicaDeTipo(cuentas, TipoCuenta.billetera);
  final tipo = ingreso ? TipoMovimiento.ingreso : TipoMovimiento.gasto;
  CategoriaFin? cat;
  if (!ingreso) {
    cat = _categoria(arbol, [?persona], tipo) ??
        arbol?.buscar('Envíos a personas', TipoMovimiento.gasto);
  }
  return ReciboPropuesto(
    origen: origen,
    tipo: tipo,
    monto: monto == null || monto <= 0 ? null : _r2(monto),
    fecha: fecha,
    hora: _horaEnLineas(lineas),
    comercio: persona,
    categoria: cat?.nombre,
    categoriaId: cat?.id,
    cuentaId: cuenta?.id,
    avisos: avisos,
  );
}

/// "10 dic." sin año (notificaciones): el año más reciente que no sea futuro.
DateTime? _fechaSinAnio(String plano, DateTime hoy) {
  final m = RegExp(r'(?<!\d)(\d{1,2})\s+(?:de\s+)?([a-z]{3})[a-z]*\.?(?!\s*(?:de\s+)?\d{4})')
      .firstMatch(plano);
  if (m == null) return null;
  final mes = _meses[m[2]!.toUpperCase()];
  if (mes == null) return null;
  final f = _fechaSegura(hoy.year, mes, int.parse(m[1]!));
  if (f == null) return null;
  final d = DateTime(hoy.year, hoy.month, hoy.day);
  return f.isAfter(d) ? _fechaSegura(hoy.year - 1, mes, f.day) : f;
}

/// ¿El texto parece un recibo o una captura de Yape/Plin? (clasificador).
bool pareceReciboOPago(String texto) {
  final lineas = _lineas(texto);
  if (lineas.isEmpty) return false;
  final plano = _plano(lineas.join('\n'));
  if ((_reEnvie.hasMatch(plano) || _reRecibi.hasMatch(plano)) &&
      RegExp(r'yape|plin').hasMatch(plano)) {
    return true;
  }
  var senales = 0;
  final texto0 = lineas.join('\n');
  if (_reDocumento.hasMatch(texto0)) senales++;
  if (_rucEmisor(lineas) != null) senales++;
  final res = _resumen(lineas);
  if (res.containsKey('total')) senales++;
  if (res.containsKey('igv') || res.containsKey('subtotal')) senales++;
  if (RegExp(r's/\.?\s*\d').hasMatch(plano)) senales++;
  return senales >= 2;
}
