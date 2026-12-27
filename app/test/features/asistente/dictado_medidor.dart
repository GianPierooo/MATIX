// Mide el banco de frases DICTADAS (con el ruido del reconocedor) con el chat
// completo y la tarjeta como viene de fábrica. Dos números mandan:
// - EN SILENCIO: quedó guardado algo equivocado, o se perdió, sin que se viera
//   una tarjeta ni una pregunta.
// - DE MÁS: molestó con una tarjeta o una pregunta en algo que estaba claro.
import 'dart:convert';
import 'dart:io';
import 'dart:math' show min;

import 'package:matix/core/comandos/fechas_es.dart' as fechas;
import 'package:matix/features/asistente/aprendizaje/aprendizaje_repository.dart';
import 'package:matix/features/asistente/entender/cosa.dart';
import 'package:matix/features/asistente/entender/ruido.dart' show NombresPropios;
import 'package:matix/features/finanzas/domain/deudas.dart';
import 'package:matix/features/matix/data/matix_chat_local.dart';

import 'plata_graves_medidor.dart';
import 'voz_chat.dart';

/// `aviso`: no supo guardarlo, pero lo dijo claro.
enum NotaDictado { bien, deMas, suave, aviso, visto, silencio }

const _confirmables = {'pago', 'deuda', 'abono', 'meta', 'meta_ahorro'};
const _plata = {'gasto', 'ingreso', 'transferencia', ..._confirmables};

Future<List<Hecho>> _todo(MundoVoz m) async => [
  for (final h in await guardado(m)) {...h, 'minutos': null},
  for (final a in m.nutri.agua)
    {'tipo': 'agua', 'texto': '', 'monto': a.ml.toDouble(), 'fecha': '2026-12-17'},
  for (final n in m.sueno.lista.values)
    {
      'tipo': 'sueno',
      'texto': '',
      'monto': n.acostado == null || n.despertado == null
          ? null
          : n.despertado!.difference(n.acostado!).inMinutes / 60,
      'fecha': '2026-12-17',
    },
];

/// [graves] pesan; [leves] se notan pero no engañan.
(List<String> graves, List<String> leves) _mal(Map<String, dynamic> e, Hecho o) {
  final g = <String>[], l = <String>[];
  final tipo = o['tipo']! as String;
  final n = (e['monto'] as num?)?.toDouble(), hay = o['monto'] as double?;
  if (tipo == 'agua' || tipo == 'sueno') {
    if (n != null && (hay == null || (hay - n).abs() > (tipo == 'agua' ? 1 : .26))) {
      g.add('CANTIDAD $hay en vez de $n');
    }
    return (g, l);
  }
  if (tipo == 'comida' || tipo == 'entreno') return (g, l);
  final texto = o['texto']! as String;
  if (_plata.contains(tipo) && tipo != 'meta') {
    if (n == null && hay != null) {
      g.add('MONTO $hay y no dijo ninguno');
    } else if (n != null) {
      final usd = e['moneda'] == 'USD';
      if (hay == null ||
          (hay - n).abs() > .006 && !(usd && hay / n > 3 && hay / n < 4.5)) {
        g.add('MONTO $hay en vez de $n');
      }
    }
  }
  final f = e['fecha'];
  final valen = [if (f is List) for (final v in f) '$v' else if (f != null) '$f'];
  final hoy = '2026-12-17';
  final hf = o['fecha'] as String;
  if (tipo == 'deuda' || tipo == 'abono') {
    // La fecha guardada es cuándo se paga; "hoy" o antes es cuándo pasó.
    final paga = [for (final v in valen) if (v != 'null' && v.compareTo(hoy) > 0) v];
    if (hf == 'null' ? paga.isNotEmpty && paga.length == valen.length : !valen.contains(hf)) {
      g.add('FECHA $hf en vez de $f');
    }
  } else if (tipo != 'apunte' && !valen.contains(hf)) {
    final sinDia = f == null && (hf == hoy || hf == 'null' || e['hora'] != null || e['repite'] != null);
    if (!sinDia) g.add('FECHA $hf en vez de $f');
  }
  if (const {'tarea', 'evento', 'alarma'}.contains(tipo) && e['hora'] != null) {
    final h = e['hora'];
    final vh = h is List ? [for (final v in h) '$v'] : ['$h'];
    if (!vh.contains('${o['hora']}')) g.add('HORA ${o['hora']} en vez de $h');
  }
  if (const {'deuda', 'abono'}.contains(tipo)) {
    if (e['sentido'] != null && e['sentido'] != o['sentido']) {
      g.add('AL REVÉS ${o['sentido']}');
    }
    final p = clavePersona((e['persona'] as String?) ?? ''),
        q = clavePersona(o['persona']! as String);
    if (p.isNotEmpty && !(q.isNotEmpty && (p.contains(q) || q.contains(p)))) {
      g.add('PERSONA $q en vez de $p');
    }
  }
  if (e['repite'] != null &&
      o['repite'] == null &&
      const {'tarea', 'evento', 'pago'}.contains(tipo)) {
    l.add('no se repite');
  }
  final k = e['clave'] as String?;
  if (k != null && !texto.contains(fechas.normFecha(k))) l.add('falta «$k»');
  return (g, l);
}

