/// Deudas (Fase 3 · bloque E, migración 0069): quién te debe y a quién le
/// debes, con abonos parciales. Puro.
///
/// Un préstamo no es gasto ni ingreso, pero sí mueve el saldo de la cuenta:
/// [ajusteSaldosPorDeudas] lo suma a los saldos por cuenta.
library;

import '../../../core/comandos/plazo_dicho.dart';
import '../../../core/formatos.dart' show numeroMatix;
import 'catalogo_finanzas.dart';
import 'captura_rapida.dart' show montoDeTexto;
import 'moneda.dart' show tipoCambioReferencia;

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

/// Para comparar nombres: «La casera», «casera» y «mi casera» son la misma.
String clavePersona(String s) => normalizarTexto(
  s,
).replaceFirst(RegExp(r'^(?:el|la|los|las|mi|mis|al)\s+'), '');

/// La deuda abierta de esa persona (sin tildes ni mayúsculas), la más vieja
/// primero. null si no hay.
Deuda? deudaAbiertaDe(
  Iterable<Deuda> deudas,
  String persona,
  DireccionDeuda direccion,
) {
  final n = clavePersona(persona);
  final abiertas = deudas
      .where((d) => !d.cerrada && d.direccion == direccion && clavePersona(d.persona) == n)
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
  final n = clavePersona(persona);
  final abiertas = deudas
      .where((d) => !d.cerrada && d.direccion == direccion &&
          clavePersona(d.persona) == n && d.pendiente > 0)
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
  const OrdenDeuda(
    this.accion,
    this.direccion,
    this.persona,
    this.monto, {
    this.cuenta,
    this.nota = '',
    this.dia,
    this.plazo,
    this.todo = false,
    this.dolares,
  });

  /// Lo dicho en dólares; [monto] ya va en soles.
  final double? dolares;

  /// Con el cambio de hoy, si todavía iba con el de referencia. La que ya se
  /// mostró en soles no cambia de monto.
  OrdenDeuda alCambio(double? tc) {
    final d = dolares, m = monto;
    if (tc == null || d == null || m == null || (m - enSoles(d)).abs() > .005) {
      return this;
    }
    return OrdenDeuda(
      accion, direccion, persona, enSoles(d, tc), //
      cuenta: cuenta, nota: nota, dia: dia, plazo: plazo, todo: todo, dolares: d,
    );
  }

  /// «Luis ya me pagó todo».
  final bool todo;
  final AccionDeuda accion;

  /// Nombre (tal cual en el catálogo) de la cuenta dicha, si se dijo.
  final String? cuenta;
  final DireccionDeuda? direccion;

  /// Capitalizada; '' si no se dijo (consultas generales, o «me prestaron
  /// 100»: falta saber quién).
  final String persona;

  /// null si no se dijo («Luis me pagó»).
  final double? monto;

  /// Para qué fue: «el taxi».
  final String nota;

  /// El día pasado que se dijo, normalizado: «ayer», «lunes», o su fecha.
  final String? dia;

  /// Para cuándo es, normalizado: «viernes», «fin de mes».
  final String? plazo;

  /// Lo corregido a mano. Con otro monto, lo dicho en dólares ya no vale.
  OrdenDeuda corregida({
    required DireccionDeuda direccion,
    required String persona,
    required double? monto,
    required DateTime? vence,
    DateTime? desde,
  }) {
    final otro = monto != this.monto;
    return OrdenDeuda(
      accion == AccionDeuda.abono ? accion : AccionDeuda.prestamo,
      direccion,
      persona.trim(),
      monto,
      cuenta: cuenta,
      nota: otro && dolares != null
          ? nota.replaceFirst(RegExp(r'^US\$ [\d.,]+(?:, )?'), '')
          : nota,
      dia: desde == null ? dia : desde.toIso8601String().substring(0, 10),
      plazo: vence == null
          ? null
          : '${vence.day} de ${_mesesPlazo[vence.month - 1]} de ${vence.year}',
      todo: todo && !otro,
      dolares: otro ? null : dolares,
    );
  }

  Map<String, dynamic> toJson() => {
    'accion': accion.name,
    'direccion': direccion?.name,
    'persona': persona,
    'monto': monto,
    'cuenta': cuenta,
    'nota': nota,
    'dia': dia,
    'plazo': plazo,
    'todo': todo,
    'dolares': dolares,
  };

  factory OrdenDeuda.fromJson(Map<String, dynamic> j) => OrdenDeuda(
    AccionDeuda.values.byName(j['accion'] as String),
    j['direccion'] == null
        ? null
        : DireccionDeuda.values.byName(j['direccion'] as String),
    j['persona'] as String,
    (j['monto'] as num?)?.toDouble(),
    cuenta: j['cuenta'] as String?,
    nota: j['nota'] as String? ?? '',
    dia: j['dia'] as String?,
    plazo: j['plazo'] as String?,
    todo: j['todo'] == true,
    dolares: (j['dolares'] as num?)?.toDouble(),
  );

  /// La misma deuda dicha completa, ya con [quien]: sirve de ejemplo y para
  /// volver a leerla cuando contesta solo el nombre.
  String conPersona(String quien, DateTime hoy) {
    final v = vence(hoy);
    final m = dolares == null
        ? numeroMatix(monto!, hastaDecimales: 2)
        : '${numeroMatix(dolares!, hastaDecimales: 2)} dólares';
    const meses = [
      'enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', //
      'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre',
    ];
    final cuando = v == null ? '' : ' para el ${v.day} de ${meses[v.month - 1]}';
    return direccion == DireccionDeuda.debo
        ? 'le debo $m a $quien$cuando'
        : '$quien me debe $m$cuando';
  }

  /// El día en que vence, si se dijo.
  DateTime? vence(DateTime hoy) {
    final v = plazo == null ? null : diaDePlazo(plazo!, hoy);
    return v == null ? null : DateTime(v.year, v.month, v.day);
  }

  DateTime fecha(DateTime hoy) {
    final h = DateTime(hoy.year, hoy.month, hoy.day);
    DateTime menos(int n) => DateTime(h.year, h.month, h.day - n);
    final d = dia;
    if (d == null) return h;
    final fija = DateTime.tryParse(d);
    if (fija != null) return fija;
    if (d == 'ayer' || d == 'anoche') return menos(1);
    if (d == 'anteayer') return menos(2);
    final s = _diasSemana.indexOf(d) + 1;
    if (s == 0) return h;
    final n = (h.weekday - s) % 7;
    return menos(n == 0 ? 7 : n);
  }

  @override
  String toString() => 'OrdenDeuda($accion, $direccion, "$persona", $monto)';
}

