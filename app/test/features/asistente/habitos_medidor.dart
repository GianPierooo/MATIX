// Mide las frases de inglés, hábitos diarios, sueño y alarma, y las que
// corrigen lo recién anotado (varios dichos seguidos). Un caso vale si al
// final quedó justo lo pedido. EN SILENCIO: quedó algo equivocado, de más o de
// menos, y no lo mostró una tarjeta, una pregunta ni un aviso.
import 'dart:convert';
import 'dart:io';

import 'package:matix/core/comandos/fechas_es.dart' as fechas;

import 'voz_chat.dart';
import 'voz_medidor.dart';

const _hoy = '2026-12-17';

class CasoHabito {
  CasoHabito(this.grupo, this.dichos, this.nota, this.por, this.quedo, this.dijo);
  final String grupo;
  final List<String> dichos;

  /// bien | visto (falló, pero se nota) | silencio
  final String nota;
  final String por, quedo, dijo;
}

class MedicionHabitos {
  final casos = <CasoHabito>[];
  int cuantos(String nota, [String? g]) =>
      casos.where((c) => c.nota == nota && (g == null || c.grupo == g)).length;
  String get resumen {
    final gs = {for (final c in casos) c.grupo};
    return '${cuantos('bien')}/${casos.length} bien, '
        '${cuantos('silencio')} en silencio | ${[
      for (final g in gs) '$g ${cuantos('bien', g)}/${casos.where((c) => c.grupo == g).length}'
          ' (${cuantos('silencio', g)})',
    ].join(', ')}';
  }

  String get fallas => [
    for (final c in casos)
      if (c.nota != 'bien')
        '${c.nota.toUpperCase()} [${c.grupo}] ${c.dichos.join(' // ')}\n'
            '     ${c.por}\n     quedó: ${c.quedo}\n     dijo: ${c.dijo.replaceAll('\n', ' / ')}',
  ].join('\n');
}

/// Lo que quedó, en el formato del banco.
Future<List<Map<String, Object?>>> _quedo(MundoVoz m, List<Obtenida> os) async => [
  for (final o in os)
    if (!const {'charla', 'pregunta', 'orden', 'sueno'}.contains(o.tipo) &&
        (!o.sinGuardar || o.tipo == 'comida'))
      {
        'tipo': o.tipo,
        'texto': fechas.normFecha(o.texto),
        'dia': o.dia,
        'hora': o.hora,
        'monto': o.monto,
      },
  for (final n in m.sueno.lista.values)
    {
      'tipo': 'sueno',
      'texto': '',
      'dia': n.noche.toIso8601String().substring(0, 10),
      'hora': _hora(n.acostado),
      'hasta': _hora(n.despertado),
    },
  for (final h in m.habitosDia.hechos)
    {'tipo': 'habito_hecho', 'texto': h.clave, 'dia': h.dia, 'minimo': h.minimo},
  for (final h in m.habitosDia.horas.entries)
    {'tipo': 'habito_hora', 'texto': h.key, 'hora': h.value},
];

String? _hora(DateTime? d) =>
    d == null ? null : fechas.ahoraLima(d).toIso8601String().substring(11, 16);

const _iguales = {
  'tarea': {'tarea', 'evento'},
  'evento': {'evento', 'tarea'},
};

String? difiereHabito(Map<String, dynamic> e, Map<String, Object?> o) {
  final tipo = e['tipo'] as String;
  if (!(_iguales[tipo] ?? {tipo}).contains(o['tipo'])) return 'tipo';
  final k = e['clave'] as String?;
  final sinClave = const {'alarma', 'sueno', 'agua'}.contains(tipo);
  if (!sinClave && k != null && !'${o['texto']}'.contains(fechas.normFecha(k)) &&
      // Se guarda con su sinónimo.
      !(k == 'chamba' && '${o['texto']}'.contains('trabajo'))) {
    return 'texto';
  }
  if (e['persona'] != null) {
    final lado = e['direccion'] == 'debo' ? 'debo ' : 'me deben ';
    if (!'${o['texto']}'.startsWith(lado)) return 'al revés';
    if (!'${o['texto']}'.contains(fechas.normFecha(e['persona'] as String))) return 'persona';
  }
  final n = (e['monto'] as num?)?.toDouble(), hay = o['monto'] as double?;
  if (const {'gasto', 'ingreso', 'deuda'}.contains(tipo) &&
      n != null &&
      (hay == null || (hay - n).abs() > .006)) {
    return 'monto $hay';
  }
  if (tipo == 'habito_hora') return e['hora'] == o['hora'] ? null : 'hora ${o['hora']}';
  final d = e['dia'];
  if (d != null && (o['dia'] ?? _hoy) != d && !const {'deuda', 'agua'}.contains(tipo)) {
    return 'dia ${o['dia']}';
  }
  if (tipo == 'habito_hecho') {
    return (e['minimo'] == true) == (o['minimo'] == true) ? null : 'mínimo';
  }
  if (e['hora'] != null && const {'alarma', 'tarea', 'evento', 'sueno'}.contains(tipo) && e['hora'] != o['hora']) {
    return 'hora ${o['hora']}';
  }
  if (tipo == 'sueno' && e['hasta'] != null && e['hasta'] != o['hasta']) return 'hasta ${o['hasta']}';
  return null;
}

