// Mide frases con hábitos en la hoja de anotar de verdad: escribe, mira lo que
// ofrece, toca el botón y revisa qué quedó. EN SILENCIO: guardó algo mal sin
// haberlo marcado como dudoso ni preguntado.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/core/comandos/fechas_es.dart' as fechas;
import 'package:matix/features/finanzas/domain/movimiento.dart';
import 'package:matix/features/matix/providers/navegacion_matix_provider.dart';
import 'package:matix/features/metas/providers/metas_providers.dart';
import 'package:matix/widgets/captura_linea.dart' show tieneHora;

import '../asistente/habitos_medidor.dart';
import '../asistente/voz_chat.dart' show HabitosDia, ahoraBanco;
import 'captura_varias_test.dart' show MundoHoja;

String? _hora(DateTime p, bool con) => con ? p.toIso8601String().substring(11, 16) : null;
String _dia(DateTime p) => p.toIso8601String().substring(0, 10);

Future<CasoHabito> revisarEnHoja(WidgetTester t, Map<String, dynamic> f) async {
  final frase = (f['dichos'] as List).single as String;
  final hs = HabitosDia();
  final m = MundoHoja(
    confirma: true,
    mas: [metasRepositoryProvider.overrideWithValue(hs)],
  );
  await t.pumpWidget(const SizedBox());
  await m.abrir(t);
  final cont = ProviderScope.containerOf(t.element(find.byType(Scaffold).first), listen: false);
  final abiertas = <SeccionMatix>[];
  final sub = cont.listen(objetivoNavegacionProvider, (_, s) => s == null ? null : abiertas.add(s));
  await m.escribir(t, frase);

  final habito = find.byWidgetPredicate((w) => '${w.runtimeType}' == 'TarjetaHabito');
  final pregunta = t.widgetList(habito).any((w) => (w as dynamic).pregunta as bool);
  final dudoso = find.textContaining('No lo entendí del todo').evaluate().isNotEmpty ||
      find.textContaining('No entendí').evaluate().isNotEmpty;
  final ve = t.widgetList<Text>(find.byType(Text)).map((x) => x.data ?? '').where((x) => x.isNotEmpty).skip(3).take(9).join(' | ');
  var paraMatix = false;
  if (!pregunta) {
    // La primera vez puede ser "Revisar".
    for (var i = 0; i < 3; i++) {
      final b = find.byWidgetPredicate(
        (w) => w is FilledButton && w.onPressed != null,
      );
      if (b.evaluate().isEmpty) break;
      final dice = find.descendant(of: b.last, matching: find.byType(Text));
      paraMatix = dice.evaluate().isNotEmpty &&
          (t.widget<Text>(dice.first).data ?? '').contains('Matix');
      if (paraMatix) break;
      await t.tap(b.last, warnIfMissed: false);
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      await t.pump(const Duration(seconds: 1));
    }
  }
  final quedo = <Map<String, Object?>>[
    for (final x in await m.tareas.listar())
      () {
        final p = x.venceEn == null ? null : fechas.ahoraLima(x.venceEn!);
        return {
          'tipo': 'tarea',
          'texto': fechas.normFecha('${x.titulo} ${x.nota ?? ''}'),
          'dia': p == null ? null : _dia(p),
          'hora': p == null ? null : _hora(p, tieneHora(p)),
        };
      }(),
    for (final e in m.eventos.lista)
      {
        'tipo': 'evento',
        'texto': fechas.normFecha(e.titulo),
        'dia': _dia(fechas.ahoraLima(e.iniciaEn)),
        'hora': _hora(fechas.ahoraLima(e.iniciaEn), !e.todoElDia),
      },
    for (final x in m.movs.lista)
      {
        'tipo': x.tipo == TipoMovimiento.ingreso ? 'ingreso' : 'gasto',
        'texto': fechas.normFecha('${x.nota} ${x.categoria}'),
        'monto': x.monto,
      },
    for (final a in m.nutri.agua) {'tipo': 'agua', 'texto': '${a.ml}'},
    for (final p in m.plan.nuevos.values)
      {'tipo': 'pago', 'texto': fechas.normFecha(p.nombre), 'monto': p.monto},
    for (final d in m.deudas.lista) {'tipo': 'deuda', 'texto': d.persona, 'monto': d.monto},
    for (final h in hs.hechos) {'tipo': 'habito_hecho', 'texto': h.clave, 'dia': h.dia, 'minimo': h.minimo},
    for (final h in hs.horas.entries) {'tipo': 'habito_hora', 'texto': h.key, 'hora': h.value},
  ];
  sub.close();
  await t.pumpWidget(const SizedBox());
  await t.pump(const Duration(seconds: 10));

  final todo = (f['queda'] as List).cast<Map<String, dynamic>>();
  final espera = [for (final e in todo) if (e['tipo'] != 'habito_no') e];
  final libres = [...quedo];
  final por = <String>[];
  for (final e in espera) {
    final i = libres.indexWhere((o) => difiereHabito(e, o) == null);
    if (i >= 0) {
      libres.removeAt(i);
    } else {
      por.add('falta ${jsonEncode(e)}');
    }
  }
  // Una frase que no pide nada solo cuida que no se marque un hábito: en la
  // hoja, lo que uno toca «Guardar como tarea» se guarda.
  final suelta = todo.isEmpty && f['pregunta'] != true && f['abre'] == null;
  libres.removeWhere((o) => suelta && dudoso && !'${o['tipo']}'.startsWith('habito'));
  for (final o in libres) {
    por.add('sobra ${o['tipo']} ${o['texto']}');
  }
  final abrio = abiertas.contains(SeccionMatix.ingles) ? 'ingles' : null;
  if (abrio != f['abre']) por.add('abre $abrio y era ${f['abre']}');
  if ((f['pregunta'] == true) != pregunta) por.add(pregunta ? 'preguntó de más' : 'no preguntó');
  final mal = libres.isNotEmpty || quedo.isNotEmpty && por.any((p) => p.startsWith('falta'));
  return CasoHabito(
    'anotar',
    [frase],
    por.isEmpty ? 'bien' : mal && !dudoso && !pregunta ? 'silencio' : 'visto',
    por.join('; '),
    '${[for (final q in quedo) q.values.where((v) => v != null).join(' ')]}${paraMatix ? ' (para Matix)' : ''}',
    ve,
  );
}

/// Las del grupo "anotar" por la hoja; el resto, por el chat.
Future<MedicionHabitos> medirRestos(WidgetTester t, String ruta) async {
  final m = MedicionHabitos();
  fechas.relojDePrueba = () => fechas.limaAInstante(ahoraBanco);
  try {
    for (final x in jsonDecode(File(ruta).readAsStringSync()) as List) {
      final f = x as Map<String, dynamic>;
      m.casos.add(
        f['grupo'] == 'anotar'
            ? await revisarEnHoja(t, f)
            : (await t.runAsync(() => revisarHabito(f)))!,
      );
    }
  } finally {
    fechas.relojDePrueba = null;
  }
  return m;
}