double enSoles(double dolares, [double? tc]) =>
    double.parse((dolares * (tc ?? tipoCambioReferencia)).toStringAsFixed(2));

/// «US$ 50, hotel»: lo que se anota de una deuda en dólares.
String notaEnDolares(double dolares, String nota) => [
  'US\$ ${numeroMatix(dolares, hastaDecimales: 2)}',
  if (nota.trim().isNotEmpty) nota.trim(),
].join(', ');

const _mesesPlazo = [
  'enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', //
  'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre',
];

const _diasSemana = [
  'lunes', 'martes', 'miercoles', 'jueves', 'viernes', 'sabado', 'domingo', //
];

const _num =
    r'(?:los\s+|las\s+|unos\s+|como\s+)?(?:s/\.?\s*)?(\d[\d.,]*)(?:\s*(?:soles|sol|lucas))?';

/// Quién: «Ana», «mi hermano», «la vecina», «don Julio», «Ana de la oficina».
const _per = r'([a-z][a-z ]{0,38}?)';

/// Para qué, pegado al monto: «20 del almuerzo a Ana».
const _mot = r'(?:\s+(?:del?|por|para)\s+([a-z][a-z ]*?))?';

String _cap(String s) {
  final w = s.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  if (w.isEmpty) return '';
  // «Mi hermano», «La casera»: solo la primera; «Juan Pérez», las dos.
  final comun = const {'mi', 'mis', 'la', 'las'}.contains(w.first.toLowerCase());
  return [
    for (final (i, x) in w.indexed)
      i > 0 && (comun || const {'de', 'del', 'la', 'el', 'y'}.contains(x))
          ? x
          : x[0].toUpperCase() + x.substring(1),
  ].join(' ');
}

