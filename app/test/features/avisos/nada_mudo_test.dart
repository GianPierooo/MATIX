// "Nada con fecha queda mudo": lo de hoy sin hora (tarde, noche y cierre),
// el resumen de la mañana con nombres, la víspera de los eventos de día
// entero y lo que pasa al marcar algo como hecho. Todo en hora de Lima, con
// cruces de medianoche.
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/core/comandos/fechas_es.dart' show limaAInstante;
import 'package:matix/core/notificaciones/plan_avisos.dart';
import 'package:matix/core/notificaciones/preferencias_notif.dart';
import 'package:matix/features/avisos/application/sincronizador_avisos.dart';
import 'package:matix/features/eventos/domain/evento.dart';
import 'package:matix/features/eventos/domain/recurrencia.dart';

/// Instante de una hora de pared de Lima.
DateTime lima(int a, int m, int d, int h, [int min = 0]) =>
    limaAInstante(DateTime.utc(a, m, d, h, min));

/// Tarea de [dia] sin hora (vence a las 23:59 de Lima).
TareaAviso sinHora(String id, int d, {int m = 12, bool hecha = false}) =>
    TareaAviso(
      id: id,
      titulo: 'Tarea $id',
      venceEn: lima(2026, m, d, 23, 59),
      completada: hecha,
    );

OcurrenciaAviso diaEntero(
  String titulo,
  int d, {
  int m = 12,
  int a = 2026,
  bool variosDias = false,
  bool repetido = false,
}) => OcurrenciaAviso(
  eventoId: 'ev-$titulo',
  titulo: titulo,
  inicio: lima(a, m, d, 0),
  notifId: titulo.hashCode,
  todoElDia: true,
  variosDias: variosDias,
  repetido: repetido,
);

// Sin horas de silencio para ver las horas tal cual.
const prefs = PreferenciasNotif(silencio: false, antesEvento: 0);

List<SolicitudAviso> plan(
  DateTime ahora, {
  List<TareaAviso> tareas = const [],
  List<OcurrenciaAviso> eventos = const [],
  PreferenciasNotif p = prefs,
  Set<String>? avisadas,
  Set<String> ritualesPush = const {},
}) => planSincronizado(
  tareas: tareas,
  eventos: eventos,
  prefs: p,
  ahora: ahora,
  avisadasEnLaTarde: avisadas,
  ritualesPush: ritualesPush,
);

