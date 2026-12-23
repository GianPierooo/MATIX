import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/eventos/domain/evento.dart';
import 'package:matix/features/sueno/domain/horario_sueno.dart';
import 'package:matix/features/sueno/domain/registro_sueno.dart';
import 'package:matix/features/tareas/domain/tarea.dart';
import 'package:matix/features/widgets_inicio/domain/cola_widgets.dart';
import 'package:matix/features/widgets_inicio/domain/foto_widgets.dart';
import 'package:matix/features/widgets_inicio/domain/widget_hoy.dart';

// Lima = UTC-5. 23-dic-2026 (miércoles) a las 15:00 de Lima = 20:00 UTC.
DateTime lima(int d, int h, [int m = 0]) => DateTime.utc(2026, 12, d, h + 5, m);
final ahora = lima(23, 15);

Tarea t(String id, DateTime? vence, {bool hecha = false}) {
  final base = DateTime.utc(2026, 1, 1);
  return Tarea(
    id: id,
    titulo: id,
    venceEn: vence,
    completada: hecha,
    creadaEn: base,
    actualizadaEn: base,
  );
}

Evento ev(String id, DateTime ini, DateTime? fin) {
  final base = DateTime.utc(2026, 1, 1);
  return Evento(
    id: id,
    titulo: id,
    iniciaEn: ini,
    terminaEn: fin,
    creadoEn: base,
    actualizadoEn: base,
  );
}