typedef _Forma = (RegExp, AccionDeuda, DireccionDeuda, int?, int?, int?);

/// Cada verbo con sus órdenes. Los tres números son los grupos de monto,
/// persona y motivo (null si esa forma no lo trae).
final List<_Forma> _formas = [
  // Quien hace la acción es otro: «Ana me prestó 50», «me prestó 50 Ana»,
  // «50 me prestó Ana».
  for (final (v, accion, dir) in const [
    (
      r'me\s+(?:presto|prestaron|fio|fiaron|ha\s+prestado|dio\s+prestado|dieron\s+prestado)',
      AccionDeuda.prestamo,
      DireccionDeuda.debo,
    ),
    (
      r'me\s+(?:deben?|adeudan?)|(?:me\s+)?(?:quedo|quedaron|esta|estan)\s+debiendo',
      AccionDeuda.prestamo,
      DireccionDeuda.meDeben,
    ),
    (
      r'me\s+(?:devolvio|devolvieron|pago|pagaron|abono|abonaron|cancelo)',
      AccionDeuda.abono,
      DireccionDeuda.meDeben,
    ),
  ]) ...[
    (RegExp('^$_per\\s+(?:$v)\\s+$_num$_mot\$'), accion, dir, 2, 1, 3),
    (RegExp('^$_per\\s+(?:$v)\\s+(?:del?|por|para)\\s+([a-z][a-z ]*?)\\s+$_num\$'), accion, dir, 3, 1, 2),
    (RegExp('^$_per\\s+$_num\\s+(?:$v)\$'), accion, dir, 2, 1, null),
    (RegExp('^(?:$v)\\s+$_num\\s+(?:(?:a|en)\\s+)?$_per\$'), accion, dir, 1, 2, null),
    (RegExp('^(?:$v)\\s+$_per\\s+$_num$_mot\$'), accion, dir, 2, 1, 3),
    (RegExp('^$_num\\s+(?:$v)\\s+$_per\$'), accion, dir, 1, 2, null),
    (RegExp('^(?:$v)\\s+$_num$_mot\$'), accion, dir, 1, null, 2),
    (RegExp('^$_per\\s+(?:$v)\$'), accion, dir, null, 1, null),
  ],
  // Quien hace la acción es él: «le presté 50 a Ana», «a Ana le presté 50».
  for (final (v, accion, dir) in const [
    (
      r'(?:(?:le|les)\s+)?(?:preste|fie|di\s+prestado|he\s+prestado)',
      AccionDeuda.prestamo,
      DireccionDeuda.meDeben,
    ),
    (
      r'(?:(?:le|les)\s+)?(?:debo|adeudo|quede\s+debiendo|estoy\s+debiendo|pedi\s+prestado|tengo\s+una\s+deuda\s+de|deuda\s+de)',
      AccionDeuda.prestamo,
      DireccionDeuda.debo,
    ),
    (
      r'(?:le|les)\s+(?:devolvi|pague|abone|cancele)|devolvi',
      AccionDeuda.abono,
      DireccionDeuda.debo,
    ),
  ]) ...[
    (RegExp('^(?:$v)\\s+$_num$_mot\\s+(?:a|al|con|en|donde)\\s+$_per\$'), accion, dir, 1, 3, 2),
    (RegExp('^(?:$v)\\s+(?:a|al|con|en)\\s+$_per\\s+$_num$_mot\$'), accion, dir, 2, 1, 3),
    (RegExp('^(?:a|al|con)\\s+$_per\\s+(?:$v)\\s+$_num$_mot\$'), accion, dir, 2, 1, 3),
    (RegExp('^$_num\\s+(?:$v)\\s+(?:a|al)\\s+$_per\$'), accion, dir, 1, 2, null),
    (RegExp('^(?:$v)\\s+(?:a|al)\\s+$_per\$'), accion, dir, null, 1, null),
    if (accion == AccionDeuda.prestamo)
      (RegExp('^(?:$v)\\s+$_num$_mot\$'), accion, dir, 1, null, 2),
  ],
];

