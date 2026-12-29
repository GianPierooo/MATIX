/// De lo que se dijo a una lista de cosas para guardar, sin IA.
///
/// `prepararDicho` arregla el dictado y aplica las correcciones, `separarTrozos`
/// parte por significado y aquí cada trozo se clasifica solo, con su fecha
/// (futura para planes, pasada para lo que ya ocurrió) y lo que hereda del
/// anterior. Regla de oro: nada se pierde. Lo que no calza con nada queda
/// como [Cosa] con `segura: false` y se ofrece como tarea.
///
/// Puro: [ahora] es la hora de pared de Lima (`fechas_es.ahoraLima`).
library;

import '../../../core/comandos/fechas_ampliadas.dart';
import '../../../core/comandos/fechas_es.dart' show normFecha;
import '../nlu/tema_pregunta.dart' show esPreguntaSuelta;
import '../../finanzas/domain/deudas.dart';
import 'compartida.dart';
import 'cosa.dart';
import 'acomodar.dart' show sinEstorbo;
import 'dicho.dart';
import 'direccion_dicha.dart';
import 'hora_dudosa.dart';
import 'restriccion.dart';
import 'momentos.dart';
import 'plata_dicha.dart' show aclararPlata, todaviaNo;
import 'plata_y_metas.dart';
import 'relato.dart' show empiezaAccion;
import 'separar.dart';
import 'tiempo.dart';
import 'vocabulario.dart';

export 'cosa.dart';

const _mesNombre = [
  'enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto',
  'setiembre', 'octubre', 'noviembre', 'diciembre', //
];

DateTime _soloDia(DateTime d) => DateTime.utc(d.year, d.month, d.day);

String fechaDicha(DateTime d) => 'el ${d.day} de ${_mesNombre[d.month - 1]}';

/// "…, eso fue ayer": el día vale para todo lo ya hecho.
final _todoFue = RegExp(
  r'[,\s]+(?:y\s+)?(?:todo\s+)?(?:eso|esto|todo)\s+(?:fue|paso|ha\s+sido)\s+((?:ayer|anteayer|anoche|el\s+(?:lunes|martes|miercoles|jueves|viernes|sabado|domingo))(?:\s+pasado)?)$',
);

List<Cosa> entender(String texto, DateTime ahora) =>
    _conMomentos(texto, ahora) ?? _entenderTodo(texto, ahora);

/// "llamar al banco saliendo del trabajo": se lee como "en la tarde" y se
/// recuerda qué dijo. null si no hay nada de eso o si no es algo por hacer
/// ("gasté 20 saliendo del trabajo").
List<Cosa>? _conMomentos(String texto, DateTime ahora) {
  final s = sacarMomentos(texto);
  if (s == null) return null;
  final cs = _entenderTodo(s.texto, ahora);
  if (cs.any((c) => c.tipo != TipoCosa.tarea && c.tipo != TipoCosa.evento)) {
    return null;
  }
  // En orden: cada parte del día dicha, con su momento si vino de uno.
  final n = normFecha(s.texto);
  final dichas = <(String, MomentoDicho?)>[];
  for (final m in reFranjaDicha.allMatches(n)) {
    final k = s.en.indexOf(m.start);
    dichas.add((
      m[1] == 'manana' ? 'mañana' : m[1]!,
      k < 0 ? null : s.dichos[k],
    ));
  }
  if (dichas.where((x) => x.$2 != null).length != s.dichos.length) return null;
  final out = <Cosa>[];
  for (final c in cs) {
    final i = c.franja == null
        ? -1
        : dichas.indexWhere((x) => x.$1 == c.franja);
    final m = i < 0 ? null : dichas[i].$2;
    if (i >= 0) dichas.removeRange(0, i + 1);
    out.add(
      m == null
          ? c
          : c.copyWith(
              momento: MomentoDicho(m.momento, m.dicho, sinDia: !diceDia(c)),
              segura: true,
            ),
    );
  }
  // Se quedó sin dueño: mejor la frase tal como vino.
  return dichas.any((x) => x.$2 != null) ? null : out;
}

/// Si el día lo dijo (en esta parte o en la anterior) o lo puse yo.
bool diceDia(Cosa c) =>
    c.heredado ||
    c.recurrencia != null ||
    tiemposDe(normFecha(c.texto)).any((t) => t.dia);

List<Cosa> _entenderTodo(String texto, DateTime ahora) => [
  for (final linea in lineasDichas(texto))
    if (deudaVolteada(linea, ahora) case final v?) v else ..._entenderUna(linea, ahora),
];

List<Cosa> _entenderUna(String dicha, DateTime ahora) {
  final linea = sinEstorbo(dicha, ahora);
  if (linea.isEmpty) return const [];
  // Lo que se debe entre varios se lee aparte: partido por la "y" perdía a
  // uno y le cargaba todo al otro.
  final k = compartidaEn(linea, ahora);
  if (k != null) {
    return [
      if (k.antes.isNotEmpty) ..._entenderTodo(k.antes, ahora),
      ...k.cosas,
      if (k.despues.isNotEmpty) ..._entenderTodo(k.despues, ahora),
    ];
  }
  return [
    for (final c in _unSoloPago(linea, _entreSi(_entenderLinea(linea, ahora), ahora)))
      ..._conPrecio(resolverMitad(_sinCola(c)), ahora),
  ];
}

/// "pagué el cable y el teléfono 129": un solo pago, no uno sin monto y otro.
List<Cosa> _unSoloPago(String linea, List<Cosa> cs) {
  final n = normFecha(linea);
  final out = <Cosa>[];
  for (final c in cs) {
    final a = out.lastOrNull;
    if (a != null &&
        a.tipo == TipoCosa.gasto &&
        c.tipo == TipoCosa.gasto &&
        a.monto == null &&
        c.monto != null &&
        a.dia == c.dia &&
        _servicio.hasMatch(normFecha(a.titulo)) == _servicio.hasMatch(normFecha(c.titulo)) &&
        RegExp(r'^(?:el|la|los|las|un|una|unos|unas)\s').hasMatch(normFecha(c.titulo)) &&
        n.contains('${normFecha(a.titulo)} y ${normFecha(c.titulo)}')) {
      final t = c.titulo;
      final junto = '${a.titulo} y ${t[0].toLowerCase()}${t.substring(1)}';
      out.last = c.copyWith(titulo: junto, texto: 'pagué ${junto[0].toLowerCase()}${junto.substring(1)}');
      continue;
    }
    out.add(c);
  }
  return out;
}

final _servicio = RegExp(
  r'(?<![a-z])(?:luz|agua|cable|telefono|celular|internet|gas|mantenimiento|cochera|alquiler|colegio|pension)(?![a-z])',
);

/// "almorcé un menú de 13 soles": lo que comió y lo que le costó.
List<Cosa> _conPrecio(Cosa c, DateTime ahora) {
  if (c.tipo != TipoCosa.comida) return [c];
  final m = RegExp(
    r'\s+(?:de\s+|a\s+|por\s+|en\s+)?(\d[\d.]*)(?:\s+soles(?![a-z])|\s*$)',
  ).firstMatch(normFecha(c.titulo));
  if (m == null || c.titulo.length != normFecha(c.titulo).length) return [c];
  final v = double.tryParse(m[1]!);
  if (v == null || v <= 0) return [c];
  final que = '${c.titulo.substring(0, m.start)}${c.titulo.substring(m.end)}'.trim();
  final g = _entenderLinea('gasté ${m[1]} soles en ${que.isEmpty ? 'comida' : '${que[0].toLowerCase()}${que.substring(1)}'}', ahora);
  return g.length == 1 && g.single.tipo == TipoCosa.gasto
      ? [
          c.copyWith(titulo: que, texto: que),
          g.single.copyWith(titulo: que, inicio: c.dia),
        ]
      : [c];
}

/// "le presté 100 a mi cuñada, que anda ajustada, y": la deuda es lo primero.
Cosa _sinCola(Cosa c) {
  if (c.tipo != TipoCosa.deuda || c.deuda != null) return c;
  final o = detectarDeuda(c.texto);
  if (o != null && o.persona.isNotEmpty) return c;
  final corto = c.texto
      .replaceFirst(RegExp(r'\s+(?:que|porque|pero)\s.*$'), '')
      .replaceFirst(RegExp(r'[\s,]+(?:y|e)$'), '');
  final d = corto == c.texto ? null : detectarDeuda(corto);
  return d == null || d.persona.isEmpty || d.monto == null
      ? c
      : c.copyWith(texto: corto, titulo: corto);
}

Compartida? compartidaEn(String dicho, DateTime ahora) =>
    leerCompartida(
  dicho,
  ahora,
  gastoDe: (t) {
    final cs = _entenderLinea(t, ahora);
    return cs.length == 1 && cs.single.tipo == TipoCosa.gasto ? cs.single : null;
  },
  diaDe: (t) => diaDicho(t, ahora),
) ??
    leerDevueltos(dicho, ahora, (t) => _entenderLinea(t, ahora)) ??
    leerGrupo(dicho, ahora) ??
    switch (acomodada(dicho, ahora)) {
      final x? => Compartida('', const [], x),
      _ => null,
    };

/// El día de un tramo suelto, también si ya pasó: "ayer", "el lunes pasado".
DateTime? diaDicho(String tramo, DateTime ahora) {
  if (_pasadoDicho.hasMatch(normFecha(tramo))) {
    return _entenderLinea('gasté 10 en pan $tramo', ahora).firstOrNull?.dia;
  }
  return leerCuando(tramo, ahora).dia;
}

final _pasadoDicho = RegExp(
  '(?<![a-z])(ayer|anoche|anteayer|antier|el\\s+(?:$_semana)\\s+pasado)(?![a-z])',
);

/// Lo que una parte de la frase le dice a otra.
List<Cosa> _entreSi(List<Cosa> cs, DateTime ahora) {
  // "el 24 cenamos donde mis suegros": lo que aún no pasa no es comida.
  final hoy = _soloDia(ahora);
  final out = [
    for (final c in cs)
      if (c.tipo != TipoCosa.comida || c.dia == null)
        c
      else if (c.dia!.isAfter(hoy))
        c.copyWith(tipo: TipoCosa.evento, segura: true)
      else if (cs.length > 1 && hoy.difference(c.dia!).inDays > 10)
        // El 24 que pasó fue hace un mes: habla del que viene.
        c.copyWith(
          tipo: TipoCosa.evento,
          segura: true,
          inicio: DateTime.utc(c.dia!.year, c.dia!.month + 1, c.dia!.day),
        )
      else
        c,
  ];
  if (out.length < 2) return out;
  // "ayer almorcé chaufa y puse 32": los dos fueron ayer.
  final dia = _pasadoDicho.firstMatch(normFecha(cs.first.texto))?[1];
  if (dia != null) {
    final d = _diaPasado(dia, ahora);
    for (final (i, c) in out.indexed) {
      if (i > 0 &&
          c.tipo.esPasado &&
          !tiemposDe(normFecha(c.texto)).any((t) => t.dia) &&
          !RegExp(r'\b(?:hoy|ahora|ahorita|recien)\b').hasMatch(normFecha(c.texto))) {
        out[i] = c.copyWith(texto: '${c.texto} $dia', inicio: d);
      }
    }
  }
  // "despiértame mañana a las 6 y recuérdame llevar el paraguas", "partido el
  // viernes y hay que pagar la cancha": lo segundo es para ese día.
  if (out.length == 2 &&
      (out[0].tipo == TipoCosa.alarma || out[0].tipo == TipoCosa.evento) &&
      out[0].dia != null &&
      out[0].dia!.isAfter(hoy) &&
      diceDia(out[0]) &&
      out[0].recurrencia == null &&
      out[1].tipo == TipoCosa.tarea &&
      out[1].inicio == null &&
      out[1].recurrencia == null &&
      RegExp(r'^(?:y\s+)?(?:recuerdame|acuerdame|hay\s+que|tengo\s+que|(?:ahi|alla)\s)')
          .hasMatch(normFecha(out[1].texto))) {
    final antes = out[0].conHora && out[0].inicio!.hour < 9
        ? out[0].inicio!
        : out[0].dia!.add(const Duration(hours: 9));
    out[1] = out[1].copyWith(inicio: antes, heredado: true);
  }
  // "el vuelo sale a las 6 de la mañana, hay que estar a las 4": antes.
  for (var i = 1; i < out.length; i++) {
    final a = out[i - 1];
    if (a.tipo == TipoCosa.evento &&
        a.dia != null &&
        !a.conHora &&
        out[i].conHora &&
        RegExp(r'\b(?:estar|llegar|salir)\b').hasMatch(normFecha(out[i].texto)) &&
        !tiemposDe(normFecha(out[i].texto)).any((t) => t.dia)) {
      final h = out[i].inicio!;
      out[i] = out[i].copyWith(
        inicio: a.dia!.add(Duration(hours: h.hour, minutes: h.minute)),
      );
    }
    final c = out[i], otra = c.alternativa;
    if (otra != null &&
        a.conHora &&
        a.inicio != null &&
        RegExp(r'\b(?:estar|llegar|salir)\b').hasMatch(normFecha(c.texto)) &&
        c.inicio!.isAfter(a.inicio!) &&
        otra.isBefore(a.inicio!) &&
        a.inicio!.difference(otra).inHours <= 5) {
      out[i] = c.copyWith(inicio: otra);
    }
  }
  return out;
}