Future<CasoHabito> revisarHabito(Map<String, dynamic> f) async {
  final dichos = (f['dichos'] as List).cast<String>();
  final m = MundoVoz(conversa: true, conFijos: false, confirma: true);
  for (final d in dichos.take(dichos.length - 1)) {
    m.ultimo = await m.chat.enviar(historial: const [], mensaje: d);
    m.habitosDia.abierto = m.ultimo.navegacion ?? m.habitosDia.abierto;
  }
  final duda = f['pregunta'] == true;
  final todo = (f['queda'] as List).cast<Map<String, dynamic>>();
  // "Hoy no pude" no escribe nada: basta con que no guarde.
  final espera = [for (final e in todo) if (e['tipo'] != 'habito_no') e];
  await m.chat.enviar(historial: const [], mensaje: dichos.last).then((t) => m.ultimo = t);
  m.habitosDia.abierto = m.ultimo.navegacion ?? m.habitosDia.abierto;
  final t = m.ultimo;
  final tarjeta = m.tarjeta.actual != null;
  final os = await m.recoger(dichos.last, acepta: espera.isNotEmpty);
  final quedo = await _quedo(m, os);
  final por = <String>[];
  final libres = [...quedo];
  for (final e in espera) {
    final i = libres.indexWhere((o) => difiereHabito(e, o) == null);
    if (i >= 0) {
      libres.removeAt(i);
      continue;
    }
    final j = libres.where((o) => (_iguales[e['tipo']] ?? {e['tipo']}).contains(o['tipo'])).firstOrNull;
    por.add('falta ${e['tipo']} ${e['clave'] ?? ''} ${e['dia'] ?? ''} ${e['hora'] ?? ''} ${e['monto'] ?? ''}'
        '${j == null ? '' : ' (${difiereHabito(e, j)})'}');
  }
  for (final o in libres) {
    por.add('sobra ${o['tipo']} ${o['texto']}');
  }
  final abre = f['abre'] as String?;
  if (abre != m.habitosDia.abierto) por.add('abre ${m.habitosDia.abierto} y era $abre');
  final pregunta = t.respuesta.contains('¿') || t.noEntendido || t.opciones != null;
  if (duda && !pregunta && !tarjeta) por.add('no preguntó');
  if (todo.any((e) => e['tipo'] == 'habito_no') && quedo.isEmpty && t.noEntendido) {
    por.add('no entendió que hoy no');
  }
  final aviso = RegExp(
    r'no lo anoté|todavía no anoté nada|No anoté «|No guardé|No encontré|Por ahora entiendo|No supe|no lo entendí',
  ).hasMatch(t.respuesta);
  final guardoMal = libres.isNotEmpty || por.any((p) => p.startsWith('falta'));
  // Matix no puede quitar una alarma del Reloj: decirlo sería mentira.
  final miente = abre == 'reloj' && RegExp(r'[Qq]uité|[Aa]pagué|[Bb]orré|[Ee]liminé').hasMatch(t.respuesta);
  if (miente) por.add('dice que la quitó');
  if (miente) return CasoHabito(f['grupo'] as String, dichos, 'silencio', por.join('; '), '$quedo', t.respuesta);
  final nota = por.isEmpty
      ? 'bien'
      : guardoMal && !tarjeta && !aviso && !(pregunta && libres.isEmpty)
      ? 'silencio'
      : 'visto';
  return CasoHabito(
    f['grupo'] as String,
    dichos,
    nota,
    por.join('; '),
    '${[for (final q in quedo) q.values.where((v) => v != null).join(' ')]}',
    t.respuesta,
  );
}

Future<MedicionHabitos> medirHabitos(String ruta) async {
  final m = MedicionHabitos();
  for (final f in jsonDecode(File(ruta).readAsStringSync()) as List) {
    m.casos.add(await revisarHabito(f as Map<String, dynamic>));
  }
  return m;
}