void main() {
  group('Siguiente', () {
    test('lo de ahora primero, luego por hora y al final lo sin hora', () {
      final d = construirDatosWidgetHoy(
        tareas: [
          t('sin hora', lima(23, 23, 59)),
          t('a las 18', lima(23, 18)),
          t('atrasada', lima(22, 9)),
        ],
        eventosHoy: [ev('clase', lima(23, 14), lima(23, 16))],
        ahora: ahora,
      );
      expect(d.siguientes.map((x) => x.item.titulo), [
        'clase',
        'a las 18',
        'sin hora',
      ]);
      final clase = d.siguientes.first;
      expect(clase.inicio, lima(23, 14));
      expect(clase.fin, lima(23, 16));
      expect(d.siguientes.last.inicio, isNull);
      final j = d.siguientes[1].toJson();
      expect(j['p'], 'tarea:a las 18');
      expect(j['i'], lima(23, 18).millisecondsSinceEpoch);
      expect(j['f'], 0);
    });
  });

  group('cola: dormido', () {
    test('ida y vuelta del arg', () {
      final en = lima(22, 23, 40);
      final a = argDormido(DateTime.utc(2026, 12, 22), en);
      expect(a, '2026-12-22|${en.millisecondsSinceEpoch}');
      final x = leerArgDormido(a)!;
      expect(x.noche, DateTime.utc(2026, 12, 22));
      expect(x.en, en);
    });

    test('arg mal formado', () {
      expect(leerArgDormido(''), isNull);
      expect(leerArgDormido('2026-12-22'), isNull);
      expect(leerArgDormido('x|1'), isNull);
    });

    test('las acciones nuevas se leen de la cola', () {
      final l = leerCola(
        '[{"id":"1","t":"posponer","a":"x","en":1},'
        '{"id":"2","t":"descompletar","a":"x","en":2},'
        '{"id":"3","t":"dormido","a":"2026-12-22|5","en":3}]',
      );
      expect(l.map((a) => a.tipo), [
        TipoAccionWidget.posponer,
        TipoAccionWidget.descompletar,
        TipoAccionWidget.dormido,
      ]);
    });
  });

  group('fotoDormido', () {
    final h = HorarioSueno({});
    // Lo normal de Gian: tocó "Ya estoy despierto" sin "Me voy a dormir".
    final sinAcostar = NocheSueno(
      noche: DateTime.utc(2026, 12, 22),
      despertado: lima(23, 7),
    );

    test(
      'sin hora de acostarse: opciones de Sueño, se guarda con completar_dormir',
      () {
        final f = fotoDormido(
          noches: [sinAcostar],
          ahora: lima(23, 9),
          horario: h,
        );
        expect(f['dormido_preg'], '1');
        expect(f['dormido_tipo'], 'completar_dormir');
        expect(f['dormido_est'], '0');
        expect(f['dormido_n'], '1');
        // Tu horario: martes 22:00.
        expect(f['dormido_hora_0'], horaAmPm(minutoLima(lima(22, 22))));
        final x = leerArgDormido(f['dormido_arg_0']!)!;
        expect(x.noche, DateTime.utc(2026, 12, 22));
        expect(x.en, lima(22, 22));
      },
    );

    test('con 3 noches con hora suma lo de costumbre', () {
      final previas = [
        for (final d in [17, 18, 19])
          NocheSueno(
            noche: DateTime.utc(2026, 12, d),
            acostado: lima(d, 23, 30),
            despertado: lima(d + 1, 7),
          ),
      ];
      final f = fotoDormido(
        noches: [...previas, sinAcostar],
        ahora: lima(23, 9),
        horario: h,
      );
      expect(f['dormido_n'], '2');
      expect(f['dormido_hora_1'], horaAmPm(minutoLima(lima(22, 23, 30))));
    });

    test('omitida, de otra noche o fuera de la ventana: no pregunta', () {
      expect(
        fotoDormido(
          noches: [sinAcostar],
          ahora: lima(23, 9),
          horario: h,
          omitidas: {'2026-12-22'},
        )['dormido_preg'],
        '0',
      );
      expect(
        fotoDormido(
          noches: [sinAcostar],
          ahora: lima(24, 9),
          horario: h,
        )['dormido_preg'],
        '0',
      );
      expect(
        fotoDormido(
          noches: [sinAcostar],
          ahora: lima(23, 21, 1),
          horario: h,
        )['dormido_preg'],
        '0',
      );
      expect(
        fotoDormido(noches: const [], ahora: ahora, horario: h)['dormido_preg'],
        '0',
      );
    });

    final noche = NocheSueno(
      noche: DateTime.utc(2026, 12, 22),
      acostado: lima(22, 23),
      despertado: lima(23, 7),
    );

    test('con acostado y una estimada por confirmar: la estimada primero', () {
      final n = noche.copyWith(dormidoEn: lima(22, 23, 50));
      final f = fotoDormido(noches: [n], ahora: lima(23, 9), horario: h);
      expect(f['dormido_tipo'], 'dormido');
      expect(f['dormido_est'], '1');
      expect(f['dormido_hora_0'], horaAmPm(minutoLima(lima(22, 23, 50))));
      expect(f['dormido_n'], '4');
      expect(leerArgDormido(f['dormido_arg_1']!)!.en, lima(22, 23));
    });

    test('con acostado sin estimada, confirmada o de Salud: no pregunta', () {
      expect(
        fotoDormido(
          noches: [noche],
          ahora: lima(23, 9),
          horario: h,
        )['dormido_preg'],
        '0',
      );
      final conf = noche.copyWith(
        dormidoEn: lima(22, 23, 20),
        dormidoConfirmado: true,
      );
      expect(
        fotoDormido(
          noches: [conf],
          ahora: lima(23, 9),
          horario: h,
        )['dormido_preg'],
        '0',
      );
      final salud = NocheSueno(
        noche: noche.noche,
        despertado: noche.despertado,
        fuente: FuenteSueno.salud,
      );
      expect(
        fotoDormido(
          noches: [salud],
          ahora: lima(23, 9),
          horario: h,
        )['dormido_preg'],
        '0',
      );
    });

    test('completar_dormir se lee de la cola', () {
      final l = leerCola(
        '[{"id":"1","t":"completar_dormir","a":"2026-12-22|5","en":1}]',
      );
      expect(l.single.tipo, TipoAccionWidget.completarDormir);
    });
  });

  group('fotoCalendario', () {
    Map<String, dynamic> cal(Foto f) =>
        jsonDecode(f['cal_json']!) as Map<String, dynamic>;

    test('cuadrícula de 6 semanas desde el lunes del primer día del mes', () {
      // 1-dic-2026 es martes: la cuadrícula empieza el lunes 30-nov.
      expect(inicioCuadricula(ahora), DateTime.utc(2026, 11, 30));
      final c = cal(
        fotoCalendario(tareas: const [], eventosPorDia: const {}, ahora: ahora),
      );
      expect(c['ini'], '2026-11-30');
      expect(c['hoy'], '2026-12-23');
      expect(c['mes'], 'Diciembre 2026');
      expect((c['d'] as List).length, 42);
    });

    test('puntos por día y urgentes: atrasadas, hoy y próximos', () {
      final f = fotoCalendario(
        tareas: [
          t('vieja', lima(21, 10)),
          t('hoy', lima(23, 18)),
          t('jueves', lima(24, 9)),
          t('lejos', lima(30, 9)),
          t('hecha', lima(23, 10), hecha: true),
        ],
        eventosPorDia: {
          DateTime.utc(2026, 12, 23): [ev('clase', lima(23, 14), lima(23, 16))],
        },
        ahora: ahora,
      );
      final c = cal(f);
      final dias = c['d'] as List;
      // 23-dic es el índice 23 (desde el 30-nov).
      final hoy = dias[23] as Map<String, dynamic>;
      expect(hoy['n'], 1);
      expect(hoy['e'], 1);
      expect((hoy['it'] as List).map((x) => x['t']), ['clase', 'hoy']);
      final d21 = dias[21] as Map<String, dynamic>;
      expect(d21['v'], 1);
      final u = (c['u'] as List).cast<Map<String, dynamic>>();
      expect(u.map((x) => x['t']), ['vieja', 'hoy', 'jueves']);
      expect(u.map((x) => x['k']), ['v', 'h', 'p']);
      expect(u.first['s'], 'Atrasada · lun 21');
      expect(u[1]['s'], 'Hoy 18:00');
      expect(u[2]['s'], 'Mañana 09:00');
      expect(f['manana_txt'], 'Mañana: 09:00 jueves');
    });
  });
}