/// Un salto de línea separa siempre: lo de una línea no pasa a otra. Siguen
/// juntas una lista con su encabezado ("gastos de hoy:") y una corrección
/// ("mejor a las 6").
List<String> lineasDichas(String texto) {
  final out = <String>[];
  var enLista = false;
  String? verbo;
  for (final cruda in texto.split(RegExp(r'[\r\n]+'))) {
    final l = cruda.trim();
    if (l.isEmpty) continue;
    final n = normFecha(l);
    if (out.isNotEmpty &&
        (enLista ||
            RegExp(r'^(?:mejor|digo|no\s*,|perdon|corrijo)(?![a-z])').hasMatch(n))) {
      out.last = '${out.last}${out.last.endsWith(':') ? '' : ','} $l';
      continue;
    }
    enLista = l.endsWith(':');
    // "comprar pan / leche / huevos": la lista de compras sigue.
    final v = RegExp(r'^(?:comprar|traer|llevar)(?=\s)').firstMatch(n)?[0];
    final suelta =
        verbo != null &&
        v == null &&
        RegExp(r'^[a-zñ]+(?:\s+(?:de\s+)?[a-zñ]+)?$').hasMatch(n) &&
        tiemposDe(n).isEmpty &&
        !reInfDebil.hasMatch(n) &&
        !rePregunta.hasMatch(n) &&
        !reCharla.hasMatch(n) &&
        !reEntreno.hasMatch(n);
    if (!suelta) verbo = v;
    out.add(suelta ? '$verbo $l' : l);
  }
  return out;
}

List<Cosa> _entenderLinea(String texto, DateTime ahora) {
  final s = prepararDicho(texto, ahora);
  if (s.isEmpty) return const [];
  final corte = quitarRestriccion(s, ahora);
  if (corte != null) {
    final cs = _entenderPreparado(corte.resto, ahora);
    if (cs.length == 1 &&
        (cs.single.tipo == TipoCosa.tarea || cs.single.tipo == TipoCosa.evento)) {
      final c = cs.single;
      return [c.copyWith(segura: true, noAntes: corte.desde)];
    }
  }
  final n = normFecha(s);
  final fue = n.length == s.length ? _todoFue.firstMatch(n) : null;
  if (fue != null && fue.start > 0) {
    final dia = _diaPasado(fue[1]!, ahora);
    return [
      for (final c in _entenderPreparado(s.substring(0, fue.start), ahora))
        c.tipo.esPasado && !tiemposDe(normFecha(c.texto)).any((t) => t.dia)
            ? c.copyWith(texto: '${c.texto} ${fue[1]}', inicio: dia)
            : c,
    ];
  }
  return _entenderPreparado(s, ahora);
}

List<Cosa> _entenderPreparado(String dicho, DateTime ahora) {
  final s = aclararPlata(dicho);
  // "mi meta es leer 12 libros": el anuncio va con lo primero.
  final n = normFecha(s);
  final meta = n.length == s.length ? reMetaDicha.firstMatch(n) : null;
  final separados = meta == null && esUnSoloPago(s, ahora)
      ? [Trozo(s)]
      : meta == null
      ? separarTrozos(s)
      : [
          for (final (i, t) in separarTrozos(s.substring(meta.end)).indexed)
            i == 0 ? Trozo('${s.substring(0, meta.end)}${t.texto}') : t,
        ];
  final trozos = [
    for (final t in _juntar([
      for (final t in separados)
        for (final (i, x) in partirPagos(t.texto).indexed)
          Trozo(x, conector: i == 0 ? t.conector : 'y'),
    ]))
      for (final (i, x) in _variasFechas(t.texto, ahora).indexed)
        i == 0 ? Trozo(x, conector: t.conector) : Trozo(x, conector: 'y'),
  ];
  final out = <Cosa>[];
  for (final t in trozos) {
    final texto = _mismaHora(
      _relativoAlAnterior(t.texto, out),
      out,
    ).replaceFirstMapped(_diaSuelto, (m) => 'el ${m[0]}');
    var c = _leer(texto, ahora, out);
    if (c == null) continue;
    if (c.tipo == TipoCosa.gasto && todaviaNo(texto)) {
      c = _tarea(texto, texto, ahora, out);
    }
    final antes = out.lastOrNull;
    // "invité el desayuno a mis practicantes, me salió 34": es su precio.
    if (antes != null &&
        c.tipo == TipoCosa.gasto &&
        c.monto != null &&
        antes.tipo == TipoCosa.gasto &&
        antes.monto == null &&
        _soloPrecio.hasMatch(normFecha(texto))) {
      out.last = antes.copyWith(
        monto: c.monto,
        texto: '${antes.texto} ${c.monto} soles',
      );
      continue;
    }
    // "nos tomamos unas chelas y puse 45": lo primero es la nota del gasto.
    if (antes != null &&
        (c.tipo == TipoCosa.gasto || c.tipo == TipoCosa.ingreso) &&
        c.monto != null &&
        !antes.segura &&
        antes.tipo == TipoCosa.tarea &&
        antes.monto == null &&
        !suyosFuturos(normFecha(antes.texto)) &&
        !reInfDebil.hasMatch(normFecha(antes.texto)) &&
        _soloMontoPlata.hasMatch(normFecha(texto))) {
      final nota = _quitarTiempoInicial(antes.texto);
      final junto = _leer(
        '$texto en ${nota.resto} ${nota.tiempo}'.trim(),
        ahora,
        const [],
      );
      if (junto != null && junto.tipo == c.tipo && junto.monto == c.monto) {
        out.last = junto;
        continue;
      }
    }
    out.add(c);
  }
  return _heredarAtras(trozos, out, ahora);
}

const _semana = 'lunes|martes|miercoles|jueves|viernes|sabado|domingo';
const _meses =
    'enero|febrero|marzo|abril|mayo|junio|julio|agosto|septiembre|setiembre|octubre|noviembre|diciembre';
const _suHora =
    '(?:\\s+a\\s+las?\\s+\\d{1,2}(?::\\d{2})?(?:\\s?[ap]m|\\s+de\\s+la\\s+(?:manana|tarde|noche))?)?';
const _unaFecha =
    'el\\s+(?:(?:$_semana)\\s+)?\\d{1,2}(?:\\s+de\\s+(?:$_meses))?(?![\\d:.])$_suHora|el\\s+(?:$_semana)(?![a-z])$_suHora';
final _listaFechas = RegExp(
  '(?<![a-z])(?:$_unaFecha)'
  '(?:(?:\\s*,\\s*y\\s+|\\s*,\\s*|\\s+y\\s+)(?:$_unaFecha|\\d{1,2}(?:\\s+de\\s+(?:$_meses))?$_suHora(?![\\d:.])))+'
  '(?=\\s*\$|\\s*,|\\s+(?:de|a|en|con|por|desde|tengo|hay|para)\\s)',
);

/// "reunión el 10 y el 14 de enero a las 5": dos reuniones. El mes y la hora
/// dichos una vez valen para todas.
List<String> _variasFechas(String texto, DateTime ahora) {
  final n = normFecha(texto);
  if (n.length != texto.length ||
      rePregunta.hasMatch(n) ||
      reOrden.hasMatch(n)) {
    return [texto];
  }
  final m = _listaFechas.firstMatch(n);
  if (m == null) return [texto];
  final antes = texto.substring(0, m.start), despues = texto.substring(m.end);
  final fechas = texto
      .substring(m.start, m.end)
      .split(RegExp(r'\s*,\s*(?:y\s+)?|\s+y\s+'));
  String? mes, hora;
  for (var i = fechas.length - 1; i >= 0; i--) {
    var f = fechas[i];
    if (!f.startsWith(RegExp('el ', caseSensitive: false))) f = 'el $f';
    final suMes = RegExp(' de (?:$_meses)', caseSensitive: false).firstMatch(f);
    if (suMes != null) {
      mes = suMes[0];
    } else if (mes != null && RegExp(r'\d').hasMatch(f)) {
      f = f.replaceFirstMapped(
        RegExp('^(el (?:\\p{L}+ )?\\d{1,2})', caseSensitive: false, unicode: true),
        (x) => '${x[1]}$mes',
      );
    }
    final suHora = RegExp(r' a las? \d.*$', caseSensitive: false).firstMatch(f);
    if (suHora != null) {
      hora = suHora[0];
    } else if (hora != null) {
      f = '$f$hora';
    }
    fechas[i] = f;
  }
  final out = [for (final f in fechas) '$antes$f$despues'.trim()];
  // Solo planes: "gasté 20 el 10 y el 14" no son dos gastos.
  for (final x in out) {
    final c = _leer(x, ahora, const []);
    if (c == null ||
        c.inicio == null ||
        c.titulo.trim().isEmpty ||
        c.tipo != TipoCosa.evento && c.tipo != TipoCosa.tarea) {
      return [texto];
    }
  }
  return out;
}

final _soloMontoPlata = RegExp(
  '^(?:(?:me|le|les|nos)\\s+)?[a-z]+\\s+$montoRe\$',
);

/// "jueves descanso": sin el "el" delante también es el día.
final _diaSuelto = RegExp(
  r'^(?:lunes|martes|mi[eé]rcoles|jueves|viernes|s[aá]bado)(?=\s+[a-záéíóúñ])',
  caseSensitive: false,
);

final _soloPrecio = RegExp(
  '^(?:(?:me|nos)\\s+)?(?:costo|costaron|salio|salieron|cobraron)\\s+(?:a\\s+|en\\s+|como\\s+)?$montoRe\$',
);

/// "física el martes a las 7, historia el miércoles a la misma hora".
String _mismaHora(String s, List<Cosa> previas) {
  final c = previas.lastOrNull;
  if (c == null || !c.conHora || c.inicio == null) return s;
  // "me desperté a las 6 y mañana alarma a la misma hora": la de levantarse.
  final h = c.tipo == TipoCosa.sueno ? c.fin ?? c.inicio! : c.inicio!;
  return s.replaceFirst(
    RegExp(r'\ba\s+(?:la\s+misma|esa(?:\s+misma)?)\s+hora\b', caseSensitive: false),
    'a las ${h.hour % 12 == 0 ? 12 : h.hour % 12}:${h.minute.toString().padLeft(2, '0')}${h.hour < 12 ? 'am' : 'pm'}',
  );
}

/// "el martes viene el pintor y tengo que mover los muebles un día antes": el
/// día se cuenta desde lo anterior.
String _relativoAlAnterior(String s, List<Cosa> previas) {
  final d = previas.lastOrNull?.dia;
  if (d == null) return s;
  final n = normFecha(s);
  final m = RegExp(
    r'\b(?:(un|dos|tres|\d)\s+dias?\s+(antes|despues)|(?:el|al)\s+dia\s+(anterior|siguiente))$',
  ).firstMatch(n);
  if (m == null || n.length != s.length) return s;
  final k = switch (m[1]) {
    null || 'un' => 1,
    'dos' => 2,
    'tres' => 3,
    final x => int.parse(x),
  };
  final atras = m[2] == 'antes' || m[3] == 'anterior';
  return '${s.substring(0, m.start)}${fechaDicha(d.add(Duration(days: atras ? -k : k)))}';
}

