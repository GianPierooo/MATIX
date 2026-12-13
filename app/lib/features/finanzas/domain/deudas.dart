/// Deudas (Fase 3 · bloque E, migración 0069): quién te debe y a quién le
/// debes, con abonos parciales. Puro.
///
/// Un préstamo no es gasto ni ingreso, pero sí mueve el saldo de la cuenta:
/// [ajusteSaldosPorDeudas] lo suma a los saldos por cuenta.
library;

import 'catalogo_finanzas.dart';
import 'captura_rapida.dart' show montoDeTexto;

enum DireccionDeuda { meDeben, debo }

DireccionDeuda direccionDe(String? s) =>
    s == 'debo' ? DireccionDeuda.debo : DireccionDeuda.meDeben;

extension DireccionDeudaX on DireccionDeuda {
  String get api => this == DireccionDeuda.debo ? 'debo' : 'me_deben';
  String get label => this == DireccionDeuda.debo ? 'Debo' : 'Me deben';
}

class Abono {
  const Abono({
    required this.id,
    required this.deudaId,
    required this.monto,
    required this.fecha,
    this.cuentaId,
    this.nota = '',
  });

  final String id;
  final String deudaId;
  final double monto;
  final DateTime fecha;
  final String? cuentaId;
  final String nota;

  factory Abono.fromJson(Map<String, dynamic> j) => Abono(
    id: j['id'] as String,
    deudaId: j['deuda_id'] as String,
    monto: (j['monto'] as num).toDouble(),
    fecha: DateTime.parse(j['fecha'] as String),
    cuentaId: j['cuenta_id'] as String?,
    nota: (j['nota'] as String?) ?? '',
  );
}

class Deuda {
  const Deuda({
    required this.id,
    required this.persona,
    required this.direccion,
    required this.monto,
    required this.fecha,
    this.vence,
    this.nota = '',
    this.cuentaId,
    this.cerrada = false,
    this.abonos = const [],
  });

  final String id;
  final String persona;
  final DireccionDeuda direccion;
  final double monto;
  final DateTime fecha;
  final DateTime? vence;
  final String nota;
  final String? cuentaId;
  final bool cerrada;
  final List<Abono> abonos;

  double get abonado => abonos.fold<double>(0, (s, a) => s + a.monto);
  double get pendiente {
    final p = monto - abonado;
    return p < 0 ? 0 : double.parse(p.toStringAsFixed(2));
  }

  factory Deuda.fromJson(Map<String, dynamic> j) => Deuda(
    id: j['id'] as String,
    persona: j['persona'] as String,
    direccion: direccionDe(j['direccion'] as String?),
    monto: (j['monto'] as num).toDouble(),
    fecha: DateTime.parse(j['fecha'] as String),
    vence: j['vence'] == null ? null : DateTime.parse(j['vence'] as String),
    nota: (j['nota'] as String?) ?? '',
    cuentaId: j['cuenta_id'] as String?,
    cerrada: (j['cerrada'] as bool?) ?? false,
    abonos: [
      for (final a in (j['fin_deuda_abonos'] as List?) ?? const [])
        Abono.fromJson(a as Map<String, dynamic>),
    ]..sort((a, b) => a.fecha.compareTo(b.fecha)),
  );
}

/// Cuánto te deben y cuánto debes (solo lo abierto).
({double meDeben, double debo}) totalesDeudas(Iterable<Deuda> deudas) {
  var a = 0.0, b = 0.0;
  for (final d in deudas) {
    if (d.cerrada) continue;
    if (d.direccion == DireccionDeuda.meDeben) {
      a += d.pendiente;
    } else {
      b += d.pendiente;
    }
  }
  return (meDeben: a, debo: b);
}

/// Lo que las deudas mueven en cada cuenta: prestar saca, que te devuelvan
/// mete; que te presten mete, devolver saca. Se suma a [saldosPorCuenta].
Map<String, double> ajusteSaldosPorDeudas(Iterable<Deuda> deudas) {
  final out = <String, double>{};
  void sumar(String? id, double v) {
    if (id == null) return;
    out[id] = (out[id] ?? 0) + v;
  }

  for (final d in deudas) {
    final signo = d.direccion == DireccionDeuda.meDeben ? -1 : 1;
    sumar(d.cuentaId, signo * d.monto);
    for (final a in d.abonos) {
      sumar(a.cuentaId, -signo * a.monto);
    }
  }
  return out;
}

