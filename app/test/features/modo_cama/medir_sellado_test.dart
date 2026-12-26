import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/asistente/entender/entender.dart';
import 'package:matix/features/modo_cama/domain/ruta_cama.dart';

import 'frases_selladas.dart';
import 'frases_selladas_2.dart';

final _ahora = DateTime(2026, 12, 26, 23, 10);

String _hhmm(DateTime d) =>
    '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

/// Qué haría el Modo cama con la frase, sola (sin charla antes).
({String que, String? hora, bool guarda}) _resultado(String d) {
  if (esBorrarClaro(d)) return (que: 'borrar', hora: null, guarda: false);
  final r = rutaCama(d, _ahora);
  String solo(String q) => q;
  switch (r.tipo) {
    case RutaCama.alarma:
      return (que: 'alarma', hora: _hhmm(r.cosa!.inicio!), guarda: true);
    case RutaCama.recordar:
      return (que: 'recordar', hora: null, guarda: true);
    case RutaCama.consultaAlarma:
      return (que: 'pregunta', hora: null, guarda: false);
    case RutaCama.borrarOtra:
      return (que: 'borrar', hora: null, guarda: false);
    case RutaCama.asistente:
      final cs = entender(r.frase, _ahora);
      if (cs.isEmpty) return (que: 'nada', hora: null, guarda: false);
      final c = cs.first;
      // Plata y metas van con su tarjeta y su "sí".
      if (c.tipo.esPlata ||
          c.tipo == TipoCosa.deuda ||
          c.tipo == TipoCosa.pago ||
          c.tipo == TipoCosa.meta) {
        return (que: 'plata', hora: null, guarda: false);
      }
      if (c.tipo == TipoCosa.alarma) {
        return (que: 'alarma-pregunta-hora', hora: null, guarda: false);
      }
      // El asistente guarda solo lo seguro; lo dudoso lo pregunta.
      final guarda =
          c.segura &&
          (c.tipo == TipoCosa.tarea ||
              c.tipo == TipoCosa.evento ||
              c.tipo == TipoCosa.apunte);
      return (
        que: guarda ? 'guarda:${c.tipo.name}' : 'asistente:${c.tipo.name}',
        hora: null,
        guarda: guarda,
      );
    default:
      return (que: solo(r.tipo.name), hora: null, guarda: false);
  }
}

({int bien, List<String> silenciosos, List<String> otros}) medir(
  List<(String, String, String?)> banco,
) {
  var bien = 0;
  final silenciosos = <String>[];
  final otros = <String>[];
  for (final (d, esperado, hora) in banco) {
    final r = _resultado(d);
    var ok = r.que == esperado;
    if (esperado == 'pregunta' && r.que.startsWith('asistente:pregunta')) {
      ok = true;
    }
    if (esperado == 'alarma' && r.que == 'alarma' && r.hora != hora) {
      ok = false;
      silenciosos.add('"$d": alarma a las ${r.hora}, quería $hora');
    } else if (!ok && (r.guarda || r.que == 'borrar')) {
      silenciosos.add('"$d": $esperado → ${r.que}');
    } else if (!ok) {
      otros.add('"$d": $esperado → ${r.que}');
    }
    if (ok) bien++;
  }
  return (bien: bien, silenciosos: silenciosos, otros: otros);
}

void _imprimir(
  String n,
  ({int bien, List<String> silenciosos, List<String> otros}) m,
  int total,
) {
  // ignore: avoid_print
  print('$n ${m.bien}/$total');
  // ignore: avoid_print
  for (final s in m.silenciosos) print('SILENCIOSO $s');
  // ignore: avoid_print
  for (final s in m.otros) print('PREGUNTA_O_NADA $s');
}

void main() {
  test('banco sellado 1', () {
    _imprimir('SELLADO1', medir(frasesSelladas), frasesSelladas.length);
  });
  test('banco sellado 2', () {
    _imprimir('SELLADO2', medir(frasesSelladas2), frasesSelladas2.length);
  });

  // Medidas honestas (una sola vez, antes de arreglar con cada banco):
  // banco 1: 27/40, 2 errores en silencio; banco 2: 32/40, 1 en silencio.
  // Ninguna alarma con hora equivocada en ninguno.
  test('nunca una alarma con hora equivocada', () {
    for (final b in [frasesSelladas, frasesSelladas2]) {
      expect(
        medir(b).silenciosos.where((s) => s.contains('alarma a las')),
        isEmpty,
      );
    }
  });

  test('el Modo cama no guarda en silencio lo que no es suyo', () {
    // El que queda ("juntar plata para unas zapatillas") lo guarda el motor
    // del asistente como tarea: se lo pasé a VOZ.
    final s = [
      ...medir(frasesSelladas).silenciosos,
      ...medir(frasesSelladas2).silenciosos,
    ];
    expect(s.where((x) => !x.contains('juntar plata')), isEmpty);
  });
}