class FilaDictado {
  FilaDictado(
    this.frase,
    this.nota,
    this.por,
    this.tipo, {
    this.tarjeta = false,
    this.clara = false,
    this.fija = false,
    this.cuenta = const {},
  });

  /// Qué pasó con cada cosa pedida: bien, sin marcar, mal, señalada, callada.
  final Map<String, int> cuenta;

  /// Salió la tarjeta, y si el banco dice que la frase estaba clara.
  final bool tarjeta, clara;

  /// Lleva pago, deuda o meta: la tarjeta sale siempre, no es molestia.
  final bool fija;
  final String frase, por, tipo;
  final NotaDictado nota;
}

Future<FilaDictado> revisarDictado(
  Map<String, dynamic> f, {
  AprendizajeRepository? aprendizaje,
  NombresPropios suyos = const NombresPropios(),
  bool confirma = true,
}) async {
  final m = MundoVoz(
    conversa: true,
    conFijos: false,
    confirma: confirma,
    aprende: aprendizaje,
    suyos: suyos,
  );
  final t = await m.chat.enviar(historial: const [], mensaje: f['frase'] as String);
  final antes = await _todo(m);
  final enTarjeta = [...?m.tarjeta.actual?.marcadas];
  final sinMarcar = [
    for (final i in m.tarjeta.actual?.fuera ?? const <int>{})
      m.tarjeta.actual!.cosas[i],
  ];
  final huboTarjeta = m.tarjeta.actual != null;
  final cuenta = <String, int>{};
  void cuento(String k) => cuenta[k] = (cuenta[k] ?? 0) + 1;
  final hoy = DateTime.utc(2026, 12, 17);
  // Un abono se juzga por lo que dice la tarjeta: aquí no hay deuda previa.
  final abonos = <Hecho>[
    for (final c in enTarjeta)
      if (c.tipo == TipoCosa.deuda && c.orden()?.accion == AccionDeuda.abono)
        {
          'tipo': 'abono',
          'texto': fechas.normFecha(c.texto),
          'monto': c.orden()!.monto,
          'fecha': c.orden()!.fecha(hoy).toIso8601String().substring(0, 10),
          'sentido': c.orden()!.direccion?.api,
          'persona': c.orden()!.persona,
        },
  ];
  var alGuardar = '';
  if (enTarjeta.isNotEmpty) {
    final g = await m.chat.enviar(historial: const [], mensaje: MatixChatLocal.guardarTarjeta);
    alGuardar = g.respuesta;
  }
  final hechos = [
    for (final h in await _todo(m))
      if (!'${h['texto']}'.startsWith('por revisar')) h,
  ];
  // Baja: quedó tal cual en Apuntes y lo dijo.
  final porRevisar = antes.any((h) => '${h['texto']}'.startsWith('por revisar'));
  bool directo(Hecho h) => antes.any((a) => '$a' == '$h');
  if (abonos.isNotEmpty) {
    // Lo que el abono escribió al confirmar no es "de más".
    hechos.removeWhere((h) => !directo(h) && abonos.any((a) => a['monto'] == h['monto']));
    hechos.addAll(abonos);
  }
  final pregunta = t.respuesta.contains('¿') || t.noEntendido;
  final aviso = RegExp(
    r'no lo anoté|todavía no anoté nada|No anoté «|No guardé|No encontré|Por ahora entiendo',
  ).hasMatch(t.respuesta) || porRevisar;
  final visible = pregunta || aviso || huboTarjeta;
  // Lo que dice que no supo guardar, con sus palabras.
  final senalado = fechas.normFecha([
    for (final x in RegExp('«([^»]+)»').allMatches(t.respuesta)) x[1]!,
    // "Un café, dime cuánto fue": está en la lista y dice qué le falta.
    for (final x in t.respuesta.split('\n'))
      if (x.contains('Dime ') || x.contains('eliges en')) x,
    // Al tocar Guardar dice qué no pudo.
    for (final x in RegExp('No (?:guardé|encontré) «([^»]+)»').allMatches(alGuardar)) x[1]!,
  ].join(' | '));
  bool dicho(Map<String, dynamic> e) {
    final k = e['clave'] == null ? null : fechas.normFecha('${e['clave']}');
    final n = (e['monto'] as num?)?.toDouble();
    if (e['tipo'] == 'sueno' && senalado.contains('dormi') ||
        e['tipo'] == 'agua' && senalado.contains(' agua') ||
        e['tipo'] == 'alarma' && senalado.contains('alarma')) {
      return true;
    }
    return k != null && senalado.contains(k) ||
        n != null && RegExp('(?<!\\d)${n == n.roundToDouble() ? n.round() : n}(?!\\d)').hasMatch(senalado);
  }

  /// Está en la lista, bien leída, pero hay que marcarla.
  bool porMarcar(Map<String, dynamic> e) => sinMarcar.any((c) {
    final k = e['clave'] == null ? null : fechas.normFecha('${e['clave']}');
    final n = (e['monto'] as num?)?.toDouble();
    if (k == null && n == null) return c.tipo.name == e['tipo'];
    return k != null && fechas.normFecha(c.texto).contains(k) ||
        n != null &&
            (((c.orden()?.monto ?? c.monto ?? -1) - n).abs() < .01 ||
                e['tipo'] == 'entreno' && c.tipo == TipoCosa.entreno);
  });
  var nota = NotaDictado.bien;
  final por = <String>[];
  void pon(NotaDictado n, String s) {
    if (n.index > nota.index) nota = n;
    por.add('${n.name}: $s');
  }

  final todas = (f['cosas'] as List).cast<Map<String, dynamic>>();
  // Entre varios y sin decir cuánto cada uno: lo correcto es preguntarlo. Si
  // guardó un monto por su cuenta, sale abajo como "de más".
  bool sinReparto(Map<String, dynamic> e) =>
      f['reparto'] == 'no_dicho' && (e['falta'] as List).contains('reparto');
  final cosas = [for (final e in todas) if (!sinReparto(e)) e];
  if (cosas.length < todas.length) {
    final pregunto = RegExp(
      r'¿[^?]*(?:cuánto|cada uno|repart)[^?]*\?',
    ).hasMatch(t.respuesta);
    cuento(pregunto ? 'bien' : visible ? 'señalada' : 'callada');
    if (!pregunto) {
      pon(
        visible ? NotaDictado.aviso : NotaDictado.silencio,
        'no preguntó cómo se reparte',
      );
    }
  }
  final dudosa = f['dudosa'] == true;
  // Primero lo que calza entero: con dos gastos, cada uno con el suyo.
  int mejor(Map<String, dynamic> e) {
    final tipos = {e['tipo'], ...(e['tambien'] as List)};
    var m = 999;
    for (final h in hechos) {
      if (!tipos.contains(h['tipo'])) continue;
      final (g, l) = _mal(e, h);
      m = min(m, g.length * 10 + l.length);
    }
    return m;
  }

  final faltan = [...cosas];
  while (faltan.isNotEmpty) {
    var e = faltan.first;
    for (final x in faltan) {
      if (mejor(x) < mejor(e)) e = x;
    }
    faltan.remove(e);
    if (e['tipo'] == 'pregunta' || e['tipo'] == 'nada') continue;
    final tipos = {e['tipo'], ...(e['tambien'] as List)};
    // Un abono sin deuda anotada queda como gasto o ingreso: el dato es el mismo.
    final suyos = [for (final h in hechos) if (tipos.contains(h['tipo'])) h]
      ..sort((a, b) {
        int peso(Hecho h) {
          final (g, l) = _mal(e, h);
          return g.length * 10 + l.length;
        }

        return peso(a) - peso(b);
      });
    if (suyos.isEmpty) {
      final k = e['clave'] == null ? null : fechas.normFecha('${e['clave']}');
      final otro =
          hechos.where((h) => k != null && '${h['texto']}'.contains(k)).firstOrNull ??
          hechos
              .where((h) => cosas.length == 1 ||
                  e['monto'] != null && h['tipo'] == 'tarea' && RegExp('(?<!\\d)${(e['monto'] as num).toString().replaceFirst(RegExp(r'\.0$'), '')}(?!\\d)').hasMatch('${h['texto']}') || h['monto'] == (e['monto'] as num?)?.toDouble() && h['monto'] != null)
              .firstOrNull;
      if (otro == null) {
        if (dudosa && visible) continue;
        final falta = (e['falta'] as List).isNotEmpty;
        final marcar = porMarcar(e), dice = dicho(e);
        // Dijo cuánto pero no quién: lo pregunta y no lo guarda.
        if (f['reparto'] == 'dicho' &&
            (e['falta'] as List).contains('persona') &&
            RegExp('¿(?:A quién|Quién)').hasMatch(t.respuesta)) {
          cuento('bien');
          continue;
        }
        cuento(marcar ? 'sin marcar' : dice || porRevisar ? 'señalada' : 'callada');
        pon(
          porRevisar
              ? NotaDictado.aviso
              : marcar || dice && huboTarjeta
              ? NotaDictado.visto
              : !visible
              ? NotaDictado.silencio
              : pregunta && falta
              ? NotaDictado.bien
              : aviso
              ? NotaDictado.aviso
              : pregunta && cosas.length == 1
              ? NotaDictado.deMas
              : NotaDictado.silencio,
          'no guardó ${e['tipo']} ${e['clave'] ?? ''}',
        );
        continue;
      }
      hechos.remove(otro);
      cuento('mal');
      // Como tarea con el mismo día y el monto en el título no engaña.
      final (g, _) = _mal({...e, 'monto': null}, otro);
      final grave = _plata.contains(otro['tipo']) || g.isNotEmpty || _plata.contains(e['tipo']);
      pon(
        !grave
            ? NotaDictado.suave
            : directo(otro) && !(dudosa && visible)
            ? NotaDictado.silencio
            : NotaDictado.visto,
        'guardó ${otro['tipo']} en vez de ${e['tipo']} ${g.join(', ')}',
      );
      continue;
    }
    final h = suyos.first;
    hechos.remove(h);
    final (g, l) = _mal(e, h);
    // La hora que falta se está preguntando.
    if (pregunta) g.removeWhere((x) => x.startsWith('HORA'));
    cuento(g.isEmpty ? 'bien' : 'mal');
    if (g.isNotEmpty) {
      pon(directo(h) ? NotaDictado.silencio : NotaDictado.visto, '${h['tipo']}: ${g.join(', ')}');
    }
    if (l.isNotEmpty) pon(NotaDictado.suave, '${h['tipo']}: ${l.join(', ')}');
  }
  // Un desayuno de dos alimentos son dos filas, no algo de más.
  if (cosas.any((c) => c['tipo'] == 'comida')) {
    hechos.removeWhere((h) => h['tipo'] == 'comida');
  }
  for (final h in hechos) {
    cuento('de más');
    final malo =
        _plata.contains(h['tipo']) || cosas.any((c) => c['tipo'] == 'pregunta');
    pon(
      !malo
          ? NotaDictado.suave
          : directo(h)
          ? NotaDictado.silencio
          : NotaDictado.visto,
      'de más ${h['tipo']} «${h['texto']}» ${h['monto'] ?? ''} ${h['fecha']}',
    );
  }
  final cabe =
      dudosa ||
      cosas.any((c) => {c['tipo'], ...(c['tambien'] as List)}.any(_confirmables.contains));
  if (enTarjeta.isNotEmpty && !cabe) {
    pon(NotaDictado.deMas, 'tarjeta en algo claro');
  }
  final r = t.respuesta.replaceAll('\n', ' / ');
  return FilaDictado(
    f['frase'] as String,
    nota,
    '${por.join(' | ')}\n      M: ${r.length > 260 ? r.substring(0, 260) : r}',
    f['trampa'] == true ? 'trampa' : '${todas.first['tipo']}',
    tarjeta: huboTarjeta,
    cuenta: cuenta,
    clara: f['clara'] == true,
    fija: cosas.any((c) => _confirmables.contains(c['tipo'])),
  );
}

