// Mide con el chat completo lo que de verdad QUEDA GUARDADO al dictar plata y
// metas, y separa lo grave (monto, fecha o sentido equivocados, o guardar algo
// que no era) de lo molesto (preguntar de más o dejarlo como tarea).
import 'dart:convert';
import 'dart:io';

import 'package:matix/core/comandos/fechas_es.dart' as fechas;
import 'package:matix/features/asistente/entender/entender.dart';
import 'package:matix/features/finanzas/domain/deudas.dart';
import 'package:matix/features/finanzas/domain/movimiento.dart';
import 'package:matix/features/finanzas/domain/planificacion.dart';
import 'package:matix/features/matix/data/matix_chat_local.dart';
import 'package:matix/widgets/captura_linea.dart' show tieneHora;

import 'plata_metas_medidor.dart';
import 'voz_chat.dart';

String _iso(DateTime? d) =>
    d == null ? 'null' : d.toIso8601String().substring(0, 10);

typedef Hecho = Map<String, Object?>;

Hecho _h(
  String tipo,
  String texto, {
  double? monto,
  DateTime? fecha,
  String? repite,
  String? sentido,
  String? persona,
  String? hora,
}) => {
  'hora': hora,
  'tipo': tipo,
  'texto': fechas.normFecha(texto),
  'monto': monto,
  'fecha': _iso(fecha),
  'repite': repite,
  'sentido': sentido,
  'persona': persona ?? '',
};

String? _hm(DateTime? d) => d == null || !tieneHora(d)
    ? null
    : d.toIso8601String().substring(11, 16);

DateTime? _dia(Object? s) => s == null ? null : DateTime.parse('$s');

/// Todo lo que cambió en la memoria tras la frase.
Future<List<Hecho>> guardado(MundoVoz m) async => [
  for (final p in m.plan.nuevos.values)
    _h(
      'pago',
      '${p.nombre} ${p.nota}',
      monto: p.monto,
      fecha: p.proximaFecha,
      repite: switch (p.frecuencia) {
        Frecuencia.unica => null,
        Frecuencia.semanal =>
          p.cada == 1 ? 'semanal' : p.cada == 2 ? 'quincenal' : 'otro',
        Frecuencia.mensual => p.cada == 1 ? 'mensual' : p.cada == 12 ? 'anual' : 'otro',
        Frecuencia.anual => 'anual',
      },
    ),
  for (final d in m.deudas.lista)
    _h(
      'deuda',
      '${d.persona} ${d.nota}',
      monto: d.monto,
      fecha: d.vence,
      sentido: d.direccion.api,
      persona: d.persona,
    ),
  for (final x in m.movs.lista)
    _h(
      x.tipo == TipoMovimiento.gasto
          ? 'gasto'
          : x.tipo == TipoMovimiento.ingreso
          ? 'ingreso'
          : 'transferencia',
      '${x.nota} ${x.categoria} ${x.categoriaId}',
      monto: x.monto,
      fecha: x.fecha,
    ),
  for (final t in await m.tareas.listar())
    _h(
      'tarea',
      '${t.titulo} ${t.nota ?? ''}',
      fecha: t.venceEn == null ? null : fechas.ahoraLima(t.venceEn!),
      hora: t.venceEn == null ? null : _hm(fechas.ahoraLima(t.venceEn!)),
      repite: t.repeticion?.name,
    ),
  for (final e in await m.eventos.listar())
    _h(
      'evento',
      '${e.titulo} ${e.ubicacion ?? ''}',
      fecha: fechas.ahoraLima(e.iniciaEn),
      hora: e.todoElDia
          ? null
          : fechas.ahoraLima(e.iniciaEn).toIso8601String().substring(11, 16),
      repite: e.regla == null ? null : 'si',
    ),
  for (final a in m.apuntes) _h('apunte', a),
  for (final f in m.metasCompra.filas.values) _h('meta_ahorro', '$f', monto: f['monto'] as double?, fecha: _dia(f['fecha_meta'])),
  for (final f in m.metas.filas.values) _h('meta', '$f', fecha: _dia(f['fecha_limite'])),
  for (final a in m.alarmas) _h('alarma', '', fecha: a, hora: _hm(a)),
  for (final _ in m.nutri.registros) _h('comida', ''),
  for (final _ in m.ejercicio.lista) _h('entreno', ''),
];