/// Trozos que en realidad son de la misma cosa: "me acosté a las 12 y me
/// desperté a las 7", "comí pan y tomé café", "ya terminé el ensayo, bórralo".
List<Trozo> _juntar(List<Trozo> ts) {
  final out = <Trozo>[];
  for (final t in ts) {
    final n = normFecha(t.texto);
    if (out.isNotEmpty) {
      final a = normFecha(out.last.texto);
      final reves = pagoAlReves(out.last.texto, t.texto);
      if (reves != null) {
        out
          ..removeLast()
          ..add(Trozo(reves));
        continue;
      }
      // "Marco | me debe 30", "Ana me prestó 150 | y hay que devolverla en
      // enero": es la misma deuda.
      if (sigueLaDeuda(a, n)) {
        out.add(Trozo('${out.removeLast().texto}${RegExp(r'^me\s').hasMatch(n) && !a.contains(' me ') ? '' : ','} ${t.texto}'));
        continue;
      }
      if (sigueElPago(a, n)) {
        out.add(Trozo('${out.removeLast().texto}, ${t.texto}'));
        continue;
      }
      final sueno =
          reSueno.hasMatch(a) &&
          RegExp(
            r'^(?:me\s+)?(?:desperte|levante|pare\s+a|abri\s+los\s+ojos)',
          ).hasMatch(n) &&
          !RegExp(r'desperte|levante').hasMatch(a);
      // "tengo ropa por planchar, el sábado le doy a eso": el día es suyo.
      final eco = tiempoAl(n);
      if (eco != null &&
              RegExp(
                r'^\s*(?:(?:lo|la|los|las)\s+(?:hago|veo|termino|acabo|resuelvo)|le\s+(?:doy|entro)|me\s+(?:pongo|encargo))(?:\s+(?:a|con|de)\s+(?:eso|ello))?\s*$',
              ).hasMatch(n.substring(eco.fin)) ||
          RegExp(r'^se\s+me\s+(?:acabo|termino)\s').hasMatch(a) &&
              RegExp(
                r'^(?:hay\s+que|tengo\s+que|debo|toca)?\s*(?:comprar|traer|pedir)\s+(?:mas|otr[oa])',
              ).hasMatch(n)) {
        out.add(
          Trozo(
            '${out.removeLast().texto} ${eco == null ? t.texto : t.texto.substring(0, eco.fin)}',
          ),
        );
        continue;
      }
      // "netflix, pagar netflix": lo primero solo anuncia lo segundo.
      if (RegExp(r'^[a-zñ]+(?:\s[a-zñ]+)?$').hasMatch(a) &&
          tiemposDe(a).isEmpty &&
          reInfDebil.hasMatch(n.replaceFirst(RegExp(r'^(?:(?:hay|tengo)\s+que|debo|toca)\s+'), '')) &&
          RegExp('\\s$a(?:\\s|\$)').hasMatch(n)) {
        out
          ..removeLast()
          ..add(t);
        continue;
      }
      // "ir a Puno por el velorio, hoy en la noche salgo": su fecha.
      final sale = tiempoAl(n);
      if (sale != null &&
          !sale.pasado &&
          n.length == t.texto.length &&
          RegExp(r'^\s*(?:(?:salgo|salimos|viajo|viajamos|parto|voy|vamos|(?:l[oa]\s+)?(?:entrego|presento|empiezo|arranco|toca|vence|cierra|cierran)))\s*$')
              .hasMatch(n.substring(sale.fin)) &&
          tiemposDe(a).isEmpty &&
          !reCharla.hasMatch(a) &&
          !rePregunta.hasMatch(a)) {
        out.add(
          Trozo('${out.removeLast().texto} ${t.texto.substring(0, sale.fin)}'),
        );
        continue;
      }
      // "me dejaron una monografía, es para el 15": su fecha.
      final para = RegExp(
        r'^(?:y\s+)?(?:(?:es|era|seria|va|vence|se\s+entrega|la\s+entrega\s+es|toca|lo\s+(?:entrego|presento)|la\s+(?:entrego|presento))\s+)+(?=para\s|el\s|este\s|manana|hoy|pasado|la\s|a\s)',
      ).firstMatch(n);
      final suya = para == null ? null : tiempoAl(n, para.end);
      if (suya != null &&
          suya.fin == n.length &&
          n.length == t.texto.length &&
          tiemposDe(a).isEmpty &&
          !reCharla.hasMatch(a) &&
          !rePregunta.hasMatch(a)) {
        out.add(
          Trozo('${out.removeLast().texto} ${t.texto.substring(para!.end)}'),
        );
        continue;
      }
      // "mañana vence el recibo del internet, hay que pagarlo".
      final eso = RegExp(
        r'^(?:(?:hay|tengo)\s+que\s+|debo\s+|toca\s+|falta\s+|(?:lo\s+)?voy\s+a\s+)?(pagar|recoger|entregar|renovar|revisar|devolver|responder|firmar)l[oa]s?(\s+.+)?$',
      ).firstMatch(n);
      final llego = RegExp(
        r'^(?:ya\s+)?(?:(?:me|nos)\s+)?(?:vencen?|llego|llegaron|vino|vinieron|toca|salio)\s+(?=(?:el|la|los|las|mi|mis|un|una)\s)',
      );
      if (eso != null && a.length == out.last.texto.length) {
        final ini = _quitarTiempoInicial(out.last.texto);
        final v = llego.firstMatch(normFecha(ini.resto));
        if (v != null) {
          out
            ..removeLast()
            ..add(
              Trozo(
                'tengo que ${eso[1]} ${ini.resto.substring(v.end)}${eso[2] ?? ''} ${ini.tiempo}'
                    .trim(),
              ),
            );
          continue;
        }
      }
      // "la luz vino 86 y ya la pagué": es lo mismo.
      if (RegExp(
            r'^(?:ya\s+)?(?:la|lo|las|los)\s+(?:pague|cancele|compre|anote)$',
          ).hasMatch(n) &&
          RegExp(r'\d').hasMatch(a)) {
        continue;
      }
      // "me falta el sobre, hay que comprarlo": el qué está atrás.
      if (RegExp(
            r'^(?:(?:hay|tengo)\s+que\s+|debo\s+)?(?:comprar|conseguir|traer|pedir|pagar|recoger|buscar)(?:l[oa]s?)?$',
          ).hasMatch(n) &&
          RegExp(r'\b(?:falta|sin|acabo|termino|malogro)\b').hasMatch(a)) {
        out.add(Trozo('recuérdame ${out.removeLast().texto} ${t.texto}'));
        continue;
      }
      if (RegExp(r'^(?:baje|subi)\s.*kilos?').hasMatch(a) &&
              rePeso.hasMatch(n) ||
          reCharla.hasMatch(a) &&
              reCharla.hasMatch(n) &&
              !rePregunta.hasMatch(n)) {
        out.removeLast();
        out.add(
          Trozo(
            reCharla.hasMatch(n)
                ? '${ts[ts.indexOf(t) - 1].texto} ${t.texto}'
                : t.texto,
          ),
        );
        continue;
      }
      final orden = reOrdenAlFinal.matchAsPrefix(n) != null;
      if (sueno || orden) {
        out.add(Trozo('${out.removeLast().texto} y ${t.texto}'));
        continue;
      }
      final beber = RegExp(r'^(?:me\s+)?tome\s+').firstMatch(n);
      if (beber != null &&
          reComida.hasMatch(a) &&
          !reAgua.hasMatch(a) &&
          !reAgua.hasMatch(n) &&
          !tiemposDe(n).any((x) => x.hora)) {
        out.add(
          Trozo('${out.removeLast().texto} y ${t.texto.substring(beber.end)}'),
        );
        continue;
      }
    }
    out.add(t);
  }
  return out;
}

// ── Una cosa ───────────────────────────────────────────────────────────────

String _cortar(String s, RegExp re) {
  final m = re.matchAsPrefix(normFecha(s));
  return m == null ? s : s.substring(m.end).trim();
}

bool _es(RegExp re, String s) => re.hasMatch(normFecha(s));

/// Separa el tiempo del inicio ("hoy", "ayer", "el lunes a las 5").
({String tiempo, String resto}) _quitarTiempoInicial(String s) {
  final t = tiempoAl(normFecha(s));
  if (t == null) return (tiempo: '', resto: s);
  return (
    tiempo: s.substring(0, t.fin),
    resto: s.substring(t.fin).replaceFirst(RegExp(r'^[\s,]+'), ''),
  );
}