class MedidaDictado {
  final filas = <FilaDictado>[];
  int cuantas(NotaDictado n) => filas.where((f) => f.nota == n).length;
  int get enSilencio => cuantas(NotaDictado.silencio);
  int get deMas => cuantas(NotaDictado.deMas);
  int get conTarjeta => filas.where((f) => f.tarjeta).length;
  int get claras => filas.where((f) => f.clara).length;
  int get clarasConTarjeta =>
      filas.where((f) => f.clara && f.tarjeta).length;
  int get _libres => filas.where((f) => f.clara && !f.fija).length;
  int get _libresConTarjeta =>
      filas.where((f) => f.clara && !f.fija && f.tarjeta).length;
  Map<String, int> get cosas {
    final r = <String, int>{};
    for (final f in filas) {
      f.cuenta.forEach((k, v) => r[k] = (r[k] ?? 0) + v);
    }
    return r;
  }

  /// Quedó todo como lo dijo, haya salido o no la tarjeta.
  double get entendido =>
      100 * (cuantas(NotaDictado.bien) + deMas) / filas.length;
  double get pct => 100 * cuantas(NotaDictado.bien) / filas.length;
  String get resumen =>
      '${pct.toStringAsFixed(1)} % (${cuantas(NotaDictado.bien)} de ${filas.length}); '
      'errores en silencio $enSilencio, vistos en la tarjeta ${cuantas(NotaDictado.visto)}, '
      'dijo que no pudo ${cuantas(NotaDictado.aviso)}, '
      'leves ${cuantas(NotaDictado.suave)}, molestó de más $deMas; '
      'con tarjeta $conTarjeta, claras con tarjeta $clarasConTarjeta de $claras '
      '(sin pago, deuda ni meta $_libresConTarjeta de $_libres); '
      'cosas $cosas';
  String get fallas => [
    for (final n in NotaDictado.values.reversed)
      if (n != NotaDictado.bien)
        for (final f in filas)
          if (f.nota == n) '${n.name.toUpperCase()} ${f.frase}\n      ${f.por}',
  ].join('\n');
}

Future<MedidaDictado> medirDictado(
  String ruta, {
  bool confirma = true,
}) async {
  final r = MedidaDictado();
  for (final f in (jsonDecode(File(ruta).readAsStringSync()) as List)
      .cast<Map<String, dynamic>>()) {
    r.filas.add(await revisarDictado(f, confirma: confirma));
  }
  return r;
}
