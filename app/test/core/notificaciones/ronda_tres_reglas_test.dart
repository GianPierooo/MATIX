// Ronda 3 de avisos: la noche en 2, la oficina, ningún choque, máximo 6 que
// suenan, el agua, las pasadas espaciadas y lo aprendido. Datos inventados.
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/core/aprender/memoria.dart';
import 'package:matix/core/notificaciones/memoria_avisos.dart';
import 'package:matix/core/notificaciones/plan_avisos.dart';
import 'package:matix/features/avisos/domain/aprender_avisos.dart';
import 'package:matix/features/avisos/domain/racha_vencidas.dart';

import '../../features/avisos/semana_simulada.dart';

SolicitudAviso av(
  int id,
  DateTime cuando, {
  String titulo = 'Aviso',
  CanalNotif canal = CanalNotif.metas,
  NivelAviso nivel = NivelAviso.normal,
  String? clave,
  String? payload,
  bool prioridad = false,
}) => SolicitudAviso(
  id: id,
  canal: canal,
  titulo: titulo,
  cuerpo: 'Cuerpo.',
  cuando: cuando,
  nivel: nivel,
  clave: clave,
  payload: payload,
  prioridad: prioridad,
);

void main() {
  final mar = diaN(1); // martes, oficina 9 a 1

  group('noche en 2 avisos', () {
    final rutina = av(
      1,
      lima(mar, 21),
      titulo: 'En una hora a dormir',
      canal: CanalNotif.sueno,
    );
    final cama = av(
      2,
      lima(mar, 21, 45),
      titulo: 'Hora de ir a la cama',
      canal: CanalNotif.sueno,
    );
    final cierre = av(
      3,
      lima(mar, 21, 30),
      titulo: '¿Cerramos el día?',
      canal: CanalNotif.resumen,
      payload: kPayloadCierre,
    );

    test('el cierre va dentro de "En una hora a dormir"', () {
      final l = fundirNoche([rutina, cierre, cama]);
      expect(l, hasLength(2));
      expect(l.first.titulo, 'En una hora a dormir: cierra el día');
      expect(l.first.payload, kPayloadCierre);
      expect(l.first.id, rutina.id);
    });

    test('si ya cerraste el día, la primera entra callada', () {
      final l = fundirNoche([rutina, cama], cerradoHasta: lima(diaN(2), 0));
      expect(l.first.callado, isTrue);
      expect(l.last.callado, isFalse);
    });

    test('si ya tocaste Me voy a dormir (sin rutina), el cierre no suena', () {
      final otra = av(
        9,
        lima(diaN(2), 21),
        titulo: 'En una hora a dormir',
        canal: CanalNotif.sueno,
      );
      // La noche del martes ya no tiene rutina (ya te fuiste a dormir): su
      // cierre no suena. La del miércoles sigue con su rutina.
      final l = fundirNoche([cierre, otra]);
      expect(l.where((s) => s.payload == kPayloadCierre), isEmpty);
      expect(l.single.id, otra.id);
    });
  });

  group('oficina', () {
    final oficina = [
      (inicio: lima(mar, 9), fin: lima(mar, 13), estricto: false),
    ];
    final sueno = [(inicio: lima(diaN(0), 22), fin: lima(mar, 6))];

    test('el pago Urgente de las 9 sale antes de salir de casa', () {
      final pago = av(
        5,
        lima(mar, 9),
        canal: CanalNotif.pagos,
        nivel: NivelAviso.urgente,
      );
      final l = esperarOcupado(
        [pago],
        oficina,
        sueno: sueno,
        ahora: lima(mar, 6, 30),
      );
      expect(l.single.cuando, lima(mar, 8));
    });

    test('si ya es tarde para avisar antes, va al terminar el bloque', () {
      final pago = av(
        5,
        lima(mar, 9),
        canal: CanalNotif.pagos,
        nivel: NivelAviso.urgente,
      );
      final l = esperarOcupado(
        [pago],
        oficina,
        sueno: sueno,
        ahora: lima(mar, 8, 30),
      );
      expect(l.single.cuando, lima(mar, 13));
    });

    test('lo Normal espera a la 1 pm; lo Urgente que no es pago se queda', () {
      final l = esperarOcupado(
        [
          av(6, lima(mar, 10)),
          av(7, lima(mar, 10), nivel: NivelAviso.urgente, titulo: 'U'),
        ],
        oficina,
        ahora: lima(mar, 7),
      );
      expect(l.firstWhere((s) => s.id == 6).cuando, lima(mar, 13));
      expect(l.firstWhere((s) => s.id == 7).cuando, lima(mar, 10));
    });

    test('en la iglesia (estricta) lo tuyo entra callado', () {
      final dom = diaN(6);
      final l = esperarOcupado(
        [
          av(
            8,
            lima(dom, 17),
            canal: CanalNotif.recordatorios,
            nivel: NivelAviso.importante,
            payload: 'tarea:x',
          ),
        ],
        [(inicio: lima(dom, 16), fin: lima(dom, 18), estricto: true)],
        ahora: lima(dom, 7),
      );
      expect(l.single.callado, isTrue);
    });

    test('el desayuno sigue a la hora en que te levantas', () {
      final l = desayunoAlDespertar(
        [av(9, lima(mar, 8, 30), clave: kClaveDesayuno)],
        sueno,
        ahora: lima(diaN(0), 23),
      );
      expect(l.single.cuando, lima(mar, 6, 45));
    });
  });

  test('dos a la vez: suena uno, el otro entra callado; lo Urgente suena', () {
    final t = lima(mar, 15);
    final l = noChocar([
      av(1, t),
      av(2, t.add(const Duration(minutes: 5)), nivel: NivelAviso.importante),
      av(3, t, nivel: NivelAviso.urgente),
      av(4, t, nivel: NivelAviso.urgente),
    ]);
    final suenan = l.where((s) => !s.callado).map((s) => s.id).toSet();
    expect(suenan, {3, 4});
  });

  test('máximo 6 automáticos suenan al día; lo tuyo no cuenta', () {
    final l = topeSonoros([
      for (var i = 0; i < 9; i++) av(i, lima(mar, 8 + i)),
      av(
        50,
        lima(mar, 18),
        canal: CanalNotif.recordatorios,
        payload: 'tarea:y',
        nivel: NivelAviso.importante,
      ),
    ]);
    final auto = l.where((s) => s.id < 50);
    expect(auto.where((s) => !s.callado), hasLength(kMaxSuenanDia));
    expect(l.firstWhere((s) => s.id == 50).callado, isFalse);
  });

  test('lo que ya sonó hoy cuenta para el tope de 6', () {
    final ahora = lima(mar, 12);
    final ya = [for (var i = 0; i < 4; i++) av(100 + i, lima(mar, 7 + i))];
    final l = topeSonoros(
      [for (var i = 0; i < 4; i++) av(i, lima(mar, 13 + i))],
      yaSonaron: sonaronHoy(ya, ahora),
      ahora: ahora,
    );
    expect(l.where((s) => !s.callado), hasLength(2));
  });

  test('agua: como mucho 3 al día, con textos distintos', () {
    final l = aguaMedida([
      for (final h in [10, 12, 15, 17, 19])
        av(h, lima(mar, h), clave: kClaveAgua, canal: CanalNotif.nutricion),
    ]);
    expect(l, hasLength(kAguaMaxDia));
    expect(l.map((s) => s.titulo).toSet(), hasLength(kAguaMaxDia));
  });

  group('lista de pasadas', () {
    const firma = 'a,b';
    test('la misma lista sin tocar se espacia y a la 3.ª propone salida', () {
      RachaVencidas? r;
      final turnos = <TurnoVencidas>[];
      for (var d = 0; d < 12; d++) {
        final dia = lima(diaN(d), 17);
        final t = turnoVencidas(firma, r, dia);
        turnos.add(t);
        if (t != TurnoVencidas.no) {
          r = rachaSiguiente(r, firma, dia, salida: t == TurnoVencidas.salida);
        }
      }
      final dias = [
        for (var d = 0; d < turnos.length; d++)
          if (turnos[d] != TurnoVencidas.no) d,
      ];
      expect(dias, [0, 2, 6]);
      expect(turnos[6], TurnoVencidas.salida);
    });

    test('si la tocaste, vuelve a empezar', () {
      final r = rachaSiguiente(null, firma, lima(mar, 17), tocado: true);
      expect(turnoVencidas(firma, r, lima(diaN(2), 17)), TurnoVencidas.normal);
    });

    test('si la lista cambia, sale normal', () {
      final r = rachaSiguiente(null, firma, lima(mar, 17));
      expect(
        turnoVencidas('a,b,c', r, lima(diaN(2), 17)),
        TurnoVencidas.normal,
      );
    });

    test('la racha se arma con lo que sonó y lo que tocaste', () {
      final s = av(
        1,
        lima(mar, 17),
        canal: CanalNotif.vencidas,
        clave: '$kClaveVencidas$firma',
      );
      final sinTocar = rachaConEntregados(
        null,
        [s],
        const [],
        lima(diaN(2), 7),
      );
      expect(sinTocar!.veces, 1);
      final tocada = rachaConEntregados(
        null,
        [s],
        [(id: 1, accion: 'abrir', en: lima(mar, 18))],
        lima(diaN(2), 7),
      );
      expect(tocada!.veces, 0);
    });

    test('la salida pregunta y no cambia nada sola', () {
      final t = textoSalidaVencidas(['Renovar DNI', 'Comprar pilas']);
      expect(t.$1, '¿Suelto estas 2 tareas o las paso al sábado?');
      expect(t.$2, contains('nada cambia sin que confirmes'));
      expect(proximoSabado(lima(mar, 17)), DateTime.utc(2027, 1, 9));
    });
  });

  group('aprender sin IA', () {
    final ahora = lima(diaN(8), 12);
    List<SolicitudAviso> sonaron(int n) => [
      for (var i = 0; i < n; i++)
        av(
          200 + i,
          lima(diaN(i), 10),
          clave: kClaveAgua,
          canal: CanalNotif.nutricion,
          titulo: 'Toma un vaso de agua',
        ),
    ];

    test('Android: 5 seguidos quitados sin abrir → pregunta una vez', () {
      final c = actualizarCuentas(
        const {},
        entregados: sonaron(5),
        bitacora: const [],
        activas: const {},
        hechos: const {},
        ahora: ahora,
      );
      expect(c[kClaveAgua]!.seguidos(), 5);
      expect(
        tipoParaPreguntar(
          c,
          memoria: const Memoria(),
          sabeSiLoQuitaste: true,
          ahora: ahora,
        ),
        kClaveAgua,
      );
      // Ya respondiste (aunque sea "No"): nunca otra vez.
      expect(
        tipoParaPreguntar(
          c,
          memoria: const Memoria().corregir(
            temaAviso(kClaveAgua),
            kValorIgual,
            ahora,
          ),
          sabeSiLoQuitaste: true,
          ahora: ahora,
        ),
        isNull,
      );
    });

    test('iPhone (no se sabe si lo quitaste) pide 8 seguidos', () {
      final c = actualizarCuentas(
        const {},
        entregados: sonaron(6),
        bitacora: const [],
        activas: null,
        hechos: const {},
        ahora: ahora,
      );
      expect(
        tipoParaPreguntar(
          c,
          memoria: const Memoria(),
          sabeSiLoQuitaste: false,
          ahora: ahora,
        ),
        isNull,
      );
    });

    test('anotar el agua sin tocar el aviso cuenta como atendido', () {
      final c = actualizarCuentas(
        const {},
        entregados: sonaron(5),
        bitacora: const [],
        activas: const {},
        hechos: {kClaveAgua: lima(diaN(4), 11, 30)},
        ahora: ahora,
      );
      expect(c[kClaveAgua]!.seguidos(), 0);
    });

    test('si sigue en la barra, todavía no cuenta', () {
      final s = sonaron(1).single;
      expect(
        respuestaDe(
          s,
          s.cuando,
          bitacora: const [],
          activas: {s.id},
          hechos: const {},
          ahora: s.cuando.add(const Duration(hours: 2)),
        ),
        isNull,
      );
    });

    test('nunca aprende de tareas, pagos, eventos ni Sueño', () {
      expect(aprendible(av(1, lima(mar, 9), canal: CanalNotif.pagos)), isFalse);
      expect(
        aprendible(
          av(
            2,
            lima(mar, 9),
            canal: CanalNotif.recordatorios,
            payload: 'tarea:x',
          ),
        ),
        isFalse,
      );
      expect(aprendible(av(3, lima(mar, 9), canal: CanalNotif.sueno)), isFalse);
      expect(
        aprendible(av(4, lima(mar, 9), nivel: NivelAviso.urgente)),
        isFalse,
      );
    });

    test('lo que elegiste se aplica: callado o a otra hora', () {
      final agua = av(
        1,
        lima(mar, 10),
        clave: kClaveAgua,
        canal: CanalNotif.nutricion,
      );
      final callado = aplicarAprendido(
        [agua],
        {kClaveAgua: const AjusteAprendido(callado: true)},
      );
      expect(callado.single.callado, isTrue);
      final movido = aplicarAprendido(
        [agua],
        {kClaveAgua: ajusteAOtraHora(10 * 60, 11 * 60)!},
      );
      expect(movido.single.cuando, lima(mar, 11));
    });
  });

  test('lo junto se lee como una frase', () {
    expect(
      enumerar(partesJuntas(['Hoy toca Fuerza', 'Hoy toca: Leer 20 min'])),
      'Hoy toca Fuerza y Leer 20 min',
    );
    expect(
      conPunto(
        enumerar(
          partesJuntas([
            'Ahorrar S/ 500 va en riesgo',
            'Toma un vaso de agua',
            '¿Ya almorzaste?',
          ]),
        ),
      ),
      'Ahorrar S/ 500 va en riesgo, toma un vaso de agua y ¿ya almorzaste?',
    );
    expect(partesJuntas(['Algo', 'DNI vence']).last, 'DNI vence');
  });

  group('ronda 3b', () {
    test('y/e y o/u miran el sonido', () {
      expect(enumerar(['Luz', 'Internet']), 'Luz e Internet');
      expect(enumerar(['Agua', 'hielo']), 'Agua y hielo');
      expect(enumerar(['Pan', 'Hilo']), 'Pan e Hilo');
      expect(enumerar(['Luz', 'Agua']), 'Luz y Agua');
      expect(enumerar(['Luz', 'Agua', 'Iglesia']), 'Luz, Agua e Iglesia');
      expect(conjuncion('ocho', o: true), 'u');
      expect(conjuncion('hombre', o: true), 'u');
      expect(conjuncion('siete', o: true), 'o');
      expect(conjuncion('¿Iglesia?'), 'e');
    });

    test('pagos juntos van en frases, no con y', () {
      final dos = agruparAvisos([
        av(
          1,
          lima(mar, 13),
          titulo: '¿Te llegó Sueldo? Era para el 8 de enero',
          canal: CanalNotif.pagos,
          nivel: NivelAviso.importante,
        ),
        av(
          2,
          lima(mar, 13),
          titulo: 'Paga Luz, venció el 6 de enero',
          canal: CanalNotif.pagos,
          nivel: NivelAviso.importante,
        ),
      ]);
      expect(
        dos.single.cuerpo,
        '¿Te llegó Sueldo? Era para el 8 de enero. '
        'Paga Luz, venció el 6 de enero.',
      );
    });

    test('solo se junta lo de la misma clase', () {
      final l = juntarCercanos([
        av(1, lima(mar, 13), titulo: 'Ahorrar S/ 500 va en riesgo'),
        av(
          2,
          lima(mar, 13, 10),
          titulo: 'Toma un vaso de agua',
          canal: CanalNotif.nutricion,
          clave: kClaveAgua,
        ),
        av(
          3,
          lima(mar, 13, 20),
          titulo: '¿Ya almorzaste?',
          canal: CanalNotif.nutricion,
          clave: 'nutricion-almuerzo',
        ),
      ]);
      expect(l, hasLength(2));
      expect(l.last.cuerpo, 'Toma un vaso de agua y ¿ya almorzaste?');
    });

    test('el día de pesarte suena pesarte y el desayuno entra callado', () {
      final sueno = <FranjaSueno>[
        (inicio: lima(diaN(0), 22, 15), fin: lima(mar, 6)),
      ];
      final l = noChocar(
        desayunoAlDespertar([
          av(
            1,
            lima(mar, 8, 30),
            titulo: '¿Ya desayunaste?',
            canal: CanalNotif.nutricion,
            clave: kClaveDesayuno,
          ),
          av(
            2,
            lima(mar, 7, 30),
            titulo: 'Hoy toca pesarte',
            canal: CanalNotif.nutricion,
            clave: kClavePeso,
          ),
        ], sueno),
      );
      final peso = l.firstWhere((s) => s.clave == kClavePeso);
      final des = l.firstWhere((s) => s.clave == kClaveDesayuno);
      expect(peso.cuando, lima(mar, 6, 10));
      expect(peso.callado, isFalse);
      expect(des.callado, isTrue);
      expect(peso.cuando.isBefore(des.cuando), isTrue);
    });

    test('desayuno y resumen a 15 min: suena el resumen', () {
      final l = noChocar([
        av(
          1,
          lima(mar, 6, 45),
          titulo: '¿Ya desayunaste?',
          canal: CanalNotif.nutricion,
          clave: kClaveDesayuno,
        ),
        av(2, lima(mar, 7), titulo: 'Buenos días', canal: CanalNotif.resumen),
      ]);
      expect(l.firstWhere((s) => s.id == 2).callado, isFalse);
      expect(l.firstWhere((s) => s.id == 1).callado, isTrue);
    });

    test('Vas bien solo si ya anotaste agua hoy', () {
      List<SolicitudAviso> agua(DateTime? hasta) => aguaMedida([
        for (final h in [10, 13, 16])
          av(h, lima(mar, h), canal: CanalNotif.nutricion, clave: kClaveAgua),
      ], anotadaHasta: hasta);
      expect(agua(null)[1].cuerpo, isNot(contains('Vas bien')));
      expect(agua(lima(mar, 23, 59))[1].cuerpo, startsWith('Vas bien'));
    });

    test('con la pantalla bloqueada no salen montos', () {
      final resumen = SolicitudAviso(
        id: 1,
        canal: CanalNotif.resumen,
        titulo: 'Buenos días',
        cuerpo:
            'Hoy: Enviar informe. Esta semana pagas Luz e Internet, '
            'S/ 219.00 en total. Te llega Sueldo, S/ 2,500.00.',
        cuando: lima(mar, 7),
      );
      final juntos = agruparAvisos([
        for (final (i, t) in [
          (1, 'Paga Luz: S/ 120.00'),
          (2, 'Hoy te llega Sueldo: S/ 2,500.00'),
        ])
          SolicitudAviso(
            id: i,
            canal: CanalNotif.pagos,
            titulo: t,
            cuerpo: 'S/ 99.90.',
            cuando: lima(mar, 13),
            lineas: ['S/ 99.90'],
          ),
      ]).single;
      for (final s in [resumen, juntos]) {
        final t = textoNotificacion(s, montos: false);
        final todo = [t.titulo, t.cuerpo, ...?t.lineas].join(' ');
        expect(todo, isNot(matches(RegExp(r'S/\s?\d'))), reason: todo);
      }
      final abierto = textoNotificacion(resumen, montos: true);
      expect(abierto.cuerpo, contains('S/ 219.00'));
    });
  });
}