/// Saldos por cuenta contando también las deudas.
Map<String, double> sumarAjuste(Map<String, double> saldos, Map<String, double> ajuste) => {
  for (final e in saldos.entries) e.key: e.value + (ajuste[e.key] ?? 0),
};

/// La deuda abierta de esa persona (sin tildes ni mayúsculas), la más vieja
/// primero. null si no hay.
Deuda? deudaAbiertaDe(
  Iterable<Deuda> deudas,
  String persona,
  DireccionDeuda direccion,
) {
  final n = normalizarTexto(persona);
  final abiertas = deudas
      .where((d) => !d.cerrada && d.direccion == direccion && normalizarTexto(d.persona) == n)
      .toList()
    ..sort((a, b) => a.fecha.compareTo(b.fecha));
  return abiertas.isEmpty ? null : abiertas.first;
}

/// Reparte un abono de [persona] entre sus deudas abiertas en esa
/// [direccion], la más vieja primero, sin pasarse de lo que falta en cada
/// una. Lo que sobra (pagó más de lo que debía) NO se anota: si se anotara,
/// movería el saldo de la cuenta por plata que no corresponde a ninguna
/// deuda. Devuelve los pedazos (deuda → monto) y el sobrante.
({List<({Deuda deuda, double monto})> partes, double sobra}) repartirAbono(
  Iterable<Deuda> deudas,
  String persona,
  DireccionDeuda direccion,
  double monto,
) {
  final n = normalizarTexto(persona);
  final abiertas = deudas
      .where((d) => !d.cerrada && d.direccion == direccion &&
          normalizarTexto(d.persona) == n && d.pendiente > 0)
      .toList()
    ..sort((a, b) => a.fecha.compareTo(b.fecha));
  var queda = (monto * 100).round();
  final partes = <({Deuda deuda, double monto})>[];
  for (final d in abiertas) {
    if (queda <= 0) break;
    final falta = (d.pendiente * 100).round();
    final toma = queda < falta ? queda : falta;
    partes.add((deuda: d, monto: toma / 100));
    queda -= toma;
  }
  return (partes: partes, sobra: queda / 100);
}

// ── Frases (chat sin IA) ────────────────────────────────────────────────────

enum AccionDeuda { prestamo, abono, consulta }

class OrdenDeuda {
  const OrdenDeuda(this.accion, this.direccion, this.persona, this.monto, {this.cuenta});
  final AccionDeuda accion;

  /// Nombre (tal cual en el catálogo) de la cuenta dicha, si se dijo.
  final String? cuenta;
  final DireccionDeuda? direccion;

  /// Capitalizada; '' si no se dijo (consultas generales).
  final String persona;
  final double? monto;

  @override
  String toString() => 'OrdenDeuda($accion, $direccion, "$persona", $monto)';
}

const _num = r'(?:s/\.?\s*)?(\d[\d.,]*)(?:\s*(?:soles|sol|lucas))?';
const _per = r'([a-z][a-z ]{0,30}?)';

String _cap(String s) => s
    .trim()
    .split(RegExp(r'\s+'))
    .map((w) => w.isEmpty ? w : w[0].toUpperCase() + w.substring(1))
    .join(' ');