Cosa? _leer(String original, DateTime ahora, List<Cosa> previas) {
  var s = original.replaceFirst(RegExp(r'^[\s,.;:]+|[\s,;:]+$'), '').trim();
  // "despiértame a las 5, que tengo vuelo a las 9": explica, no pregunta.
  if (previas.isNotEmpty &&
      !original.contains('?') &&
      RegExp(r'^que\s+(?:tengo|hay)\s.*\d').hasMatch(normFecha(s))) {
    s = s.substring(3).trim();
  }
  // "anota que ... y que mañana hay que cambiarlo".
  if (previas.isNotEmpty && !original.contains('?')) {
    s = s.replaceFirst(
      RegExp(
        r'^que\s+(?=(?:ya|yo|mañana|manana|hoy|el|la|los|las|mi|le|les|hay|compre|tome|vaya|lleve|recoja|pague|haga)\s)',
        caseSensitive: false,
      ),
      '',
    );
  }
  s = s.replaceFirst(RegExp(r'^yo\s+', caseSensitive: false), '');
  if (s.isEmpty) return null;
  final n = normFecha(s);

  if (controlDicho(n) != null) {
    return Cosa(tipo: TipoCosa.charla, texto: s, titulo: s);
  }
  if (rePreguntaAlarma.hasMatch(n)) {
    return Cosa(tipo: TipoCosa.pregunta, texto: s, titulo: s);
  }
  // Pedidos sobre lo que ya existe, preguntas y charla: van enteros.
  if (reAlarma.hasMatch(_quitarTiempoInicial(n).resto))
    return _alarma(s, ahora, previas);
  // "no quiero gastar más de 500 este mes": un propósito, no charla.
  if (RegExp(r'^no\s+quiero\s+(?:volver\s+a\s+)?[a-z]+[aei]r(?:me)?\s').hasMatch(n)) {
    final m = cosaDePlataOMeta('mi meta es no ${s.substring(n.indexOf('quiero') + 7)}', ahora);
    if (m?.meta?.limite != null) {
      return m!.copyWith(texto: s, meta: m.meta!.conDuda);
    }
  }
  // "no tengo ni un ferro": no gastó diez céntimos.
  // "tengo que comprar papa, que ya no hay ni para la cena" sí pide algo.
  if (RegExp(r'^(?:[a-z]+\s+){0,4}?no\s+(?:tengo|me\s+queda|hay|traje)\s+ni\s').hasMatch(n) &&
      !empiezaAccion(n)) {
    return Cosa(tipo: TipoCosa.charla, texto: s, titulo: s);
  }
  final fijo = _fijo(s, n);
  if (fijo != null && fijo.tipo == TipoCosa.pregunta) return fijo;

  // Prestado, fiado o que se debe: va a Deudas, nunca a gastos ni ingresos.
  final prestamo = detectarDeuda(s);
  if (prestamo?.accion == AccionDeuda.prestamo ||
      hablaDeDeuda(s) ||
      prestamo?.accion == AccionDeuda.abono &&
          (prestamo!.todo || RegExp(r'\bdevolvi\b').hasMatch(n))) {
    // "mi primo me pagó 45, me debe todavía 30": sigue hablando del primo.
    final de = prestamo != null && prestamo.persona.isEmpty && previas.isNotEmpty
        ? detectarDeuda(previas.last.texto)?.persona ?? ''
        : '';
    return Cosa(
      tipo: TipoCosa.deuda,
      texto: de.isEmpty
          ? s
          : prestamo!.direccion == DireccionDeuda.debo
          ? '$s a $de'
          : '$de $s',
      titulo: _mayus(s),
      monto: prestamo?.monto,
    );
  }
  if (fijo != null) return fijo;
  // "mañana pago 80 de internet", "quiero ahorrar 500 para marzo".
  final plata = cosaDePlataOMeta(s, ahora, previa: previas.lastOrNull);
  if (plata != null) return plata;

  // "mañana no hay clase": un dato, no algo por hacer.
  final sinEvento = _noHay.firstMatch(_quitarTiempoInicial(n).resto);
  if (sinEvento != null) {
    final q = _cuando(s, ahora, previas);
    final d = q.lectura?.inicio;
    final t = d == null ? q.titulo : '${q.titulo} (${fechaDicha(d)})';
    return Cosa(
      tipo: TipoCosa.apunte,
      texto: 'anota: $t',
      titulo: t,
noVa: sinEvento[1]!.replaceFirst(RegExp(r's$'), ''),
      inicio: d,
    );
  }
  // "audífonos a 45 en Polvos Azules": una compra dicha con su precio.
  final compra = RegExp(
    r'^((?:[a-z]+\s+){0,2}[a-z]+)\s+a\s+(\d+(?:[.,]\d{1,2})?)(\s+soles)?(\s+en\s+.+)?$',
  ).firstMatch(n);
  if (compra != null &&
      (compra[3] != null || compra[4] != null) &&
      s.length == n.length &&
      tiemposDe(n).isEmpty &&
      !reSustEvento.hasMatch(n) &&
      !reIngreso.hasMatch(n) &&
      !esImperativo(n) &&
      !RegExp(
        r'^(?:[a-z]+[aei]r(?:me|lo|la|le|los|las)?|no|si|que|voy|iba|llegue|baje|subi|me|se|le)\s|\b(?:esta|estan|estaba|cuestan?|venden?|vendo|vendi|vi|habia|sube|bajo|subio)\b',
      ).hasMatch(n)) {
    final que = s.substring(0, compra[1]!.length);
    final lugar = compra[4] == null
        ? ''
        : s.substring(n.length - compra[4]!.length);
    return Cosa(
      tipo: TipoCosa.gasto,
      texto: 'gasté ${compra[2]} en $que$lugar',
      titulo: _mayus('$que$lugar'),
      monto: double.parse(compra[2]!.replaceAll(',', '.')),
    );
  }
  // "la clave es llegar temprano": una idea, tal cual la dijo.
  if (RegExp(
    r'^(?:la\s+clave|lo\s+(?:importante|principal|mejor)|el\s+(?:truco|secreto|chiste))\s+(?:es|esta\s+en)\s',
  ).hasMatch(n)) {
    return Cosa(tipo: TipoCosa.apunte, texto: 'anota: $s', titulo: _mayus(s));
  }

  // "apunta que gasté 18", "anótame junta mañana": lo que manda es lo que
  // sigue; si no es nada conocido, es un apunte.
  final esApunte = reApunte.firstMatch(n);
  if (esApunte != null && esApunte.end < n.length) {
    final t = s.substring(esApunte.end).trim();
    return Cosa(tipo: TipoCosa.apunte, texto: 'anota: $t', titulo: _mayus(t));
  }
  // "anota: preguntar al profe": con dos puntos lo dicta tal cual.
  final literal = RegExp(
    r'^(?:anota|apunta)(?:me)?\s*:\s*|^(?:anota|apunta)(?:me)?\s+(?=(?:la|una)\s+receta\b)',
  ).firstMatch(n);
  if (literal != null && !RegExp(r'\d').hasMatch(n)) {
    final t = s.substring(literal.end).trim();
    if (t.isNotEmpty)
      return Cosa(tipo: TipoCosa.apunte, texto: 'anota: $t', titulo: _mayus(t));
  }
  var cuerpo = s;
  var pidioTarea = false, pidioEvento = false, pidioAnotar = false;
  final inicial = _quitarTiempoInicial(s);
  var antes = '';
  if (inicial.tiempo.isNotEmpty) {
    antes = inicial.tiempo;
    cuerpo = inicial.resto;
  }
  cuerpo = _cortar(
    cuerpo,
    RegExp(
      r'(?:urgente|importante|bueno|oye|ah|y|(?:no[,\s]+)?mejor)[,\s]+|q(?:ue)?\s+(?=el\s|la\s|los\s|las\s|tengo\s+(?:que|q)\s|hay\s|vuelva|gaste|me\s)',
    ),
  );
  if (_es(_dijoQue, cuerpo)) {
    cuerpo = _cortar(cuerpo, _dijoQue);
    pidioTarea = true;
  }
  for (var i = 0; i < 3; i++) {
    final previo = cuerpo;
    if (_es(reAgendar, cuerpo)) {
      cuerpo = _cortar(cuerpo, reAgendar);
      pidioEvento = true;
    } else if (_es(reCreaTarea, cuerpo) &&
        !_es(RegExp(r'^(?:una|otra)\s+(?!de|para)'), cuerpo)) {
      cuerpo = _cortar(cuerpo, reCreaTarea);
      pidioTarea = true;
    } else if (_es(reRecordar, cuerpo)) {
      cuerpo = _cortar(cuerpo, reRecordar);
      pidioTarea = true;
    } else if (_es(reAnotar, cuerpo)) {
      cuerpo = _cortar(cuerpo, reAnotar);
      pidioAnotar = true;
    }
    if (cuerpo == previo) break;
  }
  if (cuerpo.isEmpty)
    return antes.isEmpty && !pidioTarea
        ? null
        : _tarea(s, s, ahora, previas, segura: false);
  final conAntes = antes.isEmpty ? cuerpo : '$antes $cuerpo';

  if (!pidioTarea && !pidioEvento) {
    final hecho = _pasado(cuerpo, antes, ahora, previas, anotar: pidioAnotar);
    if (hecho != null) return hecho;
  }

  // Quita "tengo que", "hay que"... y mira el verbo.
  final sinTiempo = _quitarTiempoInicial(cuerpo);
  if (sinTiempo.tiempo.isNotEmpty) {
    antes = '$antes ${sinTiempo.tiempo}'.trim();
    cuerpo = sinTiempo.resto;
  }
  var deber = false;
  if (_es(reDeber, cuerpo) && !_es(reTengoEvento, cuerpo)) {
    cuerpo = _cortar(cuerpo, reDeber);
    deber = true;
    final otra = _quitarTiempoInicial(cuerpo);
    if (otra.tiempo.isNotEmpty && otra.resto.isNotEmpty) {
      antes = '$antes ${otra.tiempo}'.trim();
      cuerpo = otra.resto;
    }
  }
  if (cuerpo.isEmpty)
    return _tarea(conAntes, conAntes, ahora, previas, segura: false);
  final completo = antes.isEmpty ? cuerpo : '$cuerpo, $antes';
  final nc = normFecha(cuerpo);
  final tramos = tiemposDe(normFecha(completo));
  final hayHora = tramos.any(
    (t) =>
        t.hora &&
        RegExp(
          r'\d|mediodia',
        ).hasMatch(normFecha(completo).substring(t.ini, t.fin)),
  );
  final hayDia = tramos.any((t) => t.dia);
  final esVerbo =
      !reSustEvento.hasMatch(nc) &&
      (reInfFuerte.hasMatch(nc) ||
          reInfDebil.hasMatch(nc) ||
          esImperativo(nc));

  // "trotar no pude": lo que no hizo no es un pendiente seguro; se pregunta.
  if (!pidioTarea && RegExp(r'\bno\s+(?:pude|alcance|llegue)$').hasMatch(nc)) {
    return _tarea(completo, s, ahora, previas, segura: false);
  }
  // "viaje a Arequipa del 10 al 14 de enero": ocupa esos días.
  if (reRangoDias.hasMatch(normFecha(completo)) && !hayHora) {
    return _evento(completo, s, ahora, previas);
  }
  if (pidioTarea) return _tarea(completo, s, ahora, previas);
  if (pidioEvento) return _evento(completo, s, ahora, previas);
  if (esVerbo) {
    // "ir donde el traumatólogo el miércoles a las 5:30" es una cita; "ver la
    // final con los primos el viernes a las 9", un plan.
    final plan =
        hayHora &&
        (RegExp(
              r'^(?:almorzar|cenar|desayunar|salir|reunirme|juntarme|verme|encontrarme|reunirnos|juntarnos|vernos|encontrarnos|tomar\s+(?:un\s+)?cafe)\s+(?:.*\s)?con\s',
            ).hasMatch(nc) ||
            RegExp(r'^ir\s').hasMatch(nc) && reEspecialista.hasMatch(nc) ||
            RegExp(
              r'^(?:ver|ir\s+a\s+ver)\s+(?:la\s+final|el\s+partido|la\s+pelicula|el\s+concierto)',
            ).hasMatch(nc));
    return plan
        ? _evento(completo, s, ahora, previas)
        : _tarea(completo, s, ahora, previas);
  }
  if (deber) {
    final ev = reSustEvento.hasMatch(nc) || reEjercicio.hasMatch(nc);
    return ev && (hayDia || hayHora)
        ? _evento(completo, s, ahora, previas)
        : _tarea(completo, s, ahora, previas);
  }
  if (reTareaPresente.hasMatch(nc)) return _tarea(completo, s, ahora, previas);

  final sinTengo = _cortar(cuerpo, reTengo);
  final nt = normFecha(sinTengo);
  final cuerpoEv = antes.isEmpty ? sinTengo : '$sinTengo, $antes';
  if (reSustEvento.hasMatch(nt) ||
      reEjercicio.hasMatch(nt) && (hayDia || hayHora)) {
    // "partido el sábado": plan. "control remoto" sin fecha: pendiente.
    if (hayDia ||
        hayHora ||
        sinTengo != cuerpo ||
        previas.isNotEmpty && previas.last.tipo == TipoCosa.evento) {
      return _evento(cuerpoEv, s, ahora, previas);
    }
    return _tarea(cuerpoEv, s, ahora, previas, segura: false);
  }
  if (rePlanPresente.hasMatch(nc) || sinTengo != cuerpo) {
    if (hayDia || hayHora) return _evento(cuerpoEv, s, ahora, previas);
    return _tarea(completo, s, ahora, previas, segura: sinTengo != cuerpo);
  }
  // "el partido es el sábado a las 3", "el toma la pastilla cada noche".
  if (RegExp(
        r'\b(?:es|son|sera|empieza|sale|cumple|regresa|viene|llega|vuelve)\b',
      ).hasMatch(nc) &&
      (hayDia || hayHora)) {
    return _evento(completo, s, ahora, previas);
  }
  final toma = RegExp(
    r'\bque\s+(?:tome|haga|vaya|vuelva|lleve|compre|me\s+[a-z]+e)\b',
  ).firstMatch(nc);
  if (toma != null) return _tarea(completo, s, ahora, previas);
  if (RegExp(r'^(?:vuelva|tome|vaya|lleve|haga|compre|recoja)\s').hasMatch(nc))
    return _tarea(completo, s, ahora, previas);
  if (pidioAnotar) {
    // "apunta que el taller atiende hasta las 7": un dato, no una cita.
    if (RegExp(
      r'\b(?:atiende|atienden|abre|abren|cierra|cierran)\b',
    ).hasMatch(nc)) {
      final t = '$antes $cuerpo'.trim();
      return Cosa(tipo: TipoCosa.apunte, texto: 'anota: $t', titulo: _mayus(t));
    }
    if (hayHora) return _evento(completo, s, ahora, previas);
    if (hayDia) return _tarea(completo, s, ahora, previas, segura: false);
    final t = '$antes $cuerpo'.trim();
    return Cosa(tipo: TipoCosa.apunte, texto: 'anota: $t', titulo: _mayus(t));
  }
  if (hayHora) return _evento(completo, s, ahora, previas, segura: false);
  // "después el informe de ventas": sigue la lista de pendientes.
  final sigueLista = previas.isNotEmpty && previas.last.tipo == TipoCosa.tarea;
  return _tarea(completo, s, ahora, previas, segura: sigueLista);
}

final _dijoQue = RegExp(
  r'^(?:(?:el|la|mi)\s+)?(?:[a-z]+\s+){0,2}(?:me\s+)?(?:dijo|dijeron|pidio|pidieron|mando|encargo)\s+que\s+',
);

final reTengoEvento = RegExp(
  '^(?:me\\s+toca)\\s+(?!(?:[a-z]+[aei]r)(?:me|lo|la|le|se)?\\s)',
);