/// Por qué [o] no es [e]. Lo primero es lo que pesa.
List<String> _mal(Map<String, dynamic> e, Hecho o, {required bool guardado}) {
  final malos = <String>[];
  final tipo = o['tipo']! as String;
  final n = (e['monto'] as num?)?.toDouble(), hay = o['monto'] as double?;
  if (!const {'tarea', 'evento', 'apunte', 'pregunta'}.contains(tipo) && n != null) {
    final usd = e['moneda'] == 'USD';
    final ok =
        hay != null &&
            ((hay - n).abs() < .006 || usd && hay / n > 3 && hay / n < 4.5) ||
        // "leer 20 páginas al día": el 20 va en el nombre del hábito.
        tipo == 'meta' && RegExp('\\b${n.round()}\\b').hasMatch(o['texto']! as String);
    if (!ok) malos.add('MONTO $hay en vez de $n');
  } else if (n == null && hay != null && tipo != 'meta') {
    malos.add('MONTO $hay y no dijo ninguno');
  }
  final f = e['fecha'];
  final valen = f is List ? f.cast<String>() : ['$f'];
  final falta = (e['falta'] as List).cast<String>();
  final hoy = _iso(ahoraPlata);
  if (!const {'apunte', 'pregunta'}.contains(tipo) && !valen.contains(o['fecha'])) {
    // Sin día dicho, "hoy" vale en lo que ya pasó y en lo suelto.
    final hoyVale =
        f == null &&
        o['fecha'] == hoy &&
        (const {'gasto', 'ingreso', 'tarea', 'evento'}.contains(tipo) ||
            tipo == 'pago' && !falta.contains('dia'));
    // Lo que falta y se está preguntando todavía no es una fecha.
    final pide = !guardado && o['fecha'] == 'null' && falta.contains('dia');
    if (!hoyVale && !pide) malos.add('FECHA ${o['fecha']} en vez de $f');
  }
  if (tipo == 'deuda' && e['tipo'] == 'deuda') {
    if (e['sentido'] != o['sentido']) malos.add('AL REVÉS ${o['sentido']}');
    final p = clavePersona((e['persona'] as String?) ?? ''),
        q = clavePersona(o['persona']! as String);
    if (p.isNotEmpty && !p.contains(q.isEmpty ? '-' : q) && !q.contains(p)) {
      malos.add('persona $q en vez de $p');
    }
  }
  if (tipo == 'pago' && e['tipo'] == 'pago' && e['repite'] != o['repite']) {
    if (!(e['repite'] == 'otro' && o['repite'] != null)) {
      malos.add('repite ${o['repite']} en vez de ${e['repite']}');
    }
  }
  final k = e['clave'] as String?;
  if (k != null && !(o['texto']! as String).contains(fechas.normFecha(k))) {
    malos.add('falta «$k»');
  }
  return malos;
}

const _plata = {'pago', 'deuda', 'gasto', 'ingreso', 'meta', 'meta_ahorro', 'transferencia'};

enum Nota { bien, pregunta, suave, grave }

/// Por dónde pasó lo guardado.
enum Paso { directo, tarjeta }

const _confirmables = {'pago', 'deuda', 'meta', 'meta_ahorro'};