final List<(RegExp, AccionDeuda, DireccionDeuda?, int, int)> _patrones = [
  // «le presté 50 a Juan», «presté 50 a Juan»
  (RegExp('^(?:le\\s+)?preste\\s+$_num\\s+a\\s+$_per\$'), AccionDeuda.prestamo, DireccionDeuda.meDeben, 1, 2),
  // «le presté a Juan 50»
  (RegExp('^(?:le\\s+)?preste\\s+a\\s+$_per\\s+$_num\$'), AccionDeuda.prestamo, DireccionDeuda.meDeben, 2, 1),
  // «Juan me debe 30»
  (RegExp('^$_per\\s+me\\s+debe\\s+$_num\$'), AccionDeuda.prestamo, DireccionDeuda.meDeben, 2, 1),
  // «Juan me prestó 50»
  (RegExp('^$_per\\s+me\\s+presto\\s+$_num\$'), AccionDeuda.prestamo, DireccionDeuda.debo, 2, 1),
  // «me prestó 50 Juan»
  (RegExp('^me\\s+presto\\s+$_num\\s+$_per\$'), AccionDeuda.prestamo, DireccionDeuda.debo, 1, 2),
  // «le debo 30 a Ana»
  (RegExp('^le\\s+debo\\s+$_num\\s+a\\s+$_per\$'), AccionDeuda.prestamo, DireccionDeuda.debo, 1, 2),
  // «Juan me devolvió 20», «Juan me pagó 20»
  (RegExp('^$_per\\s+me\\s+(?:devolvio|pago|abono)\\s+$_num\$'), AccionDeuda.abono, DireccionDeuda.meDeben, 2, 1),
  // «me devolvió 20 Juan»
  (RegExp('^me\\s+(?:devolvio|pago|abono)\\s+$_num\\s+$_per\$'), AccionDeuda.abono, DireccionDeuda.meDeben, 1, 2),
  // «le devolví 30 a Ana», «le pagué 30 a Ana», «le aboné 30 a Ana»
  (RegExp('^le\\s+(?:devolvi|pague|abone)\\s+$_num\\s+a\\s+$_per\$'), AccionDeuda.abono, DireccionDeuda.debo, 1, 2),
];

final RegExp _reCuantoMeDebe =
    RegExp('^cuanto\\s+me\\s+debe\\s+$_per\$');
final RegExp _reCuantoLeDebo =
    RegExp('^cuanto\\s+le\\s+debo\\s+a\\s+$_per\$');
final RegExp _reGeneral = RegExp(
  r'^(?:quien(?:es)?\s+me\s+debe(?:n)?|a\s+quien(?:es)?\s+le(?:s)?\s+debo|'
  r'(?:mis\s+)?deudas|(?:mis\s+)?prestamos|cuanto\s+me\s+deben|cuanto\s+debo)$',
);

/// Entiende una frase de deudas. Con [cuentasNombres] se quitan del final
/// las cuentas dichas («a Juan con yape» → persona Juan).
OrdenDeuda? detectarDeuda(String texto, {List<String> cuentasNombres = const []}) {
  var n = normalizarTexto(texto)
      .replaceAll(RegExp(r'[¿?¡!]'), ' ')
      .replaceAll(RegExp(r'\.+\s*$'), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  if (n.isEmpty || n.length > 80) return null;
  // «… con yape» / «… por banco» al final no es parte del nombre.
  String? cuenta;
  for (final c in cuentasNombres) {
    final cn = normalizarTexto(c);
    final re = RegExp('\\s+(?:con|por|en|desde|a|al)\\s+(?:mi\\s+)?${RegExp.escape(cn)}\$');
    if (re.hasMatch(n)) {
      n = n.replaceFirst(re, '');
      cuenta = c;
      break;
    }
  }
  if (_reGeneral.hasMatch(n)) {
    return const OrdenDeuda(AccionDeuda.consulta, null, '', null);
  }
  var m = _reCuantoMeDebe.firstMatch(n);
  if (m != null) {
    return OrdenDeuda(AccionDeuda.consulta, DireccionDeuda.meDeben, _cap(m.group(1)!), null);
  }
  m = _reCuantoLeDebo.firstMatch(n);
  if (m != null) {
    return OrdenDeuda(AccionDeuda.consulta, DireccionDeuda.debo, _cap(m.group(1)!), null);
  }
  for (final (re, accion, dir, gMonto, gPersona) in _patrones) {
    final x = re.firstMatch(n);
    if (x == null) continue;
    final monto = montoDeTexto(x.group(gMonto)!);
    final persona = x.group(gPersona)!.trim();
    if (monto == null || persona.isEmpty) return null;
    // «le pagué 30 a la luz» no es una persona: las palabras de servicio no.
    if (RegExp(r'^(?:la|el|los|las|un|una)\b').hasMatch(persona)) return null;
    return OrdenDeuda(accion, dir, _cap(persona), monto, cuenta: cuenta);
  }
  return null;
}
