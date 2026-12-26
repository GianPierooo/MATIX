// Mide lo que Matix entiende al conversar: frases de algo por hacer (qué es,
// qué día, si es en la tarde, si dijo que no puede antes) y respuestas a sus
// preguntas. Todo o nada: si un dato está mal, la frase cuenta como mala.
import 'dart:convert';
import 'dart:io';

import 'package:matix/core/comandos/fechas_es.dart' show normFecha;
import 'package:matix/features/asistente/conversar/asunto.dart';
import 'package:matix/features/asistente/conversar/respuestas.dart';
import 'package:matix/features/asistente/entender/entender.dart';

final ahoraConversa = DateTime.utc(2026, 12, 17, 10);

String? _d(DateTime? d) => d?.toIso8601String().substring(0, 10);
String? _h(DateTime? d) => d?.toIso8601String().substring(11, 16);
String? _f(String? f) => f == null ? null : normFecha(f);

class MedidaConversa {
  int frases = 0, frasesBien = 0, respuestas = 0, respuestasBien = 0;
  final fallas = <String>[];
  final porQue = <String, (int, int)>{};

  double get pctFrases => frasesBien * 100 / frases;
  double get pctRespuestas => respuestasBien * 100 / respuestas;
  double get pct => (frasesBien + respuestasBien) * 100 / (frases + respuestas);

  void _cuenta(String k, bool ok) {
    final (a, b) = porQue[k] ?? (0, 0);
    porQue[k] = (a + (ok ? 1 : 0), b + 1);
  }

  String get resumen =>
      'TOTAL ${pct.toStringAsFixed(1)} % (frases $frasesBien/$frases = ${pctFrases.toStringAsFixed(1)} %, '
      'respuestas $respuestasBien/$respuestas = ${pctRespuestas.toStringAsFixed(1)} %)\n'
      '${[for (final e in porQue.entries) '  ${e.key}: ${e.value.$1}/${e.value.$2}'].join('\n')}';
}

MedidaConversa medirConversa(String ruta) {
  final j = jsonDecode(File(ruta).readAsStringSync()) as Map<String, dynamic>;
  final m = MedidaConversa();
  for (final f in (j['frases'] as List).cast<Map<String, dynamic>>()) {
    m.frases++;
    final cs = entender(f['frase'] as String, ahoraConversa);
    final c = cs.isEmpty ? null : cs.first;
    final malos = <String>[];
    if (f['cosas'] != null) {
      // Son dos cosas de verdad: que siga separándolas.
      if (cs.length != f['cosas']) malos.add('cosas: $cs');
    } else if (cs.length != 1 ||
        c!.tipo != TipoCosa.tarea &&
            c.tipo != TipoCosa.evento &&
            // Un recibo va a Plata y un propósito puede ser una meta: el resto
            // (día y palabras) se exige igual.
            !(c.tipo == TipoCosa.pago && f['asunto'] == 'pago') &&
            !(c.tipo == TipoCosa.meta &&
                const {'grande', 'viaje'}.contains(f['asunto']))) {
      malos.add('cosas: $cs');
    } else {
      final propio = c.tipo == TipoCosa.pago || c.tipo == TipoCosa.meta;
      final t = normFecha(propio ? c.texto : c.titulo).split(RegExp('[^a-z0-9ñ]+')).toSet();
      for (final k in (f['clave'] as List).cast<String>()) {
        if (!t.contains(k)) malos.add('falta "$k" en "${c.titulo}"');
      }
      final a = asuntoDe(c.titulo, tipo: c.tipo, conHora: c.conHora, dicho: c.texto).name;
      if (!propio && a != f['asunto']) malos.add('asunto $a');
      if (_d(c.inicio) != f['dia']) malos.add('día ${_d(c.inicio)}');
      final h = c.conHora ? _h(c.inicio) : null;
      // "07:00|19:00": no se puede saber; vale cualquiera si lo pregunta.
      if (!('${f['hora']}').split('|').contains('$h')) malos.add('hora $h');
      if (f['duda'] != null && c.dudaHora != f['duda']) {
        malos.add('duda ${c.dudaHora}');
      }
      if (_f(c.franja) != f['franja']) malos.add('franja ${c.franja}');
      if (_d(c.noAntes) != f['no_antes']) malos.add('no antes ${_d(c.noAntes)}');
    }
    m._cuenta('frase ${f['cosas'] != null ? 'dos cosas' : f['asunto']}', malos.isEmpty);
    malos.isEmpty
        ? m.frasesBien++
        : m.fallas.add('F ${f['frase']} -> ${malos.join('; ')} | espera $f');
  }
  for (final r in (j['respuestas'] as List).cast<Map<String, dynamic>>()) {
    m.respuestas++;
    final p = Pregunta.de(r['pregunta'] as String)!;
    final mitad = p == Pregunta.mitad;
    final o = leerRespuesta(
      p,
      r['respuesta'] as String,
      ahoraConversa,
      diaYa: mitad ? DateTime.utc(2026, 12, 18) : null,
      horaYa: mitad ? DateTime.utc(2026, 12, 18, 7) : null,
    );
    final que = switch (o.que) {
      Que.dato => 'dato',
      Que.noSe => 'no_se',
      Que.corte => 'corte',
      Que.salto => 'salto',
      Que.cancelar => 'cancelar',
      Que.otraCosa => 'otra_cosa',
      Que.noEntendi => 'no_entendi',
    };
    final malos = <String>[
      if (que != r['espera']) 'leyó $que',
      if (que == r['espera'] && que == 'dato') ...[
        if (!mitad && _d(o.dia) != r['dia']) 'día ${_d(o.dia)}',
        if (_h(o.inicio) != r['hora']) 'hora ${_h(o.inicio)}',
        if (_f(o.franja) != r['franja']) 'franja ${o.franja}',
        if (_d(o.noAntes) != r['no_antes']) 'no antes ${_d(o.noAntes)}',
        if (o.minutos != r['minutos']) 'minutos ${o.minutos}',
        if (r['si'] != null && o.si != r['si']) 'sí ${o.si}',
        if (o.monto != (r['monto'] as num?)?.toDouble()) 'monto ${o.monto}',
        if (r['texto'] != null)
          for (final k in [
            if (r['texto'] is String) ...(r['texto'] as String).split(' ') else ...(r['texto'] as List).cast<String>(),
          ])
            if (!normFecha(o.texto ?? '').contains(k)) 'falta "$k" en ${o.texto}',
      ],
    ];
    m._cuenta('respuesta ${r['espera']}', malos.isEmpty);
    malos.isEmpty
        ? m.respuestasBien++
        : m.fallas.add('R [${r['pregunta']}] ${r['respuesta']} -> ${malos.join('; ')} | espera $r');
  }
  return m;
}
