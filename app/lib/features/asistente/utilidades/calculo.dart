/// Cuentas, porcentajes y conversiones dichas en español, sin IA y puras
/// (docs/Asistente_Sin_IA.md, fase 5).
library;

import 'dart:math' as math;

/// El resultado de una cuenta, o null si la frase no es una cuenta.
/// [error] trae el porqué cuando sí era una cuenta pero no se puede
/// ("dividir entre cero").
class Cuenta {
  const Cuenta(this.valor, this.texto, {this.error});
  final double valor;

  /// La respuesta ya armada: "El 15 % de 230 es 34.5.".
  final String texto;
  final String? error;
}

String _norm(String s) {
  const t = {'á': 'a', 'é': 'e', 'í': 'i', 'ó': 'o', 'ú': 'u', 'ü': 'u'};
  final b = StringBuffer();
  for (final r in s.toLowerCase().runes) {
    final c = String.fromCharCode(r);
    b.write(t[c] ?? c);
  }
  return b.toString().replaceAll(RegExp(r'[¿?¡!]'), ' ').trim();
}

/// "1,234.5", "34.5", "0.33". Hasta 2 decimales (4 si es muy chico).
String numeroBonito(double v) {
  if (v.isNaN || v.isInfinite) return '?';
  final chico = v.abs() < 1 && v != 0;
  var s = v.toStringAsFixed(chico ? 4 : 2);
  if (s.contains('.')) {
    s = s.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
  }
  final neg = s.startsWith('-');
  if (neg) s = s.substring(1);
  final partes = s.split('.');
  final ent = partes[0].replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );
  return '${neg ? '-' : ''}$ent${partes.length > 1 ? '.${partes[1]}' : ''}';
}

/// "2,5" → 2.5; "1,000" → 1000 (coma con tres cifras = miles).
double? leerNumero(String s) {
  var t = s.trim();
  if (RegExp(r'^\d{1,3}(,\d{3})+(\.\d+)?$').hasMatch(t)) {
    t = t.replaceAll(',', '');
  } else {
    t = t.replaceAll(',', '.');
  }
  return double.tryParse(t);
}

final RegExp _pideCuenta = RegExp(
  r'^(?:y\s+)?(?:cuanto\s+(?:es|son|da|sale|seria|serian)|calcula(?:me)?|'
  r'resuelve|cuanto\s+me\s+(?:da|sale))\s+(.+)$',
);

/// Entiende "cuánto es 15% de 230", "calcula 25 x 4", "120 entre 3",
/// "raíz de 144", "2 elevado a 10", "230 más el 18 %" o una cuenta suelta
/// ("12*3+1"). Null si no es una cuenta.
Cuenta? calcular(String frase) {
  final n = _norm(frase).replaceAll(RegExp(r'\s+'), ' ');
  final m = _pideCuenta.firstMatch(n);
  var expr = (m?.group(1) ?? n).trim().replaceFirst(RegExp(r'[.=]+$'), '');
  // Sin "cuánto es", solo vale una cuenta con números y un operador.
  if (m == null && !RegExp(r'^[\d\s.,()+\-*/x%^]+$').hasMatch(expr)) {
    return null;
  }
  if (!RegExp(r'\d').hasMatch(expr)) return null;

  // "el 15 % de 230" → explícito, para responderlo bonito.
  final pct = RegExp(
    r'^(?:el\s+)?(\d+(?:[.,]\d+)?)\s*(?:%|por\s*ciento)\s+(?:de|del)\s+'
    r'(\d+(?:[.,]\d+)?)$',
  ).firstMatch(expr);
  if (pct != null) {
    final p = leerNumero(pct.group(1)!)!;
    final base = leerNumero(pct.group(2)!)!;
    final v = p / 100 * base;
    return Cuenta(
      v,
      'El ${numeroBonito(p)} % de ${numeroBonito(base)} es '
      '${numeroBonito(v)}.',
    );
  }
  // "230 más el 18 %" / "230 menos 10 %": sube o baja en ese porcentaje.
  final ajuste = RegExp(
    r'^(\d+(?:[.,]\d+)?)\s+(mas|menos|\+|-)\s+(?:el\s+)?(\d+(?:[.,]\d+)?)\s*'
    r'(?:%|por\s*ciento)$',
  ).firstMatch(expr);
  if (ajuste != null) {
    final base = leerNumero(ajuste.group(1)!)!;
    final p = leerNumero(ajuste.group(3)!)!;
    final sube = ajuste.group(2) == 'mas' || ajuste.group(2) == '+';
    final v = base * (1 + (sube ? p : -p) / 100);
    return Cuenta(
      v,
      '${numeroBonito(base)} ${sube ? 'más' : 'menos'} el ${numeroBonito(p)} '
      '% da ${numeroBonito(v)}.',
    );
  }

  expr = expr
      .replaceAll(RegExp(r'\bpor\s*ciento\b'), '%')
      .replaceAll(RegExp(r'\bmultiplicado\s+por\b'), '*')
      .replaceAll(RegExp(r'\bdividido\s+(?:entre|por|para)\b'), '/')
      .replaceAll(RegExp(r'\bentre\b'), '/')
      .replaceAll(RegExp(r'\bpor\b'), '*')
      .replaceAll(RegExp(r'\bmas\b'), '+')
      .replaceAll(RegExp(r'\bmenos\b'), '-')
      .replaceAll(RegExp(r'\belevado\s+(?:a\s+la|a|al)\b'), '^')
      .replaceAll(RegExp(r'\bal\s+cuadrado\b'), '^2')
      .replaceAll(RegExp(r'\bal\s+cubo\b'), '^3')
      .replaceAll(RegExp(r'\b(?:la\s+)?raiz(?:\s+cuadrada)?\s+de\b'), 'r')
      .replaceAll(RegExp(r'(?<=\d|\))\s*x\s*(?=\d|\()'), '*')
      .replaceAll(RegExp(r'\b(?:el|la|de)\b'), ' ')
      .replaceAll('×', '*')
      .replaceAll('÷', '/');
  final tokens = _tokens(expr);
  if (tokens == null || tokens.length < 2) return null;
  final p = _Parser(tokens);
  try {
    final v = p.expr();
    if (!p.fin) return null;
    if (v.isInfinite || v.isNaN) {
      return const Cuenta(
        0,
        'Esa cuenta no tiene resultado: no se puede dividir entre cero.',
        error: 'cero',
      );
    }
    return Cuenta(v, 'Da ${numeroBonito(v)}.');
  } on FormatException {
    return null;
  }
}

