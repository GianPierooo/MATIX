// La semana simulada de Gian (datos inventados): lo que no debe pasar.
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/core/comandos/fechas_es.dart';
import 'package:matix/core/notificaciones/plan_avisos.dart';

import 'semana_simulada.dart';

int _min(DateTime t) {
  final p = ahoraLima(t);
  return p.hour * 60 + p.minute;
}

void main() {
  final semana = semanaCompleta();

  test('mientras duerme (10 pm a 6 am) solo suena Sueño', () {
    final dentro = [
      for (final d in semana)
        if (d.s.canal != CanalNotif.sueno &&
            (_min(d.cuando) >= 22 * 60 || _min(d.cuando) < 6 * 60))
          lineaTexto(d),
    ];
    expect(dentro, isEmpty);
  });

  test(
    'el cierre del día va dentro de "En una hora a dormir", nunca a las 6 am',
    () {
      final cierres = [
        for (final d in semana)
          if (d.s.payload == kPayloadCierre) d,
      ];
      expect(cierres, hasLength(7));
      for (final c in cierres) {
        expect(_min(c.cuando), 21 * 60, reason: lineaTexto(c));
        expect(c.s.titulo, 'En una hora a dormir: cierra el día');
      }
      // La noche tiene 2 avisos, no 3.
      for (var i = 0; i < 7; i++) {
        final noche = lineaDelDia(
          i,
          semana,
        ).where((d) => _min(d.cuando) >= 21 * 60).toList();
        expect(noche, hasLength(2), reason: kDias[i]);
      }
    },
  );

  test('una tarea que caía de noche sale al despertar con texto de ahora', () {
    final banco = semana.singleWhere((d) => d.s.titulo == 'Llamar al banco');
    expect(_min(banco.cuando), 6 * 60);
    expect(
      banco.s.cuerpo,
      'La pusiste para las 11:00 pm y no te quise despertar.',
    );
  });

  test('el resumen no cuenta A DORMIR como lo primero del día', () {
    for (final d in semana) {
      if (d.s.payload != 'manana') continue;
      expect(d.s.cuerpo, isNot(contains('DORMIR')), reason: lineaTexto(d));
    }
  });

  test('tarea sin hora: "Es para hoy", no "11:59 pm"', () {
    final t = TareaAviso(
      id: 'x',
      titulo: 'Comprar pilas',
      venceEn: lima(diaN(0), 23, 59),
    );
    expect(cuerpoRecordatorioTarea(t, lima(diaN(0), 10)), 'Es para hoy.');
    expect(cuerpoRecordatorioTarea(t, lima(diaN(-1), 10)), 'Es para mañana.');
    expect(
      cuerpoRecordatorioTarea(t, lima(diaN(-3), 10)),
      'Es para dentro de 3 días.',
    );
  });
}
