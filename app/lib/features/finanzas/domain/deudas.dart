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
    this.todo = false,
  });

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

  /// El día pasado que se dijo, normalizado: «ayer», «lunes».
  final String? dia;

  DateTime fecha(DateTime hoy) {
    final h = DateTime(hoy.year, hoy.month, hoy.day);
    DateTime menos(int n) => DateTime(h.year, h.month, h.day - n);
    final d = dia;
    if (d == null) return h;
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

({String n, String? dia}) _limpiaDeuda(String texto) {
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
  return (n: n.replaceAll(RegExp(r'\s+'), ' ').trim(), dia: dia);
}

/// Entiende una frase de deudas. Con [cuentasNombres] se quitan del final
/// las cuentas dichas («a Juan con yape» → persona Juan).
OrdenDeuda? detectarDeuda(String texto, {List<String> cuentasNombres = const []}) {
  if (texto.trim().isEmpty || texto.length > 120) return null;
  final limpia = _limpiaDeuda(texto);
  var n = limpia.n;
  if (n.isEmpty) return null;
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
      final monto = gMonto == null ? null : montoDeTexto(x.group(gMonto)!);
      if (gMonto != null && monto == null) continue;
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
        nota: comoLoDijo(motivo.trim()),
        dia: limpia.dia,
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
  if (w.length > 5) return false;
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
    r'\b(?:que|para|por|con|en|me|le|les|se|no|si|cuando|y|dolares|soles|sol|lucas|plata|dinero|todo|nada|dias?|horas?|minutos|libros?|veces|tarea|crea|gaste|pague|compre|tengo|hay|cuanto|cuota|quien|quienes|prestado|ayer|manana)\b',
  ).hasMatch(p);
}