List<Object>? _tokens(String s) {
  final out = <Object>[];
  final re = RegExp(r'\s*(\d+(?:[.,]\d+)*|[+\-*/^()%r])');
  var i = 0;
  final t = s.trim();
  while (i < t.length) {
    final m = re.matchAsPrefix(t, i);
    if (m == null) {
      if (t[i] == ' ') {
        i++;
        continue;
      }
      return null;
    }
    final g = m.group(1)!;
    if (RegExp(r'^\d').hasMatch(g)) {
      final v = leerNumero(g);
      if (v == null) return null;
      out.add(v);
    } else {
      out.add(g);
    }
    i = m.end;
  }
  return out;
}

/// suma → producto (+ -) ; producto → potencia (* /) ; potencia → unario (^)
/// ; unario → (-|r) unario | átomo %?
class _Parser {
  _Parser(this.t);
  final List<Object> t;
  int i = 0;

  bool get fin => i >= t.length;
  Object? get _ver => fin ? null : t[i];

  double expr() {
    var v = _producto();
    while (_ver == '+' || _ver == '-') {
      final op = t[i++];
      final d = _producto();
      v = op == '+' ? v + d : v - d;
    }
    return v;
  }

  double _producto() {
    var v = _potencia();
    while (_ver == '*' || _ver == '/') {
      final op = t[i++];
      final d = _potencia();
      v = op == '*' ? v * d : v / d;
    }
    return v;
  }

  double _potencia() {
    final b = _unario();
    if (_ver == '^') {
      i++;
      return math.pow(b, _potencia()).toDouble();
    }
    return b;
  }

  double _unario() {
    if (_ver == '-') {
      i++;
      return -_unario();
    }
    if (_ver == 'r') {
      i++;
      final v = _unario();
      if (v < 0) throw const FormatException('raíz negativa');
      return math.sqrt(v);
    }
    var v = _atomo();
    if (_ver == '%') {
      i++;
      v = v / 100;
    }
    return v;
  }

  double _atomo() {
    final x = _ver;
    if (x is double) {
      i++;
      return x;
    }
    if (x == '(') {
      i++;
      final v = expr();
      if (_ver != ')') throw const FormatException('falta )');
      i++;
      return v;
    }
    throw const FormatException('esperaba un número');
  }
}

// ── Conversiones ─────────────────────────────────────────────────────────

/// Unidad: magnitud y factor a la unidad base (m, kg, l). La temperatura va
/// aparte.
class _Unidad {
  const _Unidad(this.magnitud, this.factor, this.singular, this.plural);
  final String magnitud;
  final double factor;
  final String singular;
  final String plural;
}