void main() {
  group('lo de hoy sin hora', () {
    test('creada en la mañana: un aviso a las 5 pm, ese mismo día', () {
      final ahora = lima(2026, 12, 26, 10);
      final r = plan(ahora, tareas: [sinHora('a', 26)]);
      final tarde = r.firstWhere((s) => s.id == idVencidas(0));
      expect(tarde.cuando, lima(2026, 12, 26, 17));
      expect(tarde.titulo, 'Para hoy te queda Tarea a');
      expect(tarde.canal, CanalNotif.recordatorios);
      // No hay aviso de la noche: ya va en el de la tarde.
      expect(r.where((s) => s.id == idNocheHoy), isEmpty);
    });

    test('antes salía recién al día siguiente como atrasada', () {
      // La de mañana sin hora no entra hoy; mañana a las 5 pm es "de hoy".
      final ahora = lima(2026, 12, 26, 10);
      final r = plan(ahora, tareas: [sinHora('b', 27)]);
      final hoy = r.where((s) => s.id == idVencidas(0)).toList();
      expect(hoy, isEmpty); // hoy 26 no hay nada pendiente
      final manana = r.firstWhere((s) => s.cuando == lima(2026, 12, 27, 17));
      expect(manana.titulo, 'Para hoy te queda Tarea b');
    });

    test('con atrasadas: UN solo aviso, no dos', () {
      final ahora = lima(2026, 12, 26, 10);
      final atrasada = TareaAviso(
        id: 'v',
        titulo: 'Vieja',
        venceEn: lima(2026, 12, 24, 9),
      );
      final r = plan(
        ahora,
        tareas: [sinHora('a', 26), sinHora('c', 26), atrasada],
      );
      final a17 = r.where((s) => s.cuando == lima(2026, 12, 26, 17)).toList();
      expect(a17, hasLength(1));
      expect(a17.single.canal, CanalNotif.vencidas);
      expect(a17.single.titulo, 'Te quedan 2 para hoy y 1 atrasada');
      expect(a17.single.cuerpo, 'Hoy: Tarea a y Tarea c. Atrasadas: Vieja.');
      expect(a17.single.lineas, contains('Atrasada: Vieja'));
    });

    test('con atrasadas apagadas, lo de hoy igual avisa', () {
      final ahora = lima(2026, 12, 26, 10);
      final r = plan(
        ahora,
        tareas: [sinHora('a', 26)],
        p: prefs.copyWith(vencidas: false),
      );
      expect(
        r.where((s) => s.id == idVencidas(0)).single.canal,
        CanalNotif.recordatorios,
      );
    });

    test(
      'creada después de las 5 pm: a las 8 pm, solo lo que no avisó la tarde',
      () {
        final ahora = lima(2026, 12, 26, 18);
        final r = plan(
          ahora,
          tareas: [sinHora('a', 26), sinHora('nueva', 26)],
          avisadas: {'a'},
        );
        final noche = r.singleWhere((s) => s.id == idNocheHoy);
        expect(noche.cuando, lima(2026, 12, 26, 20));
        expect(noche.titulo, 'Aún te queda Tarea nueva');
        expect(noche.politica, PoliticaSilencio.omitir);
      },
    );

    test('si la tarde no se supo (app cerrada), a las 8 pm van todas', () {
      final r = plan(
        lima(2026, 12, 26, 19),
        tareas: [sinHora('a', 26), sinHora('b', 26)],
      );
      expect(
        r.singleWhere((s) => s.id == idNocheHoy).titulo,
        'Aún te quedan 2 cosas de hoy',
      );
    });

    test('después de las 8 pm entra al cierre del día', () {
      final ahora = lima(2026, 12, 26, 21);
      final r = plan(ahora, tareas: [sinHora('tarde', 26)], avisadas: const {});
      expect(r.where((s) => s.id == idNocheHoy), isEmpty);
      final cierre = r.firstWhere((s) => s.id == idCierre(0));
      expect(cierre.cuando, lima(2026, 12, 26, 22));
      expect(
        cierre.cuerpo,
        startsWith('Te quedó Tarea tarde: pásala a mañana'),
      );
      // El cierre de mañana no la arrastra (mañana ya es atrasada).
      final c1 = r.firstWhere((s) => s.id == idCierre(1));
      expect(c1.cuerpo, startsWith('Anota tres cosas'));
    });

    test('si el cierre sigue por push del servidor, no se duplica', () {
      final r = plan(
        lima(2026, 12, 26, 21),
        tareas: [sinHora('a', 26)],
        ritualesPush: {'cierre'},
      );
      expect(r.where((s) => s.payload == 'cierre_dia'), isEmpty);
    });

    test('cruce de medianoche: a las 00:30 la de ayer ya es atrasada', () {
      final ahora = lima(2026, 12, 27, 0, 30);
      final r = plan(ahora, tareas: [sinHora('a', 26)]);
      final a17 = r.firstWhere((s) => s.cuando == lima(2026, 12, 27, 17));
      expect(a17.canal, CanalNotif.vencidas);
      expect(a17.titulo, 'Se te quedó una tarea atrás');
      expect(r.where((s) => s.id == idNocheHoy), isEmpty);
    });

    test('la de medianoche (00:00) del día también es "de hoy"', () {
      final t = TareaAviso(
        id: 'm',
        titulo: 'Medianoche',
        venceEn: lima(2026, 12, 26, 0),
      );
      expect(atrasadasA([t], lima(2026, 12, 26, 17)), isEmpty);
      expect(tareasSinHoraDelDia([t], DateTime.utc(2026, 12, 26)), [t]);
      // 23:59 de Lima es 04:59 UTC del día siguiente: cuenta para el 26.
      expect(
        tareasSinHoraDelDia([sinHora('x', 26)], DateTime.utc(2026, 12, 26)),
        hasLength(1),
      );
      expect(
        tareasSinHoraDelDia([sinHora('x', 26)], DateTime.utc(2026, 12, 27)),
        isEmpty,
      );
    });

    test('lo que va en la tarde se guarda solo antes de las 5 pm', () {
      final t = [sinHora('a', 26), sinHora('b', 27)];
      expect(avisadasEnLaTardeDeHoy(t, prefs, lima(2026, 12, 26, 16, 59)), {
        'a',
      });
      expect(avisadasEnLaTardeDeHoy(t, prefs, lima(2026, 12, 26, 17)), isNull);
    });

    test('recordatorios apagados: ni tarde de hoy ni noche', () {
      final r = plan(
        lima(2026, 12, 26, 18),
        tareas: [sinHora('a', 26)],
        p: prefs.copyWith(recordatorios: false),
      );
      expect(r.where((s) => s.id == idNocheHoy), isEmpty);
    });
  });

  group('resumen de la mañana con nombres', () {
    test('nombra hasta tres y luego "y 2 más"', () {
      final ahora = lima(2026, 12, 26, 6);
      final tareas = [
        for (final x in ['a', 'b', 'c', 'd']) sinHora(x, 26),
      ];
      final r = plan(
        ahora,
        tareas: tareas,
        eventos: [diaEntero('Cumpleaños de Ana', 26)],
      );
      final m = r.firstWhere((s) => s.payload == 'manana');
      expect(m.cuando, lima(2026, 12, 26, 7));
      expect(m.cuerpo, 'Hoy: Cumpleaños de Ana, Tarea a, Tarea b y 2 más.');
      expect(m.cuerpo, isNot(contains('1 tarea')));
    });

    test('una sola tarea se nombra, y el primer evento con hora va aparte', () {
      final ahora = lima(2026, 12, 26, 6);
      final clase = OcurrenciaAviso(
        eventoId: 'c',
        titulo: 'Clase',
        inicio: lima(2026, 12, 26, 9),
        notifId: 1,
      );
      final r = plan(ahora, tareas: [sinHora('a', 26)], eventos: [clase]);
      expect(
        r.firstWhere((s) => s.payload == 'manana').cuerpo,
        'Hoy: Tarea a. Lo primero: Clase a las 9:00 am.',
      );
    });

    test('los repetidos y los bloques largos no se nombran', () {
      final ahora = lima(2026, 12, 26, 6);
      final r = plan(
        ahora,
        eventos: [
          diaEntero('A DORMIR', 26, repetido: true),
          diaEntero('Vacaciones', 26, variosDias: true),
          diaEntero('DOMINGO descanso', 26),
        ],
      );
      expect(r.firstWhere((s) => s.payload == 'manana').cuerpo, kNadaAgendado);
    });

    test('el servidor manda el suyo: no se duplica', () {
      final r = plan(
        lima(2026, 12, 26, 6),
        tareas: [sinHora('a', 26)],
        ritualesPush: {'briefing'},
      );
      expect(r.where((s) => s.payload == 'manana'), isEmpty);
    });
  });

  group('víspera de los eventos de día entero', () {
    test('cumpleaños mañana: aviso hoy a las 7 pm', () {
      final r = plan(
        lima(2026, 12, 26, 10),
        eventos: [diaEntero('Cumpleaños de Ana', 27)],
      );
      final v = r.singleWhere((s) => s.titulo.startsWith('Mañana'));
      expect(v.titulo, 'Mañana: Cumpleaños de Ana');
      expect(v.cuando, lima(2026, 12, 26, 19));
      expect(v.payload, 'evento:ev-Cumpleaños de Ana');
      expect(v.politica, PoliticaSilencio.omitir);
    });

    test('cruce de año: el 1 de enero avisa el 31 a las 7 pm de Lima', () {
      final r = plan(
        lima(2026, 12, 31, 8),
        eventos: [diaEntero('Examen final', 1, m: 1, a: 2027)],
      );
      final v = r.singleWhere((s) => s.titulo.startsWith('Mañana'));
      expect(v.cuando, lima(2026, 12, 31, 19));
      expect(v.cuando, DateTime.utc(2027, 1, 1)); // 19:00 Lima = 00:00 UTC
    });

    test('dos el mismo día van en un solo aviso', () {
      final r = plan(
        lima(2026, 12, 26, 10),
        eventos: [
          diaEntero('Examen de cálculo', 27),
          diaEntero('Cita con el dentista', 27),
        ],
      );
      final v = r.where((s) => s.titulo.startsWith('Mañana')).toList();
      expect(v, hasLength(1));
      expect(v.single.titulo, 'Mañana tienes 2 cosas');
      expect(v.single.payload, 'calendario');
    });

    test('nada para repetidos, bloques largos ni descansos', () {
      final r = plan(
        lima(2026, 12, 26, 10),
        eventos: [
          diaEntero('Despertar', 27, repetido: true),
          diaEntero('Viaje a Cusco', 27, variosDias: true),
          diaEntero('Vacaciones', 27),
          diaEntero('DOMINGO descanso', 27),
        ],
      );
      expect(r.where((s) => s.titulo.startsWith('Mañana')), isEmpty);
    });

    test('si ya pasaron las 7 pm, no se programa para hoy', () {
      final r = plan(
        lima(2026, 12, 26, 19, 30),
        eventos: [diaEntero('Cumpleaños', 27)],
      );
      expect(r.where((s) => s.titulo.startsWith('Mañana')), isEmpty);
    });

    test('mientras duermes no suena ni se corre a la mañana', () {
      final v = plan(
        lima(2026, 12, 26, 10),
        eventos: [diaEntero('Cumpleaños', 27)],
      ).where((s) => s.titulo.startsWith('Mañana'));
      final sueno = [
        (inicio: lima(2026, 12, 26, 18, 30), fin: lima(2026, 12, 27, 6)),
      ];
      expect(
        materializar(v, prefs, lima(2026, 12, 26, 10), sueno: sueno),
        isEmpty,
      );
      // Y en horas de silencio, tampoco.
      const silencio = PreferenciasNotif(
        silencioDesdeHora: 18,
        silencioHastaHora: 7,
      );
      expect(materializar(v, silencio, lima(2026, 12, 26, 10)), isEmpty);
    });

    test('el aviso de la tarde en silencio se corre al final del silencio', () {
      final a = plan(
        lima(2026, 12, 26, 10),
        tareas: [sinHora('a', 26)],
      ).where((s) => s.id == idVencidas(0));
      const silencio = PreferenciasNotif(
        silencioDesdeHora: 16,
        silencioHastaHora: 18,
        silencioHastaMin: 0,
      );
      expect(
        materializar(a, silencio, lima(2026, 12, 26, 10)).single.cuando,
        lima(2026, 12, 26, 18),
      );
    });
  });

  group('eventos que llegan del calendario', () {
    final creado = DateTime.utc(2026, 12, 1);
    Evento ev(
      String id,
      String titulo,
      DateTime ini, {
      DateTime? fin,
      String? ext,
      ReglaRecurrencia? regla,
    }) => Evento(
      id: id,
      titulo: titulo,
      iniciaEn: ini,
      terminaEn: fin,
      todoElDia: true,
      externalId: ext,
      regla: regla,
      creadoEn: creado,
      actualizadoEn: creado,
    );

    test(
      'instancia suelta de Google, mismo título otro día y bloque de varios días',
      () {
        final ahora = lima(2026, 12, 26, 10);
        final occs = ocurrenciasAviso([
          ev('1', 'Cumple', lima(2026, 12, 28, 0)),
          ev('2', 'Gimnasio', lima(2026, 12, 28, 0), ext: 'abc_20261228'),
          ev('3', 'A DORMIR', lima(2026, 12, 27, 0)),
          ev('4', 'A DORMIR', lima(2026, 12, 28, 0)),
          ev('5', 'Viaje', lima(2026, 12, 29, 0), fin: lima(2026, 12, 31, 0)),
        ], ahora);
        final porId = {for (final o in occs) o.eventoId: o};
        expect(esDiaEspecial(porId['1']!), isTrue);
        expect(porId['2']!.repetido, isTrue);
        expect(porId['3']!.repetido, isTrue);
        expect(porId['5']!.variosDias, isTrue);
        expect(esDiaEspecial(porId['5']!), isFalse);
      },
    );

    test('las series siempre cuentan como repetidas', () {
      final ahora = lima(2026, 12, 26, 10);
      final occs = ocurrenciasAviso([
        ev(
          's',
          'Domingo',
          lima(2026, 12, 27, 0),
          regla: const ReglaRecurrencia(
            frecuencia: FrecuenciaRecurrencia.semanal,
            diasSemana: {7},
          ),
        ),
      ], ahora);
      expect(occs, isNotEmpty);
      expect(occs.every((o) => o.repetido), isTrue);
    });

    test('ida y vuelta por la foto guarda las marcas', () {
      final o = diaEntero('X', 27, variosDias: true, repetido: true);
      final j = OcurrenciaAviso.fromJson(o.toJson());
      expect((j.variosDias, j.repetido), (true, true));
    });
  });

  group('al completar, mover o borrar', () {
    test(
      'hecha desde la notificación: sale de la tarde, la noche y el cierre',
      () {
        final ahora = lima(2026, 12, 26, 10);
        final tareas = [sinHora('a', 26), sinHora('b', 26)];
        final antes = avisosDeTareas(
          tareas: tareas,
          prefs: prefs,
          ahora: ahora,
        );
        expect(
          antes.firstWhere((s) => s.id == idVencidas(0)).titulo,
          'Te quedan 2 cosas para hoy',
        );
        final despues = avisosDeTareas(
          tareas: conTareaHecha(tareas, 'a'),
          prefs: prefs,
          ahora: ahora,
        );
        expect(
          despues.firstWhere((s) => s.id == idVencidas(0)).titulo,
          'Para hoy te queda Tarea b',
        );
        expect(
          despues.firstWhere((s) => s.id == idCierre(0)).cuerpo,
          contains('Tarea b'),
        );
        expect(
          despues.firstWhere((s) => s.id == idCierre(0)).cuerpo,
          isNot(contains('Tarea a')),
        );
        // Todo lo que rehace vive en la familia que se reemplaza.
        expect(
          idsAvisosDeTareas().containsAll(despues.map((s) => s.id)),
          isTrue,
        );
      },
    );

    test('si se hacen todas, el aviso de la tarde desaparece', () {
      final ahora = lima(2026, 12, 26, 10);
      final r = avisosDeTareas(
        tareas: conTareaHecha([sinHora('a', 26)], 'a'),
        prefs: prefs,
        ahora: ahora,
      );
      expect(r.where((s) => s.id == idVencidas(0)), isEmpty);
    });

    test('movida a mañana (o a la papelera): ya no avisa hoy', () {
      final ahora = lima(2026, 12, 26, 10);
      final movida = sinHora('a', 27);
      final r = plan(ahora, tareas: [movida]);
      expect(r.where((s) => s.cuando == lima(2026, 12, 26, 17)), isEmpty);
      expect(
        r.firstWhere((s) => s.cuando == lima(2026, 12, 27, 17)).titulo,
        'Para hoy te queda Tarea a',
      );
      // En la papelera ya no llega en la lista: no queda nada.
      expect(
        plan(ahora).where((s) => s.cuando == lima(2026, 12, 26, 17)),
        isEmpty,
      );
    });

    test('iPhone: con el tope de 64 entra lo más cercano', () {
      final ahora = lima(2026, 12, 26, 10);
      final muchos = [
        for (var i = 0; i < 80; i++)
          SolicitudAviso(
            id: 1000 + i,
            canal: CanalNotif.recordatorios,
            titulo: 'R$i',
            cuerpo: 'c',
            cuando: ahora.add(Duration(hours: 80 - i, minutes: 30)),
          ),
        ...plan(
          ahora,
          tareas: [sinHora('a', 26)],
          eventos: [diaEntero('Cumple', 27)],
        ),
      ];
      final l = materializar(muchos, prefs, ahora, tope: kTopeIos);
      expect(l.length, lessThanOrEqualTo(kTopeIos));
      // La tarde de hoy y la víspera de mañana, que son lo más cercano, entran.
      expect(l.any((s) => s.id == idVencidas(0)), isTrue);
      expect(l.any((s) => s.titulo == 'Mañana: Cumple'), isTrue);
      // Lo más lejano queda fuera.
      expect(l.any((s) => s.id == 1000), isFalse);
    });
  });

  test('textos sin markdown, emojis ni voseo', () {
    final ahora = lima(2026, 12, 26, 10);
    final r = [
      ...plan(
        ahora,
        tareas: [
          sinHora('a', 26),
          sinHora('b', 26),
          TareaAviso(id: 'v', titulo: 'V', venceEn: lima(2026, 12, 20, 9)),
        ],
        eventos: [diaEntero('Cumple', 27), diaEntero('Examen', 27)],
      ),
      ...plan(lima(2026, 12, 26, 18), tareas: [sinHora('a', 26)]),
    ];
    for (final s in r) {
      for (final t in [s.titulo, s.cuerpo, ...?s.lineas]) {
        expect(RegExp(r'[*#_`]').hasMatch(t), isFalse, reason: t);
        expect(
          RegExp(
            r'[\u{1F300}-\u{1FAFF}\u{2600}-\u{27BF}]',
            unicode: true,
          ).hasMatch(t),
          isFalse,
          reason: t,
        );
        expect(
          RegExp(r'\b(tenés|querés|podés|hacé|vos)\b').hasMatch(t),
          isFalse,
          reason: t,
        );
      }
    }
  });
}