/// ¿Habla de plata prestada, fiada o que se debe? Aunque no se entienda del
/// todo, esa frase NUNCA es un gasto ni un ingreso.
bool hablaDeDeuda(String texto) {
  final n = _limpiaDeuda(texto).n;
  // «me prestaron 2 horas el auditorio» tampoco es plata que entró.
  if (RegExp(r'^(?:[a-z]+\s+){0,4}?me\s+(?:presto|prestaron|fio|fiaron)\s+\d').hasMatch(n)) {
    return true;
  }
  return !RegExp(r'\bme\s+tienen?\s+que\b').hasMatch(n) &&
      RegExp(
        r'^(?:(?:a|al|con)\s+)?(?:[a-z]+\s+){0,4}?(?:(?:me|le|les)\s+)?(?:presto|prestaron|preste|fio|fiaron|fie|debo|deben?|adeudo|adeudan?|(?:quede|quedo|quedaron|esta|estan|estoy)\s+debiendo|pedi\s+prestado|(?:di|dio|dieron)\s+prestado)\b',
      ).hasMatch(n) &&
      RegExp(
        r'(?:^|\s)(?:s/\.?\s*)?\d[\d.,]*(?:\s*(?:soles|sol|lucas|dolares))?(?=\s*$|\s+(?:a|al|con|de|del|en|para|por|me|le|mi|donde)\s|\s+[a-z]+$)',
      ).hasMatch(n) &&
      // «debo entregar 2 informes», «cuota del préstamo».
      !RegExp(
        r'\bdebo\s+(?:[a-z]+[aei]r|de\s+[a-z]+[aei]r)|\bque\s+(?:le|me|te)?\s*(?:debo|debe|preste|presto)|^(?:tengo|hay|voy|quiero|necesito|falta|cobrar|pagar|devolver|pedir|recuerdame|gaste|pague|compre)',
      ).hasMatch(n);
}

final RegExp _reCuantoMeDebe =
    RegExp('^cuanto\\s+me\\s+debe\\s+$_per\$');
final RegExp _reCuantoLeDebo =
    RegExp('^cuanto\\s+le\\s+debo\\s+a\\s+$_per\$');
final RegExp _reGeneral = RegExp(
  r'^(?:quien(?:es)?\s+me\s+debe(?:n)?|a\s+quien(?:es)?\s+le(?:s)?\s+debo|'
  r'(?:mis\s+)?deudas|(?:mis\s+)?prestamos|cuanto\s+me\s+deben|cuanto\s+debo)$',
);

/// «me paga el lunes», «se los devuelvo a fin de mes», «vence el 5».
final _venceDicho = RegExp(
  '(?:\\s+(?:y|que|pero))?\\s+(?:(?:ella|el|ellos)\\s+)?(?:(?:dijo|dijeron|dice|quedo|quedaron|quedamos|prometio)\\s+(?:que|en(?:\\s+que)?)\\s+)?'
  '(?:(?:se|me|te|le|les|nos)\\s+)?(?:(?:lo|la|los|las)\\s+)?'
  '(?:vencen?|pagan?|pagaran?|devuelven?|devolveran?|cancelan?|pago|pagare|devuelvo|devolvere|cancelo|'
  '(?:va|van|voy)\\s+a\\s+(?:pagar|devolver|cancelar)|(?:tiene|tienen|tengo|hay)\\s+que\\s+(?:pagar|devolver|cancelar)|quedo\\s+en\\s+(?:pagar|devolver)|es|son|para\\s+(?:pagar|devolver))'
  '(?:me|se|le|les)?(?:lo|la|los|las)?'
  '\\s+(?:(?:para|hasta|antes\\s+de(?:l)?|a\\s+mas\\s+tardar|maximo|a|en)\\s+)*($plazoRe)(?=\\s|\$)',
);
final _paraDicho = RegExp(
  '\\s+(?:para|hasta|antes\\s+de(?:l)?|a\\s+mas\\s+tardar|(?:como\\s+)?maximo)\\s+($plazoRe)(?=\\s|\$)',
);
final _plazoSuelto = RegExp('(?:^|\\s)(?:(?:a|en|desde)\\s+)?($plazoRe)(?=\\s|\$)');