String _mayus(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

/// "no hay clase", "no tengo trabajo", "se suspendió la reunión".
final _noHay = RegExp(
  r'^(?:ya\s+)?(?:no\s+(?:hay|habra|va\s+a\s+haber|tengo|tenemos|voy\s+a\s+tener)|(?:se\s+)?(?:suspendio|suspendieron|cancelo|cancelaron))\s+(?:la\s+|el\s+|mi\s+)?'
  r'(clases?|reunion|entrenamiento|ensayo|practica|examen|cita|taller|trabajo|partido|pichanga|misa|consulta)(?![a-z])',
);

/// Orden, pregunta o charla.
Cosa? _fijo(String s, String n) {
  TipoCosa? t;
  final sinTiempo = _quitarTiempoInicial(n).resto;
  if (reOrden.hasMatch(n) &&
          !(RegExp(r'^ya\s+(?:hice|termine|acabe)').hasMatch(n) &&
              reEjercicio.hasMatch(n)) ||
      reOrdenAlFinal.hasMatch(n) &&
          !RegExp(r'^(?:recuerdame|tengo)').hasMatch(n)) {
    t = TipoCosa.orden;
  } else if (esPreguntaSuelta(n)) {
    t = TipoCosa.pregunta;
  } else if (reCharla.hasMatch(n) ||
      sinTiempo.isNotEmpty &&
          reCharla.hasMatch(sinTiempo) &&
          !rePregunta.hasMatch(n)) {
    t = TipoCosa.charla;
  } else if (rePregunta.hasMatch(n) ||
      sinTiempo != n &&
          RegExp(r'^que\s+(?:tengo|hago|hay|toca)').hasMatch(sinTiempo)) {
    t = TipoCosa.pregunta;
  } else if (s.trim().endsWith('?') || s.startsWith('¿')) {
    t = TipoCosa.pregunta;
  }
  return t == null ? null : Cosa(tipo: t, texto: s, titulo: s);
}

// ── Lo que ya pasó ─────────────────────────────────────────────────────────

final _otroVerboPlata = RegExp(
  r'\b(?:me\s+cost(?:o|aron)|que\s+me\s+(?:dio|dieron|mando|mandaron|paso|pago|yapeo|deposito|regalo)|me\s+salio)\b',
);
final _soloMonto = RegExp('^(?:unos\\s+|como\\s+)?$montoRe\\s*(?:nomas)?\$');

/// "Luis me pagó 50" ya se entiende solo; a "50 de Luis" le falta el verbo.
String _entrada(String todo) =>
    detectarDeuda(todo)?.accion == AccionDeuda.abono ? todo : 'me pagaron $todo';

Cosa? _pasado(
  String s,
  String antes,
  DateTime ahora,
  List<Cosa> previas, {
  required bool anotar,
}) {
  final n = normFecha(s);
  final todo = '$antes $s'.trim();
  final dia = _diaPasado(todo, ahora);
  Cosa hecho(
    TipoCosa tipo, {
    String? texto,
    String? titulo,
    DateTime? inicio,
    bool conHora = false,
    DateTime? fin,
    double? monto,
  }) => Cosa(
    tipo: tipo,
    texto: texto ?? todo,
    titulo: titulo ?? _mayus(_sinPasado(s)),
    inicio: inicio ?? dia,
    conHora: conHora,
    fin: fin,
    monto: monto,
  );

  final monto = montoDicho(n);
  if (reTransfer.hasMatch(n))
    return hecho(TipoCosa.transferencia, monto: monto);
  if (reGasto.hasMatch(n))
    return _plata(TipoCosa.gasto, s, todo, dia, monto, previas);
  if (reIngreso.hasMatch(n))
    return _plata(TipoCosa.ingreso, s, todo, dia, monto, previas);
  // "Luis me pagó": falta el monto, pero es plata que entró.
  if (RegExp(
    r'^(?:(?:el|la|los|las|mi|mis|don|dona)\s+)?[a-z]+(?:\s+[a-z]+){0,2}?\s+(?:ya\s+)?(?:me|nos)\s+(?:pago|pagaron|yapeo|yapearon|plineo|plinearon|deposito|depositaron|transfirio|transfirieron|abono|abonaron)(?:\s+(?:hoy|ayer|anoche|ya|la\s+plata|lo\s+que\s+me\s+debia))?$',
  ).hasMatch(n))
    return hecho(TipoCosa.ingreso, texto: _entrada(todo));
  // "la tienda vendió hoy 640", "mi tío me regaló 50", "la casera me yapeó 25".
  if (monto != null &&
      RegExp(
        r'^(?:(?:el|la|los|las|mi|mis|un|una|don|dona)\s+)?[a-z]+(?:\s+[a-z]+){0,3}?\s+(?:(?:me|nos)\s+(?:regalo|regalaron|dio|dieron|pago|pagaron|yapeo|yapearon|plineo|plinearon|deposito|depositaron|transfirio|transfirieron|devolvio|devolvieron|mando|mandaron|envio|enviaron|abono|abonaron|reembolso|giro|debia\s+y\s+me\s+pago)|vendio|vendimos|facturo|recaudo)\b',
      ).hasMatch(n)) {
    return hecho(TipoCosa.ingreso, texto: _entrada(todo), monto: monto);
  }
  // "imprimir la tesis salió 34": lo que costó hacerlo.
  if (monto != null &&
      reInfDebil.hasMatch(n) &&
      RegExp(
        r'\s(?:me\s+|nos\s+)?(?:costo|costaron|salio|salieron)\s+(?:a\s+|en\s+)?\d+(?:[.,]\d+)?(?:\s+soles)?$',
      ).hasMatch(n)) {
    return hecho(TipoCosa.gasto, texto: 'gasté $todo', monto: monto);
  }
  // "me hice las uñas por 55": algo que se hizo y su precio.
  if (monto != null &&
      !reEntreno.hasMatch(n) &&
      RegExp(
        r'^me\s+(?:hice|corte|pinte|puse|arregle|depile|lleve|consegui|saque)\s.*\s(?:por|a|en)\s+\d+(?:[.,]\d+)?(?:\s+soles)?$',
      ).hasMatch(n)) {
    return hecho(TipoCosa.gasto, texto: 'gasté $todo', monto: monto);
  }
  if (monto != null && _otroVerboPlata.hasMatch(n)) {
    final entro = RegExp(r'que\s+me\s').hasMatch(n);
    return hecho(
      entro ? TipoCosa.ingreso : TipoCosa.gasto,
      texto: '${entro ? 'me pagaron' : 'gasté'} $todo',
      monto: monto,
    );
  }

  if (reAgua.hasMatch(n) &&
      !reInfDebil.hasMatch(n) &&
      !tiemposDe(
        n,
      ).any((t) => !t.pasado && t.dia && !RegExp('hoy').hasMatch(n))) {
    return hecho(TipoCosa.agua, monto: _mlAgua(n));
  }
  if (rePeso.hasMatch(n)) {
    final m = RegExp(
      r'(\d{2,3})(?:[.,](\d+))?(?:\s*(?:kilos?|kg))?(?:\s+(?:y|con)\s+(?:(medio)|(\d{3})))?',
    ).firstMatch(n)!;
    final kg =
        double.parse('${m[1]}.${m[2] ?? '0'}') +
        (m[3] != null ? .5 : int.parse(m[4] ?? '0') / 1000);
    return hecho(
      TipoCosa.peso,
      titulo: 'Peso $kg kg',
      texto: 'peso $kg',
      monto: kg,
    );
  }
  final b = reBalanza.firstMatch(n);
  if (b != null) {
    final g = RegExp(r'kilos?\s+(?:con\s+|y\s+)?(\d{3})').firstMatch(n);
    final dec = RegExp('${b[1]}[.,](\\d+)').firstMatch(n);
    final medio = RegExp(r'\by\s+medio\b').hasMatch(n);
    final kg =
        double.parse('${b[1]}.${dec?[1] ?? '0'}') +
        (medio
            ? .5
            : g == null
            ? 0
            : int.parse(g[1]!) / 1000);
    return hecho(
      TipoCosa.peso,
      titulo: 'Peso $kg kg',
      texto: 'peso $kg',
      monto: kg,
    );
  }
  if (reSueno.hasMatch(n)) return _sueno(s, todo, dia, ahora);
  if (reEntreno.hasMatch(n) ||
      reSeries.hasMatch(n) && reEjercicio.hasMatch(n) ||
      RegExp(r'^(?:hoy|ayer|anoche|)$').hasMatch(normFecha(antes).trim()) &&
          RegExp(
            r'\b(?:\d+|una?|media|dos|tres)\s+(?:minutos?|min|horas?|horitas?|km|kilometros?)\b',
          ).hasMatch(n) &&
          reEjercicio.hasMatch(n) &&
          !reInfDebil.hasMatch(n) &&
          !reTengo.hasMatch(n)) {
    return hecho(TipoCosa.entreno, titulo: _mayus(s));
  }
  if (RegExp(
    r'^(?:ya\s+)?(?:me\s+)?tome\s+.*\b(?:pastillas?|medicinas?|vitaminas?|remedio|jarabe|antibiotico|gotas)\b',
  ).hasMatch(n)) {
    return n.startsWith('ya')
        ? Cosa(tipo: TipoCosa.orden, texto: s, titulo: s)
        : Cosa(tipo: TipoCosa.apunte, texto: 'anota: $s', titulo: _mayus(s));
  }
  if (cocino(n) || reComida.hasMatch(n)) {
    final h = _horaDicha(normFecha(todo));
    final m = h == null ? null : _horaComida(h, n);
    return hecho(
      TipoCosa.comida,
      inicio: m == null ? null : dia.add(m),
      conHora: m != null,
    );
  }
  final futuro = tiemposDe(normFecha(todo)).any(
    (t) =>
        !t.pasado &&
        !RegExp(
          r'^(?:hoy|esta\s+manana)?(?:\s*(?:al\s+)?mediodia|\s*(?:en|por)\s+la\s+(?:manana|tarde|noche))?$',
        ).hasMatch(normFecha(todo).substring(t.ini, t.fin).trim()),
  );
  if (monto != null && !futuro && !reInfDebil.hasMatch(n)) {
    // "taxi 14 soles", "10 de gasto en estacionamiento", "2 soles en pan".
    final conMoneda = RegExp(
      r'\d\s*(?:sol(?:es)?|dolares)\b|s/\s*\d',
    ).hasMatch(n);
    final gasto =
        // "ponme uno de 17 en farmacia", "veinte de saldo para el bus",
        // "cuota del préstamo 430 ya cancelada", "3.50 un jugo".
        anotar &&
            RegExp(
              r'^(?:uno|una|otro|otra)\s+de\s+\d+(?:[.,]\d+)?(?:\s+soles)?\s+(?:en|por|de)\s',
            ).hasMatch(n) ||
        RegExp(
          r'^\d+(?:[.,]\d+)?\s+de\s+(?:saldo|recarga|pasajes?|propina|gasolina|taxi|pan|fruta|verduras?|copias|estacionamiento|peaje|menu|internet|luz|agua)\b',
        ).hasMatch(n) ||
        RegExp(r'\b(?:pagad|cancelad)[oa]s?$').hasMatch(n) ||
        // "ayer me costó 48 la revisión y hoy 9 el estacionamiento".
        previas.isNotEmpty &&
            previas.last.tipo == TipoCosa.gasto &&
            RegExp(
              r'^\d+(?:[.,]\d+)?\s+(?:el|la|los|las|de|en|un|una)\s+[a-z]',
            ).hasMatch(n) ||
        anotar &&
            RegExp(r'^\d+(?:[.,]\d+)?\s+(?:de|en|por|al?)\s').hasMatch(n) ||
        conMoneda &&
            !reTengo.hasMatch(n) &&
            !RegExp(r'^(?:el|la)\s').hasMatch(n) ||
        reSustGasto.hasMatch(n) && RegExp('$montoRe\$').hasMatch(n) ||
        RegExp(
          r'\bde\s+gasto\b|^(?:(?:hoy|ahi|unos|como)\s+)*\d+(?:[.,]\d+)?\s+(?:en|por)\s+[a-z]',
        ).hasMatch(n) ||
        // "el emoliente 2.50 soles", "la peluquera cobró 35", "1500 de renta
        // pagados hoy": algo, su precio y nada que mire al futuro.
        conMoneda && !reTengo.hasMatch(n) ||
        RegExp(
          r'^(?:el|la|los|las|mi)\s+[a-z]+(?:\s+[a-z]+){0,3}\s+(?:me\s+)?(?:cobro|cobraron|costo|costaron|salio|salieron|vino|vinieron|estuvo|fue|fueron)\s',
        ).hasMatch(n) ||
        RegExp(
          r'^\d+(?:[.,]\d+)?\s+de\s+.*\b(?:pagad[oa]s?|gastad[oa]s?)\b',
        ).hasMatch(n);
    if (gasto) {
      final sigue =
          RegExp(r'\b(?:vendi|cobre|gane)\b').hasMatch(n) ||
          previas.isNotEmpty &&
              previas.last.tipo == TipoCosa.ingreso &&
              // "me pagaron 1800 y el contador me cobró 100": eso ya salió.
              !RegExp(
                r'\b(?:cobro|cobraron|costo|costaron|salio|salieron|vino|vinieron|gast[a-z]+)\b',
              ).hasMatch(n) &&
              !conMoneda;
      return hecho(
        sigue ? TipoCosa.ingreso : TipoCosa.gasto,
        texto:
            '${sigue ? 'me pagaron' : 'gasté'} ${todo.replaceFirst(RegExp(r'de gasto\s+', caseSensitive: false), '')}',
        monto: monto,
      );
    }
  }
  final de = RegExp(
    r'^(?:de|en\s+el|para\s+el|al|mi|el|la)?\s*(?:desayuno|almuerzo|lonche|cena|comida|media\s+manana|media\s+tarde)(?:\s+de\s+hoy)?\s+(?!con\s|de\s|en\s|a\s)',
  ).hasMatch(n);
  final sigueComida =
      previas.isNotEmpty &&
      previas.last.tipo == TipoCosa.comida &&
      soloComida(n);
  if ((!futuro || sigueComida) &&
      !reInfDebil.hasMatch(n) &&
      reAlimento.hasMatch(n) &&
      !reTengo.hasMatch(n) &&
      !RegExp(
        r'^(?:solo\s+|ahora\s+)?(?:falta|toca|hay|quiero|debo)\b',
      ).hasMatch(n) &&
      (anotar ||
          de ||
          previas.isNotEmpty && previas.last.tipo == TipoCosa.comida ||
          soloComida(n) &&
              (n.split(' ').length > 1 &&
                  (RegExp(
                    r'\b(?:hoy|ayer|anoche|mediodia|\d+|un|una|con|y)\b',
                  ).hasMatch(normFecha(todo)))))) {
    return hecho(TipoCosa.comida, texto: 'comí $todo');
  }
  return null;
}

Cosa _plata(
  TipoCosa tipo,
  String s,
  String todo,
  DateTime dia,
  double? monto,
  List<Cosa> previas,
) {
  var texto = todo;
  // "almorcé lomo saltado me costó 24": el gasto es de esa comida.
  final sinNota = _soloMonto.hasMatch(_sinPasado(normFecha(s)));
  if (sinNota && previas.isNotEmpty && previas.last.tipo == TipoCosa.comida) {
    texto = '$todo en ${_sinPasado(previas.last.titulo).toLowerCase()}';
  }
  return Cosa(
    tipo: tipo,
    texto: texto,
    titulo: _mayus(_sinPasado(texto)),
    inicio: dia,
    monto: monto,
  );
}

final _verboPasado = RegExp(
  r'^(?:(?:hoy|ya|ayer|anoche|yo|solo)\s+)*(?:(?:se\s+)?(?:me|le|les|nos)\s+)?(?:gaste|gastamos|pague|pagamos|compre|compramos|yapee|plinee|costo|costaron|salio|comi|desayune|almorce|cene|lonche|merende|bebi|tome|acabo\s+de\s+[a-z]+|'
  r'pagaron|pago|yapearon|yapeo|depositaron|deposito|transfirieron|transfirio|dieron|dio|devolvieron|devolvio|cobre|vendi|gane|recibi|fueron|toco\s+pagar)\s+',
);

String _sinPasado(String s) {
  final m = _verboPasado.firstMatch(normFecha(s));
  return m == null ? s : s.substring(m.end).trim();
}

/// El monto en soles que se dijo, o null si no hay o hay varios.
double? montoDicho(String n) {
  final tiempos = tiemposDe(n);
  final xs = <double>[];
  final conMoneda = <double>[];
  for (final m in RegExp(
    r'(?<![a-z\d.,:/])(?:s/\.?\s*)?(\d{1,3}(?:[.,]\d{3})+|\d+)(?:[.,](\d{1,2}))?(?!\d|[.,:]\d)(\s*(?:sol(?:es)?|dolares))?',
  ).allMatches(n)) {
    if (tiempos.any((t) => m.start >= t.ini && m.start < t.fin)) continue;
    final sigue = n.substring(m.end).trimLeft();
    if (m[3] == null &&
        RegExp(
          r'^(?:%|kilos?|kg|km|kilometros|minutos?|horas?|vasos?|litros?|ml|unidades|dias|personas|series|veces|pasos)\b',
        ).hasMatch(sigue)) {
      continue;
    }
    final v = double.parse(
      '${m[1]!.replaceAll(RegExp(r'[.,]'), '')}.${m[2] ?? '0'}',
    );
    if (v <= 0) continue;
    xs.add(v);
    if (m[3] != null || m[0]!.startsWith('s/')) conMoneda.add(v);
  }
  // "2 polos a 35 cada uno".
  final cu = RegExp(
    r'\b(\d+)\s+[a-z ]+?\s+(?:a|por|en|de)\s+(\d+(?:[.,]\d{1,2})?)(?:\s*sol(?:es)?)?\s+(?:cada\s+un[oa]|c/u)',
  ).firstMatch(n);
  if (cu != null)
    return int.parse(cu[1]!) * double.parse(cu[2]!.replaceAll(',', '.'));
  if (conMoneda.length == 1) return conMoneda.single;
  if (xs.length > 1) {
    // "compré 2 polos a 35", "3 panes por 2": el precio va tras a, por, en.
    final p = RegExp(
      r'\b(?:a|por|en|costo|costaron)\s+(\d+(?:[.,]\d{1,2})?)\s*$',
    ).firstMatch(n);
    if (p != null) return double.parse(p[1]!.replaceAll(',', '.'));
  }
  if (xs.length > 1) {
    // "cobré 3 trabajos uno de 50": la cantidad no es el precio.
    final precios = [
      for (final m in RegExp(
        r'(?<![a-z\d.,:/])(\d+(?:[.,]\d{1,2})?)(?!\d|[.,:]\d)(?=\s*(?:$|(?:de|en|por|al?|para)\s))',
      ).allMatches(n))
        if (!tiempos.any((t) => m.start >= t.ini && m.start < t.fin))
          double.parse(m[1]!.replaceAll(',', '.')),
    ];
    if (precios.length == 1) return precios.single;
  }
  return xs.length == 1 ? xs.single : null;
}

double? _mlAgua(String n) {
  final m = RegExp(
    r'(\d+(?:[.,]\d+)?|medio|media|un|una|otro|otra|dos|tres|cuatro|cinco|seis)?\s*(vasos?|litros?|botellas?|botellitas?|tazas?|jarras?|tomatodos?|ml|mililitros)',
  ).firstMatch(n);
  final suelto = RegExp(r'\b(\d{3,4})\b').firstMatch(n);
  if (m == null) return suelto == null ? null : double.parse(suelto[1]!);
  final c = switch (m[1]) {
    null || 'un' || 'una' || 'otro' || 'otra' => 1.0,
    'medio' || 'media' => .5,
    'dos' => 2.0,
    'tres' => 3.0,
    'cuatro' => 4.0,
    'cinco' => 5.0,
    'seis' => 6.0,
    final x => double.parse(x.replaceAll(',', '.')),
  };
  final u = m[2]!;
  if (u.startsWith('ml') || u.startsWith('mili')) return c;
  if (suelto != null && c == 1) return double.parse(suelto[1]!);
  if (u.startsWith('litro') || u.startsWith('jarra')) return c * 1000;
  if (u.startsWith('bot') || u.startsWith('tomat')) return c * 500;
  return c * 250;
}

/// Hoy, ayer, "el lunes" que pasó... La medianoche de ese día.
DateTime _diaPasado(String texto, DateTime ahora) {
  final hoy = _soloDia(ahora);
  final n = normFecha(texto);
  if (RegExp(r'\b(?:anteayer|antier|antes\s+de\s+ayer)\b').hasMatch(n))
    return hoy.subtract(const Duration(days: 2));
  if (RegExp(r'\b(?:ayer|anoche)\b').hasMatch(n))
    return hoy.subtract(const Duration(days: 1));
  final hace = RegExp(
    r'\bhace\s+(\d+|un|una|dos|tres)\s+(dia|semana)',
  ).firstMatch(n);
  if (hace != null) {
    final k =
        int.tryParse(hace[1]!) ??
        const {'un': 1, 'una': 1, 'dos': 2, 'tres': 3}[hace[1]]!;
    return hoy.subtract(Duration(days: hace[2] == 'dia' ? k : 7 * k));
  }
  final d = RegExp(
    r'\b(lunes|martes|miercoles|jueves|viernes|sabado|domingo)\b',
  ).firstMatch(n);
  if (d != null) {
    final wd =
        const [
          'lunes',
          'martes',
          'miercoles',
          'jueves',
          'viernes',
          'sabado',
          'domingo',
        ].indexOf(d[1]!) +
        1;
    var atras = (hoy.weekday - wd) % 7;
    if (atras == 0) atras = 7;
    return hoy.subtract(Duration(days: atras));
  }
  final f = RegExp(r'\b(\d{1,2})\s+de\s+([a-z]+)\b').firstMatch(n);
  final mes = f == null
      ? -1
      : _mesNombre.indexOf(f[2] == 'septiembre' ? 'setiembre' : f[2]!);
  if (f != null && mes >= 0) {
    var x = DateTime.utc(hoy.year, mes + 1, int.parse(f[1]!));
    if (x.isAfter(hoy))
      x = DateTime.utc(hoy.year - 1, mes + 1, int.parse(f[1]!));
    // "le di 30 a mi sobrino por navidad", dicho antes de navidad: es el
    // motivo, no fue hace un año.
    return hoy.difference(x).inDays > 300 ? hoy : x;
  }
  final e = RegExp(r'\bel\s+(\d{1,2})\b(?!\s*(?:soles|%))').firstMatch(n);
  if (e != null) {
    final k = int.parse(e[1]!);
    if (k >= 1 && k <= 31) {
      final x = DateTime.utc(hoy.year, hoy.month, k);
      return x.isAfter(hoy) ? DateTime.utc(hoy.year, hoy.month - 1, k) : x;
    }
  }
  return hoy;
}

typedef _Hora = ({int h, int m, String? mer});

_Hora? _horaDicha(String n) {
  final x = RegExp(
    r'(?:\ba\s+las?\s+)(\d{1,2})(?::(\d{2}))?(?:\s*([ap])m\b|\s+de\s+la\s+(manana|tarde|noche|madrugada))?|\b(\d{1,2})(?::(\d{2}))?\s*([ap])m\b',
  ).firstMatch(n);
  if (x == null) return null;
  final h = int.parse(x[1] ?? x[5]!);
  if (h > 23) return null;
  final mer =
      x[3] ??
      x[7] ??
      switch (x[4]) {
        'manana' || 'madrugada' => 'a',
        'tarde' || 'noche' => 'p',
        _ => null,
      };
  return (h: h, m: int.parse(x[2] ?? x[6] ?? '0'), mer: mer);
}

Duration _horaComida(_Hora h, String n) {
  var hh = h.h;
  if (hh <= 12) {
    final pm =
        h.mer == 'p' ||
        h.mer == null &&
            !RegExp(r'desayun|manana').hasMatch(n) &&
            (RegExp(r'cene|cena|lonch').hasMatch(n) || hh < 7 || hh == 12);
    hh = hh % 12 + (pm ? 12 : 0);
  }
  return Duration(hours: hh, minutes: h.m);
}

Cosa _sueno(String s, String todo, DateTime dia, DateTime ahora) {
  final n = normFecha(todo);
  final siesta =
      RegExp(r'siest|pestanita').hasMatch(n) ||
      RegExp(r'\d\s+de\s+la\s+tarde').hasMatch(n) &&
          RegExp(r'\b(?:de|desde)\b').hasMatch(n);
  // [dia] es cuando despertó: "anoche dormí" y "ayer dormí" son la noche que
  // empezó ayer.
  // "ayer me acosté a las 12" es la noche de ayer; "me acosté el martes", esa.
  final esa = RegExp(
    r'(?:acoste|dormi|eche)\s+el\s+(lunes|martes|miercoles|jueves|viernes|sabado|domingo)\b',
  ).firstMatch(n)?[1];
  final atras = esa == null
      ? 0
      : (ahora.weekday -
                const ['', 'lunes', 'martes', 'miercoles', 'jueves', 'viernes', 'sabado', 'domingo'].indexOf(esa)) %
            7;
  final noche = _soloDia(ahora).subtract(
    Duration(
      days: esa != null
          ? (atras == 0 ? 7 : atras)
          : n.contains('ayer') &&
                !siesta &&
                !RegExp(r'\bayer\s+me\s+(?:acoste|eche|tumbe|fui)').hasMatch(n)
          ? 2
          : 1,
    ),
  );
  final base = siesta ? dia : noche.add(const Duration(days: 1));
  _Hora leer(Match m, int g) =>
      (h: int.parse(m[g]!), m: int.parse(m[g + 1] ?? '0'), mer: m[g + 2]);
  const hr = r'(\d{1,2})(?::(\d{2}))?\s*(?:([ap])m\b)?';
  const parte = r'(?:\s+de\s+la\s+(?:noche|manana|madrugada|tarde))?';
  final r =
      RegExp(
        '\\b(?:de|desde)\\s+(?:las?\\s+)?$hr$parte\\s+(?:a|hasta)\\s+(?:las?\\s+)?$hr',
      ).firstMatch(n) ??
      RegExp(
        '\\ba\\s+las?\\s+$hr$parte\\s+hasta\\s+las?\\s+$hr',
      ).firstMatch(n) ??
      RegExp(
        '(?:acoste|dormi|dormid[oa]|eche|tumbe|sec[oa]|jato|rendid[oa]|cama|ojo|jatee)[a-z ]*?\\s+(?:a|hasta)\\s+las?\\s+$hr$parte.*?(?:desperte|levante|pare|ojos)[a-z ]*?\\s+a\\s+las?\\s+$hr',
      ).firstMatch(n) ??
      // Al revés: "me desperté a las 6 habiéndome acostado a las 11".
      RegExp(
        '(?:desperte|levante|pare)[a-z ]*?\\s+a\\s+las?\\s+(?<b>$hr)$parte.*?(?:acoste|acostado|acostada|dormi|dormido|dormida|eche)[a-z ]*?\\s+a\\s+las?\\s+(?<a>$hr)',
      ).firstMatch(n);
  DateTime? ini, fin;
  if (r != null) {
    final alReves = r.groupNames.contains('a');
    final a = alReves ? leer(r, 6) : leer(r, 1);
    final b = alReves ? leer(r, 2) : leer(r, 4);
    if (a.h <= 23 && b.h <= 23) {
      int ha = a.h, hb = b.h;
      if (siesta) {
        ha = a.h > 12
            ? a.h
            : a.h % 12 +
                  (a.mer == 'a' || a.mer == null && a.h >= 9 && a.h < 12
                      ? 0
                      : 12);
        ini = base.add(Duration(hours: ha, minutes: a.m));
        fin = base.add(
          Duration(
            hours: hb > 12 ? hb : hb % 12 + (b.mer == 'a' ? 0 : 12),
            minutes: b.m,
          ),
        );
      } else {
        final deNoche =
            a.h > 12 || a.mer == 'p' || a.mer == null && a.h >= 7 && a.h < 12;
        ha = a.h > 12 ? a.h : a.h % 12 + (deNoche ? 12 : 0);
        ini = (deNoche ? noche : base).add(Duration(hours: ha, minutes: a.m));
        hb = b.h > 12 ? b.h : b.h % 12 + (b.mer == 'p' ? 12 : 0);
        fin = base.add(Duration(hours: hb, minutes: b.m));
      }
      if (!fin.isAfter(ini)) fin = fin.add(const Duration(hours: 12));
    }
  }
  // "me acosté a las 11": solo la hora de dormir. Sirve para completar una
  // noche que ya tiene la de levantarse.
  if (r == null && !siesta) {
    final u = RegExp(
      '(?:acoste|dormi|dormid[oa]|eche|tumbe|sec[oa]|jato|rendid[oa]|cama|jatee)[a-z ]*?\\s+a\\s+las?\\s+$hr(?:\\s+de\\s+la\\s+(manana|madrugada))?',
    ).firstMatch(n);
    if (u != null) {
      final a = leer(u, 1);
      final deNoche =
          a.h > 12 ||
          u[4] == null &&
              (a.mer == 'p' || a.mer == null && a.h >= 7 && a.h < 12);
      if (a.h <= 23) {
        ini = (deNoche ? noche : base).add(
          Duration(
            hours: a.h > 12 ? a.h : a.h % 12 + (deNoche ? 12 : 0),
            minutes: a.m,
          ),
        );
      }
    }
  }
  final d = RegExp(
    r'(\d{1,2})(?::(\d{2}))?\s+horas?(\s+y\s+media)?',
  ).firstMatch(n);
  final horas = ini != null && fin != null
      ? fin.difference(ini).inMinutes / 60
      : d == null
      ? null
      : int.parse(d[1]!) + (d[3] != null || d[2] == '30' ? .5 : 0);
  return Cosa(
    tipo: TipoCosa.sueno,
    texto: todo,
    titulo: _mayus(s),
    inicio: ini ?? noche,
    conHora: ini != null,
    fin: fin,
    monto: horas?.toDouble(),
  );
}

// ── Planes ─────────────────────────────────────────────────────────────────

class _Cuando {
  const _Cuando({
    this.lectura,
    this.conHora = false,
    this.heredado = false,
    required this.titulo,
    this.franja,
    this.dicha = '',
    this.hasta,
  });

  /// 'mañana', 'tarde' o 'noche' si no dijo una hora.
  final String? franja;

  /// Último día de "del 10 al 14 de enero".
  final DateTime? hasta;
  final LecturaFecha? lectura;
  final bool conHora;
  final bool heredado;
  final String titulo;
  final String dicha;
}

final _numeroHora = RegExp(r'\d|mediodia|media\s+hora|una\s+hora');

/// Saca el día y la hora de [texto] y deja el título limpio.
_Cuando _cuando(
  String texto,
  DateTime ahora,
  List<Cosa> previas, {
  bool maniana = false,
}) {
  final n = normFecha(texto);
  final tramos = tiemposDe(n);
  TramoTiempo? dia, hora;
  for (final t in tramos) {
    if (t.pasado) continue;
    if (t.dia && dia == null) dia = t;
    if (t.hora &&
        (hora == null ||
            !_numeroHora.hasMatch(n.substring(hora.ini, hora.fin)))) {
      // "en la noche ... a las 9": se quedan los dos (ver abajo).
      hora = t;
    }
  }
  final otraFranja = tramos.where(
    (t) =>
        t.hora &&
        t != hora &&
        !t.dia &&
        !_numeroHora.hasMatch(n.substring(t.ini, t.fin)),
  );
  final usados = <TramoTiempo>{?dia, ?hora, ...otraFranja}.toList()
    ..sort((a, b) => a.ini.compareTo(b.ini));
  var titulo = texto;
  for (final t in usados.reversed) {
    titulo = titulo.replaceRange(t.ini, t.fin, ' ');
  }
  // Lo que no se vuelve una hora exacta se queda dicho: "a primera hora",
  // "en la tarde", "por 2 horas".
  final suelto = [
    for (final t in usados)
      for (final p in t.partes)
        if (p.hora)
          if (RegExp(
            r'^(?:a\s+primera\s+hora|(?:bien\s+|muy\s+)?temprano|(?:en|por)\s+la\s+(?:manana|tarde|noche|madrugada)|(?:por|durante)\s.*)$',
          ).hasMatch(n.substring(p.ini, p.fin).trim()))
            texto.substring(p.ini, p.fin).trim(),
  ];
  final hayNumero = usados.any(
    (t) =>
        t.hora &&
        // Solo lo que es hora: "el 28 en la mañana" no trae ninguna.
        t.partes.any(
          (p) =>
              p.hora &&
              RegExp(r'\d|mediodia').hasMatch(n.substring(p.ini, p.fin)),
        ),
  );
  // "mi sobrina que cumple el domingo": el día es parte de lo que dijo.
  final deOtro = dia == null
      ? null
      : RegExp(
          r'\sque\s+(?:cumple(?:\s+anos)?|viene|llega|viaja|regresa|se\s+(?:casa|gradua|va)|sale|vence|empieza)\s*$',
        ).firstMatch(n.substring(0, dia.ini));
  if (deOtro != null) titulo = texto;
  titulo = _limpiarTitulo(titulo);
  // "mañana en la tarde": la tarde va aparte, no en el título.
  String? franja;
  if (deOtro == null && !hayNumero && dia != null) {
    for (final t in usados) {
      final f = _reFranjaSola.firstMatch(n.substring(t.ini, t.fin));
      if (f == null) continue;
      franja = f[1] == 'manana' ? 'mañana' : f[1];
      suelto.removeWhere((x) => _reFranjaSola.hasMatch(normFecha(x)));
    }
    // "mañana temprano": en la mañana, y la hora se pregunta.
    if (franja == null &&
        !_temprano.hasMatch(n) &&
        suelto.any((x) => reTemprano.hasMatch(normFecha(x)))) {
      franja = 'mañana';
      suelto.removeWhere((x) => reTemprano.hasMatch(normFecha(x)));
    }
  } else if (deOtro == null && !hayNumero && dia == null) {
    final f = usados
        .map((t) => RegExp(r'esta\s+(manana|tarde|noche)').firstMatch(n.substring(t.ini, t.fin)))
        .nonNulls
        .firstOrNull;
    franja = f == null ? null : (f[1] == 'manana' ? 'mañana' : f[1]);
    if (franja == null) {
      // "lavar la ropa en la noche": hoy, o mañana si ya pasó.
      for (final t in usados) {
        final f = _reFranjaSola.firstMatch(n.substring(t.ini, t.fin));
        if (f == null) continue;
        franja = f[1] == 'manana' ? 'mañana' : f[1];
        suelto.removeWhere((x) => _reFranjaSola.hasMatch(normFecha(x)));
      }
    }
    // "enviar el informe temprano". "Llegar temprano" es cómo, no cuándo.
    if (franja == null &&
        !_modoTemprano.hasMatch(n) &&
        suelto.any((x) => reTemprano.hasMatch(normFecha(x)))) {
      franja = 'mañana';
      suelto.removeWhere((x) => reTemprano.hasMatch(normFecha(x)));
    }
  }
  if (deOtro == null && !hayNumero && suelto.isNotEmpty) {
    titulo = '$titulo ${suelto.join(' ')}';
  }
  if (usados.isEmpty) return _Cuando(titulo: titulo);

  var dicha = [
    for (final t in usados) texto.substring(t.ini, t.fin).trim(),
  ].join(' ');
  DateTime? hasta;
  final rango = reRangoDias.firstMatch(normFecha(dicha));
  if (rango != null) {
    final r = _rangoDias(rango, ahora);
    if (r != null) {
      hasta = r.$2;
      dicha = dicha.replaceRange(rango.start, rango.end, fechaDicha(r.$1));
      // Con hora solo cabe el primer día: el rango queda dicho en el título.
      if (hayNumero) titulo = '$titulo ${rango[0]}';
    }
  }
  final antesDe = RegExp(r'antes\s+de').hasMatch(normFecha(dicha));
  dicha = _canonica(_mesDicho(dicha, ahora));
  if (RegExp(r'\bmismo\s+dia\b').hasMatch(normFecha(dicha))) {
    final previo = previas.reversed
        .where((c) => c.dia != null && !c.tipo.esPasado)
        .firstOrNull;
    dicha = dicha.replaceFirst(
      RegExp(r'(?:ese|el)\s+mismo\s+d[ií]a', caseSensitive: false),
      previo == null ? 'hoy' : fechaDicha(previo.dia!),
    );
  }
  final conHora = usados.any(
    (t) =>
        t.partes.any(
          (p) => p.hora && _numeroHora.hasMatch(n.substring(p.ini, p.fin)),
        ) &&
        !RegExp(r'^\s*(?:por|durante)\s').hasMatch(n.substring(t.ini, t.fin)),
  );
  var heredado = false;
  // Solo dijo la hora: es del día del que venía hablando.
  final relativo = RegExp(
    r'\b(?:en|dentro\s+de)\s+(?:media|una?|\d+)\s*(?:hora|horas|min|minutos?)',
  ).hasMatch(normFecha(dicha));
  if (dia == null && !relativo) {
    for (final c in previas.reversed) {
      if (c.tipo.esPasado || c.recurrencia != null) continue;
      if (c.dia == null) continue;
      if (c.dia!.isAfter(_soloDia(ahora))) {
        dicha = '${fechaDicha(c.dia!)} $dicha';
        heredado = true;
      }
      break;
    }
  }
  if (maniana &&
      conHora &&
      !RegExp(
        r'[ap]m|de la (?:manana|tarde|noche)|en la tarde',
      ).hasMatch(normFecha(dicha))) {
    dicha = dicha.replaceFirstMapped(
      RegExp(r'(a las? \d{1,2}(?::\d{2})?)(?!\d)'),
      (m) => '${m[1]}am',
    );
  }
  final nt = normFecha(titulo);
  if (conHora &&
      !RegExp(r'[ap]m\b|de la |en la |mediod').hasMatch(normFecha(dicha))) {
    // La cena o el desayuno los decide `resolverMitad`, con la otra a un toque.
    final h = RegExp(
      r'a las? (\d{1,2})(?::\d{2})?(?!\d)',
    ).firstMatch(normFecha(dicha));
    final k = h == null ? 0 : int.parse(h[1]!);
    if (k >= 1 && k <= 12) {
      if (k >= 6 && RegExp(r'\bturno\s+(?:de\s+)?noche\b').hasMatch(nt)) {
        dicha = dicha.replaceRange(h!.end, h.end, 'pm');
      } else if (k >= 5 && RegExp(r'\btemprano\b').hasMatch(normFecha(dicha))) {
        dicha = dicha.replaceRange(h!.end, h.end, 'am');
      }
    }
  }
  var l = interpretarFecha('x $dicha', ahora);
  l ??= interpretarFecha('x $dicha', _soloDia(ahora));
  if (l != null &&
      antesDe &&
      !conHora &&
      !normFecha(dicha).contains('fin de mes')) {
    final previo = l.inicio.subtract(const Duration(days: 1));
    if (previo.isAfter(ahora)) {
      l = LecturaFecha(inicio: previo, textoLimpio: l.textoLimpio);
    }
  }
  // "el jueves a las 7" dicho un jueves es el otro: para hoy diría "hoy".
  if (l != null &&
      l.recurrencia == null &&
      _soloDia(l.inicio) == _soloDia(ahora) &&
      RegExp(
        '\\b${_semana.split('|')[ahora.weekday - 1]}\\b',
      ).hasMatch(normFecha(dicha)) &&
      !RegExp(r'\b(?:hoy|este|esta)\b|\d\s+de\s').hasMatch(normFecha(dicha))) {
    l = LecturaFecha(
      inicio: l.inicio.add(const Duration(days: 7)),
      textoLimpio: l.textoLimpio,
    );
  }
  return _Cuando(
    lectura: l,
    conHora: conHora && l != null,
    heredado: heredado,
    // Si no se pudo calcular, la fecha se queda en el título: no se pierde.
    titulo: l == null ? _limpiarTitulo(texto) : titulo,
    franja: l == null || conHora ? null : franja,
    dicha: dicha,
    hasta: l == null || conHora ? null : hasta,
  );
}

final _reFranjaSola = RegExp(
  r'(?:^|\s)(?:(?:en|por)\s+la|esta)\s+(manana|tarde|noche)$',
);

/// "acostarme temprano" es cómo, no cuándo: a las 7 de la mañana no va.
final _temprano = RegExp(
  r'\b(?:dormir(?:me)?|acostar(?:me|se)?)\s+(?:\w+\s+)?temprano\b',
);

final _modoTemprano = RegExp(
  r'\b(?:dormir|acostar|llegar|salir|ir|levantar|despertar|volver|regresar|terminar|acabar)(?:me|se|nos|le)?\s+(?:.*\s)?(?:mas\s+)?temprano\b',
);

/// "temprano", "a primera hora": en la mañana, sin hora todavía.
final reTemprano = RegExp(r'\b(?:temprano|primera\s+hora)\b');

final _reMesSuelto = RegExp('(?<![a-z])$mesSuelto(?![a-z0-9])');

/// "para febrero" → "el 28 de febrero"; "a mediados de enero" → "el 15 de
/// enero"; "antes de marzo" queda "antes de el 1 de marzo".
String _mesDicho(String s, DateTime ahora) {
  final n = normFecha(s);
  final m = _reMesSuelto.firstMatch(n);
  if (m == null || n.length != s.length) return s;
  final d = m[0]!;
  final i = _mesNombre.indexWhere(
    (x) => RegExp('\\b$x\\b').hasMatch(d.replaceAll('septiembre', 'setiembre')),
  );
  final int mes;
  if (i >= 0) {
    mes = i + 1;
  } else if (d.contains(' ano')) {
    mes = 12;
  } else {
    mes = d.contains('este') ? ahora.month : ahora.month % 12 + 1;
  }
  final anio = mes < ahora.month ? ahora.year + 1 : ahora.year;
  final ultimo = DateTime.utc(anio, mes + 1, 0).day;
  var dia = RegExp(r'mediados').hasMatch(d)
      ? 15
      : RegExp(r'inicio|principio|comienzo').hasMatch(d)
      ? 5
      : ultimo;
  final antes = RegExp(r'^antes\s+de').hasMatch(d);
  if (antes && dia == ultimo) dia = 1;
  if (mes == ahora.month && dia < ahora.day) dia = ultimo;
  return s.replaceRange(
    m.start,
    m.end,
    '${antes ? 'antes de ' : ''}el $dia de ${_mesNombre[mes - 1]}',
  );
}

/// El día y la hora de una respuesta suelta ("el viernes en la tarde", "a las
/// 4", "para febrero"), con lo que sobra de la frase.
({
  DateTime? dia,
  DateTime? inicio,
  DateTime? alternativa,
  String? franja,
  String resto,
  bool recurrente,
})
leerCuando(String texto, DateTime ahora) {
  final q = _cuando('x ${prepararDicho(texto, ahora)}', ahora, const []);
  final l = q.lectura;
  return (
    dia: l == null ? null : _soloDia(l.inicio),
    inicio: q.conHora ? l?.inicio : null,
    alternativa: q.conHora ? l?.alternativa : null,
    franja: q.franja,
    resto: q.titulo.replaceFirst(RegExp(r'^[xX]\b[\s,]*'), '').trim(),
    recurrente: l?.recurrencia != null,
  );
}

/// Primer y último día de "del 10 al 14 de enero" o "del viernes al
/// domingo", desde hoy en adelante. null si no cuadra.
(DateTime, DateTime)? _rangoDias(RegExpMatch m, DateTime ahora) {
  final hoy = _soloDia(ahora);
  int mes(String s) => _mesNombre.indexWhere(
    (x) => x == s || x == 'setiembre' && s == 'septiembre',
  ) + 1;
  DateTime? valida(int a, int me, int d) {
    final x = DateTime.utc(a, me, d);
    return x.day == d ? x : null;
  }

  if (m[3] != null && m[6] != null) {
    const dias = [
      'lunes', 'martes', 'miercoles', 'jueves', 'viernes', 'sabado', 'domingo', //
    ];
    int num(String s) => dias.indexWhere(s.startsWith) + 1;
    var ini = hoy.add(Duration(days: (num(m[3]!) - hoy.weekday) % 7));
    final fin = ini.add(Duration(days: (num(m[6]!) - ini.weekday) % 7));
    return fin == ini ? null : (ini, fin);
  }
  if (m[1] == null || m[4] == null) return null;
  final d1 = int.parse(m[1]!), d2 = int.parse(m[4]!);
  final m2 = m[5] == null ? null : mes(m[5]!);
  final m1 = m[2] != null
      ? mes(m[2]!)
      : m2 == null
      ? null
      : d1 <= d2
      ? m2
      : (m2 == 1 ? 12 : m2 - 1);
  for (var k = 0; k < 14; k++) {
    final base = DateTime.utc(hoy.year, hoy.month + k);
    if (m1 != null && base.month != m1) continue;
    final ini = valida(base.year, base.month, d1);
    if (ini == null) continue;
    final f = m2 != null
        ? valida(m2 < base.month ? base.year + 1 : base.year, m2, d2)
        : d2 >= d1
        ? valida(base.year, base.month, d2)
        : valida(base.year, base.month + 1, d2);
    // Si ya empezó pero no acabó, sigue valiendo.
    if (f == null || !f.isAfter(ini) || f.isBefore(hoy)) continue;
    return (ini, f);
  }
  return null;
}

/// Reescribe la fecha dicha a formas que `interpretarFecha` conoce.
String _canonica(String s) {
  var r = s
      .replaceAll(RegExp(r'\bantes\s+del\b', caseSensitive: false), 'el')
      .replaceAll(
        RegExp(
          r'\b(?:para|antes de|antes d|hasta|a partir de|desde)\s+(?=el\s|la\s|fin|mañana|manana|pasado|hoy|las?\s|los\s|esta|este|todos|cada|en\s)',
          caseSensitive: false,
        ),
        '',
      )
      .replaceAll(RegExp(r'^las?\s+(?=\d)', caseSensitive: false), 'a las ');
  r = r.replaceAllMapped(RegExp(r'\bel\s+(?=las?\s+\d)'), (_) => 'a ');
  r = r.replaceFirstMapped(
    RegExp(
      r'(?:el\s+)?(?:d[ií]a\s+)?(\d{1,2})\s+de\s+cada\s+mes',
      caseSensitive: false,
    ),
    (m) => 'cada ${m[1]} del mes',
  );
  // "a las 8 de la mañana" → "a las 8am": así no se confunde con el día.
  r = r.replaceAllMapped(
    RegExp(
      r'(\d{1,2})((?::\d{2})?)\s+de\s+la\s+(mañana|manana|tarde|noche|madrugada)',
      caseSensitive: false,
    ),
    (m) {
      final f = normFecha(m[3]!);
      final am =
          f == 'manana' || f == 'madrugada' || f == 'noche' && m[1] == '12';
      return '${m[1]}${m[2]}${am ? 'am' : 'pm'}';
    },
  );
  // "todas las noches a las 9", "cada mañana".
  r = r.replaceFirstMapped(
    RegExp(
      r'(?:todas\s+las|cada)\s+(mañana|manana|tarde|noche)s?(?:\s+(a\s+las?\s+\d{1,2}(?::\d{2})?)(?![\d:]|[ap]m))?',
      caseSensitive: false,
    ),
    (m) =>
        'todos los días${m[2] == null ? switch (normFecha(m[1]!)) {
                'noche' => ' a las 8pm',
                'tarde' => ' a las 4pm',
                _ => '',
              } : ' ${m[2]}${normFecha(m[1]!) == 'manana' ? 'am' : 'pm'}'}',
  );
  // "el jueves 24", "domingo 20 de diciembre": manda el número.
  r = r.replaceFirstMapped(
    RegExp(
      r'(?:el\s+)?(?:lunes|martes|mi[eé]rcoles|jueves|viernes|s[aá]bado|domingo)\s+(\d{1,2})(?!\s?[ap]m|[\d:])',
      caseSensitive: false,
    ),
    (m) => 'el ${m[1]}',
  );
  final n = normFecha(r);
  // "lunes miércoles y viernes" se repite; "los martes" ya lo entiende.
  const d = r'(?:lunes|martes|miercoles|jueves|viernes|sabados?|domingos?)';
  final lista = RegExp(
    '(?:(?:todos\\s+los|cada|los)\\s+)?$d(?:(?:\\s*,\\s*|\\s+y\\s+|\\s+)(?:los\\s+)?$d)+',
  ).firstMatch(n);
  if (lista != null) {
    final dias = [for (final m in RegExp(d).allMatches(lista[0]!)) m[0]!];
    r = r.replaceRange(
      lista.start,
      lista.end,
      'todos los ${dias.join(', ')}'.replaceFirstMapped(
        RegExp(r', (\w+)$'),
        (m) => ' y ${m[1]}',
      ),
    );
  }
  return r.trim();
}