const Map<String, _Unidad> _unidades = {
  'km': _Unidad('largo', 1000, 'kilómetro', 'kilómetros'),
  'kilometro': _Unidad('largo', 1000, 'kilómetro', 'kilómetros'),
  'kilometros': _Unidad('largo', 1000, 'kilómetro', 'kilómetros'),
  'm': _Unidad('largo', 1, 'metro', 'metros'),
  'metro': _Unidad('largo', 1, 'metro', 'metros'),
  'metros': _Unidad('largo', 1, 'metro', 'metros'),
  'cm': _Unidad('largo', 0.01, 'centímetro', 'centímetros'),
  'centimetro': _Unidad('largo', 0.01, 'centímetro', 'centímetros'),
  'centimetros': _Unidad('largo', 0.01, 'centímetro', 'centímetros'),
  'milla': _Unidad('largo', 1609.344, 'milla', 'millas'),
  'millas': _Unidad('largo', 1609.344, 'milla', 'millas'),
  'pie': _Unidad('largo', 0.3048, 'pie', 'pies'),
  'pies': _Unidad('largo', 0.3048, 'pie', 'pies'),
  'pulgada': _Unidad('largo', 0.0254, 'pulgada', 'pulgadas'),
  'pulgadas': _Unidad('largo', 0.0254, 'pulgada', 'pulgadas'),
  'kg': _Unidad('peso', 1, 'kilo', 'kilos'),
  'kilo': _Unidad('peso', 1, 'kilo', 'kilos'),
  'kilos': _Unidad('peso', 1, 'kilo', 'kilos'),
  'kilogramos': _Unidad('peso', 1, 'kilo', 'kilos'),
  'g': _Unidad('peso', 0.001, 'gramo', 'gramos'),
  'gramo': _Unidad('peso', 0.001, 'gramo', 'gramos'),
  'gramos': _Unidad('peso', 0.001, 'gramo', 'gramos'),
  'lb': _Unidad('peso', 0.45359237, 'libra', 'libras'),
  'libra': _Unidad('peso', 0.45359237, 'libra', 'libras'),
  'libras': _Unidad('peso', 0.45359237, 'libra', 'libras'),
  'onza': _Unidad('peso', 0.028349523125, 'onza', 'onzas'),
  'onzas': _Unidad('peso', 0.028349523125, 'onza', 'onzas'),
  'oz': _Unidad('peso', 0.028349523125, 'onza', 'onzas'),
  'litro': _Unidad('volumen', 1, 'litro', 'litros'),
  'litros': _Unidad('volumen', 1, 'litro', 'litros'),
  'l': _Unidad('volumen', 1, 'litro', 'litros'),
  'ml': _Unidad('volumen', 0.001, 'mililitro', 'mililitros'),
  'mililitros': _Unidad('volumen', 0.001, 'mililitro', 'mililitros'),
  'galon': _Unidad('volumen', 3.785411784, 'galón', 'galones'),
  'galones': _Unidad('volumen', 3.785411784, 'galón', 'galones'),
};

const Map<String, String> _temperatura = {
  'c': 'c',
  'celsius': 'c',
  'centigrados': 'c',
  'grados': 'c',
  'grados celsius': 'c',
  'f': 'f',
  'fahrenheit': 'f',
  'grados fahrenheit': 'f',
};

final RegExp _pideConversion = RegExp(
  r'^(?:y\s+)?(?:cuant[oa]s?\s+(?:es|son)\s+|convierte(?:me)?\s+|pasa(?:me)?\s+|'
  r'a\s+cuant[oa]s?\s+(?:equivale|equivalen)\s+)?'
  r'(-?\d+(?:[.,]\d+)?)\s*([a-z]+(?:\s+(?:celsius|fahrenheit))?)\s+'
  r'(?:a|en|son\s+en)\s+([a-z]+(?:\s+(?:celsius|fahrenheit))?)$',
);

/// "10 km a millas", "cuántas libras son 70 kilos"... Null si no es una
/// conversión de las conocidas (las monedas van con el tipo de cambio).
String? convertir(String frase) {
  final n = _norm(frase).replaceAll(RegExp(r'\s+'), ' ');
  var m = _pideConversion.firstMatch(n);
  String? cant;
  String? de;
  String? a;
  if (m != null) {
    cant = m.group(1);
    de = m.group(2);
    a = m.group(3);
  } else {
    // "cuántas libras son 70 kilos"
    final x = RegExp(
      r'^(?:y\s+)?cuant[oa]s\s+([a-z]+(?:\s+(?:celsius|fahrenheit))?)\s+'
      r'(?:son|hay\s+en|tiene|tienen)\s+(-?\d+(?:[.,]\d+)?)\s*'
      r'([a-z]+(?:\s+(?:celsius|fahrenheit))?)$',
    ).firstMatch(n);
    if (x == null) return null;
    a = x.group(1);
    cant = x.group(2);
    de = x.group(3);
  }
  final v = leerNumero(cant!);
  if (v == null) return null;
  final td = _temperatura[de];
  final ta = _temperatura[a];
  if (td != null && ta != null && td != ta) {
    final r = td == 'c' ? v * 9 / 5 + 32 : (v - 32) * 5 / 9;
    final dn = td == 'c' ? 'grados Celsius' : 'grados Fahrenheit';
    final an = ta == 'c' ? 'grados Celsius' : 'grados Fahrenheit';
    return '${numeroBonito(v)} $dn son ${numeroBonito(r)} $an.';
  }
  final ud = _unidades[de];
  final ua = _unidades[a];
  if (ud == null || ua == null || ud.magnitud != ua.magnitud) return null;
  if (identical(ud, ua) || ud.singular == ua.singular) return null;
  final r = v * ud.factor / ua.factor;
  String nombre(_Unidad u, double x) => x == 1 ? u.singular : u.plural;
  return '${numeroBonito(v)} ${nombre(ud, v)} son ${numeroBonito(r)} '
      '${nombre(ua, r)}.';
}