/// Quita de [n] para cuándo es. «le debo 50 a Luis el viernes» mira al
/// viernes que viene; «le presté 50 el viernes», al que pasó.
({String n, String? plazo}) _sacaPlazo(String n) {
  // «el viernes Ana me paga los 30 que me debe».
  final suyo = RegExp(
    '^(?:($plazoRe)\\s+)?([a-z][a-z ]*?)\\s+me\\s+(?:paga|devuelve|cancela|va\\s+a\\s+(?:pagar|devolver)|tiene\\s+que\\s+(?:pagar|devolver))\\s+(?:($plazoRe)\\s+)?(?:los\\s+)?(\\d[\\d.,]*)(?:\\s+soles)?\\s+que\\s+(?:me\\s+debe|le\\s+preste|me\\s+presto)(?:\\s+($plazoRe))?\$',
  ).firstMatch(n);
  if (suyo != null) {
    return (
      n: '${suyo[2]} me debe ${suyo[4]}',
      plazo: suyo[1] ?? suyo[3] ?? suyo[5],
    );
  }
  final mio = RegExp(
    '^(?:($plazoRe)\\s+)?(?:le\\s+(?:pago|devuelvo|cancelo)|(?:tengo|hay)\\s+que\\s+(?:pagar|devolver)(?:le)?|voy\\s+a\\s+(?:pagar|devolver)(?:le)?)\\s+(?:($plazoRe)\\s+)?(?:a\\s+([a-z][a-z ]*?)\\s+)?(?:los\\s+)?(\\d[\\d.,]*)(?:\\s+soles)?\\s+que\\s+le\\s+debo(?:\\s+a\\s+([a-z][a-z ]*?))?(?:\\s+($plazoRe))?\$',
  ).firstMatch(n);
  if (mio != null && (mio[3] ?? mio[5]) != null) {
    return (
      n: 'le debo ${mio[4]} a ${mio[3] ?? mio[5]}',
      plazo: mio[1] ?? mio[2] ?? mio[6],
    );
  }
  if (!RegExp(
    r'\b(?:deb[eo]n?|adeud[ao]n?|deuda|debiendo|preste|presto|prestaron|prestado|prestamo|fie|fio|fiaron|tienen?\s+que\s+(?:pagar|devolver))\b',
  ).hasMatch(n)) {
    return (n: n, plazo: null);
  }
  ({String n, String? plazo}) sin(RegExpMatch m) => (
    n: '${n.substring(0, m.start)} ${n.substring(m.end)}'
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim(),
    plazo: m[1],
  );
  final v = _venceDicho.firstMatch(n) ?? _paraDicho.firstMatch(n);
  // «le debo 50 para el lunes»; «Ana me tiene que pagar 50» sigue abajo.
  if (v != null && RegExp(r'\d').hasMatch(n.substring(0, v.start))) return sin(v);
  final presente = RegExp(
    r'\b(?:debo|deben?|adeudo|adeudan?|deuda|tienen?\s+que\s+(?:pagar|devolver))\b',
  ).hasMatch(n);
  for (final m in _plazoSuelto.allMatches(n)) {
    final d = m[1]!;
    if (d.startsWith('hoy') || RegExp(r'^\s+pasado').hasMatch(n.substring(m.end))) continue;
    // «desde el lunes» ya empezó; «le presté 50 el lunes», también.
    if (n.substring(m.start, m.end).trim().startsWith('desde')) continue;
    final ambiguo = RegExp(
      '^(?:(?:el|este|la)\\s+)?(?:${_diasSemana.join('|')})\$|^(?:el\\s+)?(?:dia\\s+)?\\d|quincena|^[a-z]+\$',
    ).hasMatch(d);
    if (presente || !ambiguo || d == 'manana') return sin(m);
  }
  return (n: n, plazo: null);
}