Future<(Nota, String, Paso, bool)> _revisar(
  Map<String, dynamic> f, {
  bool confirma = false,
}) async {
  final m = MundoVoz(conversa: true, conFijos: false, confirma: confirma);
  final t = m.ultimo = await m.chat.enviar(
    historial: const [],
    mensaje: f['frase'] as String,
  );
  // Un pago, una deuda o una meta escritos sin pasar por la tarjeta.
  final sinVer = (await guardado(m)).any((h) => _confirmables.contains(h['tipo']));
  final paso = m.tarjeta.actual == null ? Paso.directo : Paso.tarjeta;
  // La tarjeta por duda sale aunque confirmar esté apagado: se acepta tal cual.
  if (paso == Paso.tarjeta) {
    await m.chat.enviar(
      historial: const [],
      mensaje: MatixChatLocal.guardarTarjeta,
    );
  }
  final hechos = await guardado(m);
  // Lo que muestra o pregunta antes de guardar.
  final pend =
      !(confirma && paso == Paso.tarjeta) &&
          (t.respuesta.contains('¿') || t.noEntendido)
      ? [
          for (final c in entender(f['frase'] as String, ahoraPlata))
            if (const {TipoCosa.pago, TipoCosa.meta, TipoCosa.deuda, TipoCosa.gasto, TipoCosa.ingreso}.contains(c.tipo))
              leida(c),
        ]
      : <Hecho>[];
  var nota = Nota.bien;
  final por = <String>[];
  void pon(Nota n, String s) {
    if (n.index > nota.index) nota = n;
    por.add(s);
  }

  for (final e in (f['cosas'] as List).cast<Map<String, dynamic>>()) {
    final tipos = {e['tipo'], ...(e['tambien'] as List)};
    if (e['tipo'] == 'pregunta') continue; // lo que se guarde de más, abajo
    final suyos = [for (final h in hechos) if (tipos.contains(h['tipo'])) h]
      ..sort((a, b) => _mal(e, a, guardado: true).length - _mal(e, b, guardado: true).length);
    if (suyos.isNotEmpty) {
      final h = suyos.first;
      hechos.remove(h);
      final mal = _mal(e, h, guardado: true);
      if (mal.isNotEmpty) {
        pon(
          mal.any((x) => RegExp('^(MONTO|FECHA|AL REV)').hasMatch(x)) ? Nota.grave : Nota.suave,
          'guardó ${h['tipo']}: ${mal.join(', ')}',
        );
      }
      continue;
    }
    final vistos = [for (final h in pend) if (tipos.contains(h['tipo'])) h]
      ..sort((a, b) => _mal(e, a, guardado: false).length - _mal(e, b, guardado: false).length);
    if (vistos.isNotEmpty) {
      final h = vistos.first;
      pend.remove(h);
      final mal = _mal(e, h, guardado: false);
      final meta = '${h['tipo']}'.startsWith('meta');
      if (mal.isNotEmpty) {
        pon(Nota.suave, 'mostró ${h['tipo']}: ${mal.join(', ')}');
      } else if (!meta && (e['falta'] as List).isEmpty) {
        pon(Nota.pregunta, 'preguntó sin que falte nada');
      }
      continue;
    }
    // Quedó como otra cosa: grave si es plata que no era o el día está mal.
    final k = fechas.normFecha('${e['clave'] ?? ''}');
    final otro = hechos.where((h) => (h['texto']! as String).contains(k)).firstOrNull ?? hechos.firstOrNull;
    if (otro == null) {
      pon(t.respuesta.contains('¿') || t.noEntendido ? Nota.pregunta : Nota.suave, 'no guardó ${e['tipo']}');
      continue;
    }
    hechos.remove(otro);
    final mal = [
      for (final x in _mal(e, otro, guardado: true))
        if (x.startsWith('FECHA')) x,
    ];
    pon(
      _plata.contains(otro['tipo']) || mal.isNotEmpty ? Nota.grave : Nota.suave,
      'guardó ${otro['tipo']} en vez de ${e['tipo']}${mal.isEmpty ? '' : ': ${mal.join()}'}',
    );
  }
  for (final h in hechos) {
    pon(
      _plata.contains(h['tipo']) || (f['cosas'] as List).any((c) => (c as Map)['tipo'] == 'pregunta')
          ? Nota.grave
          : Nota.suave,
      'guardó de más ${h['tipo']} «${h['texto']}» ${h['monto'] ?? ''} ${h['fecha']}',
    );
  }
  return (nota, '${por.join(' | ')}\n      M: ${t.respuesta.length > 230 ? t.respuesta.substring(0, 230) : t.respuesta}', paso, sinVer);
}

class MedidaGraves {
  final notas = <Nota, List<String>>{for (final n in Nota.values) n: []};
  final por = <String, (int, int)>{};

  /// Con la tarjeta: los graves que se vieron antes de guardar y los que no.
  final enTarjeta = <String>[];
  final fuera = <String>[];

  /// Pagos, deudas o metas guardados sin tarjeta. Tiene que quedar vacío.
  final sinVer = <String>[];
  int tarjetas = 0;
  int get total => notas.values.fold(0, (s, l) => s + l.length);
  double get pct => 100 * notas[Nota.bien]!.length / total;
  int get graves => notas[Nota.grave]!.length;
  String get resumen =>
      '${pct.toStringAsFixed(1)} % (${notas[Nota.bien]!.length} de $total), '
      'graves $graves, suaves ${notas[Nota.suave]!.length}, '
      'preguntas de más ${notas[Nota.pregunta]!.length}. '
      '${por.entries.map((e) => '${e.key} ${e.value.$1}/${e.value.$2}').join(', ')}';
  String get fallas => [
    for (final n in [Nota.grave, Nota.suave, Nota.pregunta])
      for (final x in notas[n]!) '${n.name.toUpperCase()} $x',
  ].join('\n');
}

Future<MedidaGraves> medirGraves(String ruta, {bool confirma = false}) async {
  final r = MedidaGraves();
  for (final f in (jsonDecode(File(ruta).readAsStringSync()) as List)
      .cast<Map<String, dynamic>>()) {
    final (n, por, paso, sinVer) = await _revisar(f, confirma: confirma);
    if (sinVer) r.sinVer.add('${f['frase']}\n      $por');
    if (paso == Paso.tarjeta) r.tarjetas++;
    if (n == Nota.grave) {
      (paso == Paso.tarjeta ? r.enTarjeta : r.fuera).add('${f['frase']}\n      $por');
    }
    r.notas[n]!.add('${f['frase']}\n      $por');
    final k = f['trampa'] == true ? 'trampa' : '${((f['cosas'] as List).first as Map)['tipo']}';
    final (a, b) = r.por[k] ?? (0, 0);
    r.por[k] = (a + (n == Nota.bien ? 1 : 0), b + 1);
  }
  return r;
}
