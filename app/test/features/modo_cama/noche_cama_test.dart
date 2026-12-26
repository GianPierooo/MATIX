import 'package:flutter/foundation.dart' show TargetPlatform;
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/asistente/entender/entender.dart';
import 'package:matix/features/matix/data/dictado_nativo_service.dart';
import 'package:matix/features/modo_cama/application/conversacion_cama.dart';
import 'package:matix/features/modo_cama/application/puertos_cama.dart';
import 'package:matix/features/modo_cama/domain/ruta_cama.dart' show colaSigo;
import 'package:matix/features/modo_cama/domain/sueno_cama.dart';

import 'fakes_cama.dart';

/// 11:10 pm del 26 en Lima.
final _ahora = DateTime.utc(2026, 12, 27, 4, 10);

class Noche {
  Noche(
    List<Object> cola, {
    this.respuesta = 'Listo.',
    this.sueno = const SuenoCama(),
    this.falla = false,
  }) {
    voz = FakeVoz();
    oido = FakeOido(voz, cola);
  }

  late final FakeVoz voz;
  late final FakeOido oido;
  final String respuesta;
  final SuenoCama sueno;
  final bool falla;
  final preguntas = <String>[];
  final guardadas = <Cosa>[];
  final vibras = <Vibra>[];
  int deshechas = 0;
  final borradas = <String>[];
  int dormir = 0;
  int ambiente = 0;

  late final c = ConversacionCama(
    PuertosCama(
      oido: oido,
      voz: voz,
      preguntar: (d) async {
        preguntas.add(d);
        return RespuestaCama(respuesta);
      },
      meVoyADormir: () async => dormir++,
      guardarCierre: (_, _) async {},
      anotar: (_) async {},
      recordar: (c) async {
        if (falla) throw Exception('sin red');
        guardadas.add(c);
        return RecordadoCama(
          '${c.titulo}, mañana',
          deshacer: () async {
            deshechas++;
            borradas.add(c.titulo);
          },
        );
      },
      sueno: () async => sueno,
      vibrar: vibras.add,
      bajarAmbiente: () async => ambiente++,
      reloj: () => _ahora,
    ),
    respiro: Duration.zero,
  );
}