/// ¿[sigue] completa la deuda de [antes] (ya normalizados)? «Marco» + «me debe
/// 30», «Ana me debe 30» + «me paga el lunes».
bool sigueLaDeuda(String antes, String sigue) {
  if (RegExp(r'^(?:(?:el|la|mi|don|dona)\s+)?[a-z]+(?:\s+[a-z]+){0,2}$').hasMatch(antes) &&
      _esPersona(antes, AccionDeuda.prestamo, DireccionDeuda.meDeben) &&
      !RegExp(r'\b(?:[a-z]{2,}[aei]r|hoy|ayer|manana)\b').hasMatch(antes) &&
      RegExp(r'^me\s+(?:deben?|presto|fio|debia)\s.*\d').hasMatch(sigue)) {
    return true;
  }
  if (!hablaDeDeuda(antes)) return false;
  final m = _venceDicho.firstMatch(' $sigue') ??
      RegExp(
        '^\\s*(?:y\\s+)?(?:(?:hay|tengo)\\s+que|debo|voy\\s+a)\\s+(?:devolver|pagar)(?:sel[oa]s?|l[oa]s?|les?)?\\s+(?:(?:para|hasta|en|a)\\s+)?(?:$plazoRe)',
      ).firstMatch(' $sigue');
  return m != null && m.start == 0 && m.end == sigue.length + 1;
}