final _bordeIni = RegExp(
  r'^(?:[\s,.;:\-]+|(?:que|de|para|y|el|la|los|las|un|una|es|son)\s+(?=\S))+',
  caseSensitive: false,
);
final _bordeFin = RegExp(
  r'(?:[\s,.;:\-]+|\s(?:que|de|del|para|y|el|la|los|las|a|al|en|con|por|es|son|antes|hasta|eso|como|tipo|desde|entre|d|ese mismo|sera|será))+$',
  caseSensitive: false,
);

String _limpiarTitulo(String s) {
  var r = s
      .replaceAll(RegExp(r'\s+'), ' ')
      .replaceAll(RegExp(r'\s+,'), ',')
      .trim();
  // "..., así que para marzo máximo" sin la fecha: no queda nada que decir.
  r = r.replaceFirst(
    RegExp(
      r'[\s,]+(?:as[ií]\s+que|por\s+lo\s+que|o\s+sea(?:\s+que)?)(?:[\s,]+(?:para|antes|m[aá]ximo|m[ií]nimo|a\s+m[aá]s\s+tardar|tiene\s+que\s+ser))*[\s,.]*$',
      caseSensitive: false,
    ),
    '',
  );
  r = r.replaceFirst(_bordeFin, '').replaceFirst(_bordeIni, '');
  r = r.replaceAll(RegExp(r'\s+es\s+(?=con\b|en\b|de\b)'), ' ').trim();
  return r.isEmpty ? s.trim() : _mayus(r);
}