void main() {
  group('nunca mudo', () {
    for (final (o, aviso) in [
      (const OidoSinPermiso(), kSinPermiso),
      (const OidoSinReconocedor(), kSinReconocedor),
      (const OidoOcupado(), kOcupado),
      (const OidoError(), kErrorVoz),
    ]) {
      test(
        '${o.runtimeType}: lo dice una vez y luego solo en pantalla',
        () async {
          final n = Noche([o, o]);
          await n.c.tocar();
          expect(n.voz.dichos, [aviso]);
          expect(n.c.estado.value.matix, aviso);
          await n.c.tocar();
          // La segunda vez no lo repite en voz, pero sigue en pantalla.
          expect(n.voz.dichos, [aviso]);
          expect(n.c.estado.value.matix, aviso);
          expect(n.c.estado.value.fase, FaseCama.reposo);
        },
      );
    }

    test('el dictado dice por qué no oyó nada', () {
      expect(oidoPorFin(FinDictado.sinPermiso), isA<OidoSinPermiso>());
      expect(oidoPorFin(FinDictado.sinInternet), isA<OidoSinReconocedor>());
      expect(oidoPorFin(FinDictado.sinReconocedor), isA<OidoSinReconocedor>());
      expect(oidoPorFin(FinDictado.interrumpido), isA<OidoOcupado>());
      final nada = oidoPorFin(null);
      expect(nada, isA<OidoTexto>());
      expect((nada as OidoTexto).texto, '');
    });
  });

  test('vibra al abrir y al cerrar el micrófono', () async {
    final n = Noche([const OidoTexto('gracias')]);
    await n.c.tocar();
    expect(n.vibras, [Vibra.escucha, Vibra.deja]);
  });

  group('charla de noche', () {
    test('respuesta larga: lo primero y "¿sigo?"; "sí" sigue', () async {
      final largo =
          'Mañana tienes 4 cosas:\nClase de prueba a las 9 am\n'
          'Almuerzo con Ana a la 1 pm\nPagar la luz antes de las 6 pm sin '
          'falta porque vence\nGimnasio a las 7 pm con la rutina de piernas '
          'completa y estiramiento';
      final n = Noche([
        const OidoTexto('qué tengo mañana'),
        const OidoTexto('sí'),
      ], respuesta: largo);
      await n.c.tocar();
      expect(n.voz.dichos.first, startsWith('Mañana tienes 4 cosas:'));
      expect(n.voz.dichos.first, contains('¿Sigo?'));
      expect(n.voz.dichos[1], isNot(contains('Mañana tienes')));
      expect(n.preguntas, ['qué tengo mañana']);
    });

    test('"repite", "más bajo", "más despacio" y "para"', () async {
      final n = Noche([
        const OidoTexto('qué tengo mañana'),
        const OidoTexto('repite'),
        const OidoTexto('más bajo'),
        const OidoTexto('más despacio'),
        const OidoTexto('para'),
      ], respuesta: 'Clase a las 9.');
      await n.c.tocar();
      expect(n.voz.dichos, [
        'Clase a las 9.',
        'Clase a las 9.',
        'Así, más bajito.',
        'Así, más despacio.',
      ]);
      expect(n.voz.ajustes, ['bajo', 'despacio']);
      expect(n.preguntas, ['qué tengo mañana']);
      expect(n.c.estado.value.fase, FaseCama.reposo);
    });

    test('un toque mientras habla lo corta', () async {
      final n = Noche([const OidoTexto('qué tengo mañana')]);
      final f = n.c.tocar();
      await n.c.tocar();
      await f;
      expect(n.voz.detenida, greaterThan(0));
      expect(n.c.estado.value.fase, FaseCama.reposo);
    });
  });

  group('recordar a oscuras', () {
    test('"acuérdame de ..." queda guardado y se puede borrar', () async {
      final n = Noche([
        const OidoTexto('acuérdame de comprar pan'),
        const OidoTexto('bórralo'),
      ]);
      await n.c.tocar();
      expect(n.guardadas, hasLength(1));
      expect(n.preguntas, isEmpty);
      expect(n.voz.dichos.first, startsWith('Anotado: '));
      expect(n.voz.dichos.first, endsWith('Si no era, di borra.'));
      expect(n.deshechas, 1);
      expect(n.voz.dichos.last, 'Listo, lo borré.');
    });

    test(
      'borra quita lo último dictado aunque haya otra pregunta en medio',
      () async {
        final n = Noche([
          const OidoTexto('acuérdame de comprar pan'),
          const OidoTexto('qué tengo mañana'),
          const OidoTexto('borra'),
        ]);
        await n.c.tocar();
        expect(n.borradas, ['Comprar pan']);
      },
    );

    test('con dos dictados, borra solo quita el último', () async {
      final n = Noche([
        const OidoTexto('acuérdame de comprar pan'),
        const OidoTexto('acuérdame de llamar a Ana'),
        const OidoTexto('borra'),
        const OidoTexto('borra'),
      ]);
      await n.c.tocar();
      expect(n.borradas, hasLength(1));
      expect(n.borradas.single, isNot(contains('pan')));
      expect(n.borradas.single, contains('Ana'));
      expect(n.deshechas, 1);
    });

    test('"no" a otra cosa no borra lo dictado', () async {
      final largo =
          'Mañana tienes 4 cosas:\nClase de prueba a las 9 am\n'
          'Almuerzo con Ana a la 1 pm\nPagar la luz antes de las 6 pm sin '
          'falta porque vence\nGimnasio a las 7 pm con la rutina de piernas '
          'completa y estiramiento';
      final n = Noche([
        const OidoTexto('acuérdame de comprar pan'),
        const OidoTexto('qué tengo mañana'),
        const OidoTexto('no'),
      ], respuesta: largo);
      await n.c.tocar();
      expect(n.deshechas, 0);
      expect(n.voz.dichos.last, 'Va.');
    });

    test('borra en otra charla no toca lo de la anterior', () async {
      final n = Noche([
        const OidoTexto('acuérdame de comprar pan'),
        const OidoTexto(''),
        const OidoTexto('borra'),
      ]);
      await n.c.tocar();
      await n.c.tocar();
      expect(n.deshechas, 0);
      expect(n.preguntas, isEmpty);
      expect(n.voz.dichos.last, startsWith('Aquí solo borro lo último'));
    });

    test('borrar otra cosa nunca va al asistente ni deshace', () async {
      for (final f in [
        'borra la tarea del gym',
        'elimina mis tareas',
        'cancela la alarma',
        'borra',
      ]) {
        final n = Noche([OidoTexto(f)]);
        await n.c.tocar();
        expect(n.preguntas, isEmpty, reason: f);
        expect(n.deshechas, 0, reason: f);
      }
    });

    test('si se calla, queda guardado', () async {
      final n = Noche([const OidoTexto('recuérdame llamar a mi mamá mañana')]);
      await n.c.tocar();
      expect(n.guardadas, hasLength(1));
      expect(n.deshechas, 0);
    });

    test('si no se pudo guardar, lo dice', () async {
      final n = Noche([
        const OidoTexto('acuérdame de comprar pan'),
      ], falla: true);
      await n.c.tocar();
      expect(n.voz.dichos.single, startsWith('No pude guardarlo'));
    });

    test('plata va al asistente, con su tarjeta y su sí', () async {
      final n = Noche([
        const OidoTexto('acuérdame que gasté 20 soles en taxi'),
      ]);
      await n.c.tocar();
      expect(n.guardadas, isEmpty);
      expect(n.preguntas, hasLength(1));
    });
  });

  group('coherente con su sueño', () {
    test('pasada su hora: ofrece dormir una vez y no alarga', () async {
      final n = Noche(
        [
          const OidoTexto('qué tengo mañana'),
          const OidoTexto('y el jueves'),
          const OidoTexto('y el viernes'),
        ],
        respuesta: 'Clase a las 9.',
        sueno: SuenoCama(horaDormir: _ahora.subtract(const Duration(hours: 1))),
      );
      await n.c.tocar();
      expect(n.voz.dichos.first, 'Clase a las 9. $kYaEsHora');
      // Tras ofrecerlo responde, pero ya no abre el micrófono otra vez.
      expect(n.preguntas, ['qué tengo mañana', 'y el jueves']);
      expect(n.voz.dichos.last, 'Clase a las 9.');
    });

    test('antes de su hora la charla sigue normal', () async {
      final n = Noche(
        [const OidoTexto('qué tengo mañana'), const OidoTexto('y el jueves')],
        respuesta: 'Clase a las 9.',
        sueno: SuenoCama(horaDormir: _ahora.add(const Duration(hours: 1))),
      );
      await n.c.tocar();
      expect(n.voz.dichos, ['Clase a las 9.', 'Clase a las 9.']);
    });

    test(
      'buenas noches: registra, baja el ambiente, dice la alarma y oscurece',
      () async {
        final n = Noche([
          const OidoTexto('buenas noches'),
        ], sueno: SuenoCama(alarma: DateTime.utc(2026, 12, 27, 11)));
        await n.c.tocar();
        expect(n.dormir, 1);
        expect(n.ambiente, 1);
        expect(
          n.voz.dichos.single,
          'Anotado. Tu alarma suena a las 6 am. Que descanses.',
        );
        expect(n.c.estado.value.oscuro, isTrue);
      },
    );

    test('"¿tengo alarma?" lo contesta el Modo cama', () async {
      final n = Noche([const OidoTexto('tengo alarma para mañana')]);
      await n.c.tocar();
      expect(n.preguntas, isEmpty);
      expect(n.voz.dichos.first, startsWith('Mañana no tienes alarma puesta.'));
    });

    test('la alarma de mañana: solo la que suena dentro de 20 h', () {
      final a = DateTime.utc(2026, 12, 27, 11);
      expect(alarmaDeManana([a], _ahora), a);
      expect(alarmaDeManana([DateTime.utc(2026, 12, 28, 11)], _ahora), isNull);
    });

    test('"me despierto a las 7" pone la alarma y repite día y hora', () async {
      final n = Noche([const OidoTexto('me despierto a las 7')]);
      await n.c.tocar();
      expect(n.preguntas, isEmpty);
      expect(n.guardadas.single.tipo, TipoCosa.alarma);
      expect(n.guardadas.single.inicio!.hour, 7);
      expect(
        n.voz.dichos.first,
        contains('mañana domingo a las 7 de la mañana'),
      );
      expect(n.voz.dichos.first, endsWith('Si no era esa hora, di borra.'));
    });

    test('alarma: la hora se dice con su parte del día', () async {
      final n = Noche([const OidoTexto('despiértame a las seis y media')]);
      await n.c.tocar();
      expect(
        n.voz.dichos.first,
        contains('mañana domingo a las 6 y 30 de la mañana'),
      );
    });

    test('alarma sin hora: el asistente la pregunta', () async {
      final n = Noche([const OidoTexto('ponme una alarma')]);
      await n.c.tocar();
      expect(n.guardadas, isEmpty);
      expect(n.preguntas, hasLength(1));
    });

    test('día y parte del día de una alarma', () {
      final a = DateTime(2026, 12, 26, 23, 10);
      expect(
        cuandoAlarma(DateTime(2026, 12, 27, 5, 40), a),
        'mañana domingo a las 5 y 40 de la mañana',
      );
      expect(
        cuandoAlarma(DateTime(2026, 12, 27, 1), a),
        'mañana domingo a la 1 de la madrugada',
      );
      expect(
        cuandoAlarma(DateTime(2026, 12, 26, 23, 30), a),
        'hoy a las 11 y 30 de la noche',
      );
      expect(
        cuandoAlarma(DateTime(2026, 12, 29, 12), a),
        'el martes a las 12 del mediodía',
      );
    });
  });

  test('el aviso sin internet según el teléfono, corto', () {
    final a = avisoSinReconocedor(TargetPlatform.android);
    final i = avisoSinReconocedor(TargetPlatform.iOS);
    expect(a, contains('Dictado de Google'));
    expect(i, isNot(contains('Google')));
    expect(a.length, lessThan(70));
    expect(i.length, lessThan(70));
  });

  test('"¿sigo?" con cosas, no partes', () {
    expect(colaSigo(1), ' Y una cosa más. ¿Sigo?');
    expect(colaSigo(3), ' Y 3 cosas más. ¿Sigo?');
  });
}