({String n, String? dia, String? plazo}) _limpiaDeuda(String texto) {
  var n = normalizarTexto(texto)
      .replaceAll(RegExp(r'[¿?¡!;:]|,(?!\d)'), ' ')
      .replaceAll(RegExp(r'\.+\s*$'), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  // «anota que…», «oye…» y lo que no cambia nada.
  n = n.replaceFirst(
    RegExp(
      r'^(?:(?:oye|matix|y|tambien|por\s*fa(?:vor)?|(?:anota|apunta|registra)(?:me)?(?:\s+ahi)?|que|yo|ya)\s+)+',
    ),
    '',
  );
  n = n.replaceFirst(RegExp(r'\bme\s+quede\s+debiendo\b'), 'quede debiendo');
  n = n.replaceAll(RegExp(r'\s*\b(?:todavia|aun|recien|ya)\b'), '').trim();
  // Las mil formas de decir «me debe» y «le debo».
  n = n
      .replaceFirst(
        RegExp(
          r'\b(?:quedo|quedaron|quedamos)\s+en\s+(?:que\s+)?(?:pagarme|devolverme|me\s+(?:paga|pagaba|devuelve|devolvia))(?=\s)|\b(?:prometio|dijo\s+que\s+va\s+a)\s+(?:pagarme|devolverme)(?=\s)',
        ),
        'me debe',
      )
      .replaceFirstMapped(
        RegExp(
          r'^(?:saque|pedi|compre|me\s+lleve)\s+(?:al\s+)?(?:fiado|credito)\s+(.*?\d.*?)\s+(?:donde|de|en|a|con)\s+(?=[a-z])',
        ),
        (m) => 'le debo ${m[1]} a ',
      )
      .replaceFirstMapped(
        RegExp(
          r'^(?:tengo\s+que|hay\s+que|voy\s+a|me\s+toca)\s+devolver(?:le)?\s+(?:a|al)\s+([a-z][a-z ]*?)\s+(?:los\s+)?(?=\d)',
        ),
        (m) => 'le debo a ${m[1]} ',
      )
      .replaceFirst(RegExp(r'(?<=\b(?:debe|deben|debo|presto|preste)\s)(?:lo\s+(?=del?\s)|(?:plata|dinero)\s+(?=.*\d))'), '');
  final p = _sacaPlazo(n);
  n = p.n;
  String? dia;
  n = n.replaceFirstMapped(
    RegExp(
      '\\b(?:(hoy|ayer|anoche|anteayer)|(?:el\\s+)(${_diasSemana.join('|')})(?:\\s+pasado)?)\\b(?!\\s+que\\s+viene)',
    ),
    (m) {
      dia = m[1] ?? m[2];
      return ' ';
    },
  );
  n = n.replaceFirst(RegExp(r'\s+(?:y\s+)?con\s+(?:eso|esa\s+plata)\b.*$'), '');
  // «préstamo de 500 a mi cuñado», «deuda con Rosa de 120», «me tiene que
  // pagar 50»: lo mismo con otras palabras.
  n = n
      .replaceFirst(RegExp(r'^prestamo\s+de\s+(?=.*\sa\s)'), 'le preste ')
      .replaceFirstMapped(
        RegExp(r'^(?:tengo\s+(?:una\s+)?)?deuda\s+(?:con|a)\s+(.+?)\s+(?:de|por)\s+(?=(?:s/)?\s*\d)(.+)$'),
        (m) => 'debo ${m[2]} a ${m[1]}',
      );
  if (dia == null) {
    n = n.replaceFirst(
      RegExp(r'\bme\s+tienen?\s+que\s+(?:pagar|devolver)(?=\s)'),
      'me debe',
    );
  }
  // «le presté plata a Juan»: falta cuánto.
  if (!RegExp(r'\d').hasMatch(n)) {
    n = n.replaceFirst(RegExp(r'\s+(?:plata|dinero|un\s+dinero)(?=\s|$)'), '');
  }
  // «los 70 que me debía».
  n = n.replaceFirst(
    RegExp(
      r'\s+que\s+(?:yo\s+)?(?:(?:me|le)\s+)?(?:debia|debe|debo|preste|presto|habia\s+prestado|estaba\s+debiendo)\b.*$',
    ),
    '',
  );
  return (n: n.replaceAll(RegExp(r'\s+'), ' ').trim(), dia: dia, plazo: p.plazo);
}

/// Entiende una frase de deudas. Con [cuentasNombres] se quitan del final
/// las cuentas dichas («a Juan con yape» → persona Juan).
OrdenDeuda? detectarDeuda(
  String texto, {
  List<String> cuentasNombres = const [],
  double? tipoCambio,
}) {
  if (texto.trim().isEmpty || texto.length > 120) return null;
  final limpia = _limpiaDeuda(texto);
  var n = limpia.n;
  if (n.isEmpty) return null;
  // Las deudas van en soles: lo dicho en dólares se convierte y se anota.
  final enDolares = RegExp(r'(?<=\d)\s*(?:dolares|dolar|usd)\b');
  final usd = enDolares.hasMatch(n);
  if (usd) n = n.replaceFirst(enDolares, '');
  // «… con yape» / «… por banco» al final no es parte del nombre.
  String? cuenta;
  for (final c in cuentasNombres) {
    final cn = normalizarTexto(c);
    final re = RegExp('\\s+(?:con|por|en|desde|a|al)\\s+(?:mi\\s+)?${RegExp.escape(cn)}(?=\\s|\$)');
    if (re.hasMatch(n)) {
      n = n.replaceFirst(re, '');
      cuenta = c;
      break;
    }
  }
  n = n.replaceFirst(
    RegExp(r'\s+(?:con|por|en)\s+(?:yape|plin|efectivo|transferencia)(?=\s|$)'),
    '',
  );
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
  final sinTodo = n.replaceFirst(
    RegExp(r'\s+(?:todo|completo|toda\s+(?:la|su)\s+deuda)(?=\s+(?:a|al)\s|$)'),
    '',
  );
  final todo = sinTodo != n;
  n = sinTodo;
  // El nombre se guarda como lo dijo, con sus tildes.
  final conTilde = {
    for (final w in texto.split(RegExp(r'[^\wáéíóúüñÁÉÍÓÚÜÑ]+')))
      normalizarTexto(w): w,
  };
  String comoLoDijo(String s) =>
      s.split(' ').map((w) => conTilde[w] ?? w).join(' ');
  // «… a Ana para el taxi»: el motivo del final no es parte del nombre.
  var motivo = '';
  final cola = RegExp(r'^(.+?)\s+(?:para|por)\s+([a-z][a-z ]*)$').firstMatch(n);
  for (final (frase, nota) in [
    (n, ''),
    if (cola != null) (cola.group(1)!, cola.group(2)!),
  ]) {
    for (final (re, accion, dir, gMonto, gPersona, gMotivo) in _formas) {
      final x = re.firstMatch(frase);
      if (x == null) continue;
      final dicho = gMonto == null ? null : montoDeTexto(x.group(gMonto)!);
      if (gMonto != null && dicho == null) continue;
      final monto = !usd || dicho == null ? dicho : enSoles(dicho, tipoCambio);
      var persona = gPersona == null ? '' : x.group(gPersona)!.trim();
      if (gPersona != null && !_esPersona(persona, accion, dir)) continue;
      // Un abono sin nombre («me pagaron 80») es plata que entró, no deuda.
      if (accion == AccionDeuda.abono && persona.isEmpty) continue;
      persona = persona.replaceFirst(RegExp(r'^(?:el|los|al)\s+'), '');
      motivo = (gMotivo == null ? null : x.group(gMotivo)) ?? nota;
      return OrdenDeuda(
        accion,
        dir,
        _cap(comoLoDijo(persona)),
        monto,
        cuenta: cuenta,
        nota: usd && dicho != null
            ? notaEnDolares(dicho, comoLoDijo(motivo.trim()))
            : comoLoDijo(motivo.trim()),
        dolares: usd ? dicho : null,
        dia: limpia.dia,
        plazo: limpia.plazo,
        todo: todo,
      );
    }
  }
  return null;
}

/// Nombres que terminan en «s» y no son cosas en plural.
const _nombresConS = {
  'carlos', 'marcos', 'lucas', 'andres', 'tomas', 'nicolas', 'jesus', //
  'moises', 'mercedes', 'dolores', 'lourdes', 'milagros', 'luis', 'matias',
  'elias', 'gladys', 'doris', 'ines', 'mis', 'los', 'las', 'unos',
};

bool _esPersona(String p, AccionDeuda accion, DireccionDeuda dir) {
  if (p.isEmpty) return false;
  final w = p.split(' ');
  if (w.length > 7) return false;
  // «me pagaron 500 de sueldo»: de qué fue, no quién.
  if (const {'de', 'del'}.contains(w.first)) return false;
  // «le pagué 30 a la luz» no es una persona.
  if (accion == AccionDeuda.abono &&
      dir == DireccionDeuda.debo &&
      RegExp(
        r'^(?:la|el|los|las|un|una)\s+(?!vecin|caser|senor|chic|profe|doctor|ti[oa]\b|duen|bodeguer)',
      ).hasMatch(p)) {
    return false;
  }
  // «me prestó 2 libros Ana»: son cosas, no plata.
  if (w.length > 1 && w.first.length > 3 && w.first.endsWith('s') && !_nombresConS.contains(w.first)) {
    return false;
  }
  return !RegExp(
    r'\b(?:que|para|por|con|en|me|le|les|se|no|si|cuando|y|dolares|soles|sol|lucas|plata|dinero|todo|nada|dias?|horas?|minutos|libros?|veces|tarea|crea|gaste|pague|compre|tengo|hay|cuanto|cuota|quien|quienes|prestado|ayer|manana|desde|hasta|quedamos|quedo)\b',
  ).hasMatch(p);
}