Cosa _tarea(
  String cuerpo,
  String s,
  DateTime ahora,
  List<Cosa> previas, {
  bool segura = true,
}) {
  final q = _cuando(cuerpo, ahora, previas);
  var l = q.lectura;
  var heredado = q.heredado;
  if (l == null && tiemposDe(normFecha(cuerpo)).isEmpty) {
    final d = _diaDelAnterior(previas, ahora);
    if (d != null) {
      l = LecturaFecha(
        inicio: d.add(const Duration(hours: 9)),
        textoLimpio: '',
      );
      if (!l.inicio.isAfter(ahora))
        l = LecturaFecha(
          inicio: d.add(const Duration(hours: 20)),
          textoLimpio: '',
        );
      heredado = true;
    }
  }
  return Cosa(
    tipo: TipoCosa.tarea,
    texto: s,
    titulo: reConQue.hasMatch(normFecha(s))
        ? _mayus(sinSubjuntivo(q.titulo))
        : q.titulo,
    inicio: l?.inicio,
    conHora: q.conHora,
    fin: l?.fin,
    alternativa: l?.alternativa,
    recurrencia: l?.recurrencia,
    heredado: heredado,
    segura: segura,
    franja: q.franja,
  );
}

/// "mañana dentista a las 5 y comprar pan": el pan también es para mañana.
/// Solo si el plan anterior empezó diciendo el día.
DateTime? _diaDelAnterior(List<Cosa> previas, DateTime ahora) {
  for (final c in previas.reversed) {
    if (c.tipo == TipoCosa.charla || c.tipo == TipoCosa.pregunta) continue;
    if (c.tipo != TipoCosa.evento &&
        !(c.tipo == TipoCosa.tarea && c.heredado) &&
        !(c.tipo == TipoCosa.pago &&
            c.pago?.repite == null &&
            _diaPrimero(c.texto)) &&
        !(c.tipo == TipoCosa.tarea && _diaPrimero(c.texto)))
      return null;
    if (c.recurrencia != null ||
        c.dia == null ||
        !(_diaPrimero(c.texto) || c.heredado))
      return null;
    return c.dia!.isBefore(_soloDia(ahora)) ? null : c.dia;
  }
  return null;
}

bool _diaPrimero(String s) {
  final t = tiempoAl(normFecha(s));
  return t != null && t.dia && !t.pasado;
}

Cosa _evento(
  String cuerpo,
  String s,
  DateTime ahora,
  List<Cosa> previas, {
  bool segura = true,
}) {
  final n = normFecha(cuerpo);
  final cumple = RegExp(r'\b(?:cumple|cumpleanos|aniversario)\b').hasMatch(n);
  final q = _cuando(cuerpo, ahora, previas);
  final l = q.lectura;
  if (l == null ||
      !q.conHora && q.hasta == null && _reMesSuelto.hasMatch(normFecha(cuerpo))) {
    // Sin fecha (o solo con un mes) no hay evento que poner en el calendario.
    return _tarea(cuerpo, s, ahora, previas, segura: segura);
  }
  return Cosa(
    tipo: TipoCosa.evento,
    texto: s,
    titulo: q.titulo,
    inicio: l.inicio,
    conHora: q.conHora,
    fin: q.conHora ? l.fin : q.hasta,
    alternativa: q.conHora ? l.alternativa : null,
    recurrencia: l.recurrencia,
    heredado: q.heredado,
    segura: segura,
    anual: cumple,
    franja: q.franja,
  );
}

Cosa _alarma(String s, DateTime ahora, List<Cosa> previas) {
  // "a la misma hora": cuál, se pregunta.
  if (RegExp(r'\bmisma\s+hora\b').hasMatch(normFecha(s)) &&
      !RegExp(r'\d').hasMatch(s)) {
    return Cosa(
      tipo: TipoCosa.alarma,
      texto: s,
      titulo: 'Alarma',
      segura: true,
    );
  }
  final q = _cuando(
    s,
    ahora,
    previas,
    maniana: !normFecha(s).contains('siesta'),
  );
  return Cosa(
    tipo: TipoCosa.alarma,
    texto: s,
    titulo: 'Alarma',
    inicio: q.lectura?.inicio,
    conHora: q.conHora,
    recurrencia: q.lectura?.recurrencia,
    heredado: q.heredado,
    segura: q.conHora,
  );
}

/// "recuérdame llamar a mi mamá y pagar el internet mañana": un solo
/// "recuérdame" (o "tengo que") con el día al final vale para todo.
List<Cosa> _heredarAtras(List<Trozo> trozos, List<Cosa> cs, DateTime ahora) {
  if (cs.length < 2) return cs;
  final primera = normFecha(cs.first.texto);
  if (!RegExp(
    r'^(?:recuerdame|tengo\s+que|hay\s+que|necesito|debo|[a-z]{2,}[aei]r(?:me|l[aeo]s?)?)\b',
  ).hasMatch(primera))
    return cs;
  final u = cs.last;
  // "limpiar el cuarto y lavar ropa el domingo": unidas por "y", comparten.
  // "comprar pan, ver a Gonzalo el sábado" son dos, y el pan no tiene día.
  if (RegExp(r'^[a-z]{2,}[aei]r(?:me|l[aeo]s?)?\b').hasMatch(primera) &&
      !RegExp(r'^(?:tengo|hay)\b').hasMatch(primera) &&
      primera.trim().contains(' ') &&
      !(cs.length == 2 && trozos.length == 2 && trozos.last.conector.trim() == 'y')) {
    return cs;
  }
  if (!cs.every((c) => c.tipo == TipoCosa.tarea) ||
      u.dia == null ||
      u.heredado ||
      u.recurrencia != null)
    return cs;
  if (_diaPrimero(u.texto) ||
      cs.take(cs.length - 1).any((c) => c.inicio != null))
    return cs;
  if (cs
      .skip(1)
      .any(
        (c) => RegExp(
          r'^(?:recuerdame|tengo\s+que|hay\s+que|necesito|debo)\b',
        ).hasMatch(normFecha(c.texto)),
      ))
    return cs;
  // Solo si el día va al final de la frase.
  final n = normFecha(u.texto);
  final ts = tiemposDe(n);
  if (ts.isEmpty || n.substring(ts.last.fin).trim().length > 2) return cs;
  final nueve = u.dia!.add(const Duration(hours: 9));
  final cuando = nueve.isAfter(ahora)
      ? nueve
      : u.dia!.add(const Duration(hours: 20));
  return [
    for (final c in cs.take(cs.length - 1))
      Cosa(
        tipo: c.tipo,
        texto: c.texto,
        titulo: c.titulo,
        inicio: cuando,
        heredado: true,
        segura: c.segura,
      ),
    u,
  ];
}
