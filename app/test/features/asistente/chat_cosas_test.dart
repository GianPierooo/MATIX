// Los fallos que Gian encontró al dictar, con el chat completo: qué queda
// guardado de verdad, que cada cosa se deshace por su lado y que nada se
// pierde ni se inventa. Datos inventados.
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/asistente/entender/entender.dart';
import 'package:matix/features/asistente/entender/guardar_cosas.dart'
    show comidaDicha;
import 'package:matix/features/nutricion/domain/registro.dart' show Comida;
import 'package:matix/features/sueno/domain/registro_sueno.dart';

import 'voz_chat.dart';

/// "tipo día hora monto" de todo lo guardado, ordenado.
Future<List<String>> _guarda(MundoVoz w, String frase) async => [
  for (final o in await w.correr(frase))
    if (!const {'pregunta', 'orden', 'charla'}.contains(o.tipo))
      [
        o.tipo,
        if (o.dia != null) o.dia!.substring(5),
        ?o.hora,
        if (o.monto != null) '${o.monto}',
        if (o.repite) 'repite',
      ].join(' '),
]..sort();

void main() {
  const grave =
      'gasté 25 en taxi, reunión con Persona B el viernes 4pm y comprar pan';

  test(
    'tres cosas en una frase: se guardan las tres, cada una con lo suyo',
    () async {
      final w = MundoVoz();
      expect(await _guarda(w, grave), [
        'evento 12-18 16:00',
        'gasto 12-17 25.0',
        'tarea',
      ]);
      expect(w.eventos.lista.single.titulo, 'Reunión con Persona B');
      expect((await w.tareas.listar()).single.titulo, 'Comprar pan');
    },
  );

  test('cada cosa se deshace por su lado, y todas de una vez', () async {
    final w = MundoVoz();
    await w.correr(grave);
    final d = w.ultimo.deshacer!;
    expect(d.partes, hasLength(3));
    await d.partes[1].ejecutar();
    expect(await w.eventos.listar(), isEmpty);
    expect(w.movs.lista, hasLength(1));
    expect(await w.tareas.listar(), hasLength(1));

    final x = MundoVoz();
    await x.correr(grave);
    await x.ultimo.deshacer!.ejecutar();
    expect(await x.eventos.listar(), isEmpty);
    expect(x.movs.lista, isEmpty);
    expect(await x.tareas.listar(), isEmpty);
  });

  const casos = {
    'gasté 15 en almuerzo y 8 en pasaje': [
      'gasto 12-17 15.0',
      'gasto 12-17 8.0',
    ],
    'dentista mañana 5pm y comprar pan': ['evento 12-18 17:00', 'tarea'],
    'recuérdame llamar a mi mamá y pagar el internet mañana': [
      'tarea 12-18',
      'tarea 12-18',
    ],
    'Pedro me yapeó 30': ['ingreso 12-17 30.0'],
    'dormí de 11 a 6': ['sueno 12-16 23:00'],
    'hoy entrené pecho': ['entreno 12-17'],
    'gym lunes miércoles y viernes 7pm': ['evento 12-18 19:00 repite'],
    'cumpleaños de mi mamá el 3 de marzo': ['evento 03-03'],
    'me olvidé de pagar el agua': ['tarea'],
    'despiértame a las 6': ['alarma 12-18 06:00'],
    'pon alarma a las 6am': ['alarma 12-18 06:00'],
    // Preguntar o conversar nunca guarda nada.
    'cuánto puedo gastar hoy': <String>[],
    'qué hago el sábado': <String>[],
    'qué puedes hacer': <String>[],
    'estoy triste': <String>[],
    'qué gasté ayer': <String>[],
    'tareas de hoy': <String>[],
  };
  casos.forEach((f, esperado) {
    test('«$f» → $esperado', () async {
      final w = MundoVoz();
      expect(await _guarda(w, f), esperado);
      expect(w.ultimo.noEntendido, isFalse, reason: w.ultimo.respuesta);
    });
  });

  test('un cobro sin monto lo pregunta y no guarda nada todavía', () async {
    final w = MundoVoz();
    expect(await _guarda(w, 'Luis me pagó'), isEmpty);
    expect(w.ultimo.respuesta, contains('¿Cuánto fue?'));
    await w.correr('30');
    expect(w.movs.lista.single.monto, 30);
  });

  test('"pagué la luz" toma el monto del pago fijo', () async {
    final w = MundoVoz();
    expect(await _guarda(w, 'pagué la luz'), ['gasto 12-17 80.0']);
  });

  test('"no, mejor a las 6" cambia lo recién guardado, no crea otra', () async {
    final w = MundoVoz();
    await w.correr('dentista mañana a las 5pm');
    await w.correr('no, mejor a las 6');
    final es = await w.eventos.listar();
    expect(es, hasLength(1));
    expect(es.single.iniciaEn, DateTime.utc(2026, 12, 18, 23));

    await w.correr('gasté 30 en taxi');
    await w.correr('eran 40');
    expect(w.movs.lista.single.monto, 40);
  });

  test('dormir solo con horas pregunta, y la respuesta lo completa', () async {
    final w = MundoVoz();
    expect(await w.correr('dormí 7 horas'), hasLength(1));
    expect(w.sueno.lista, isEmpty);
    await w.correr('de 11 a 6');
    expect(w.sueno.lista, hasLength(1));
  });

  test('una transferencia sin cuenta de origen nunca acaba en gasto', () async {
    final w = MundoVoz();
    await w.correr('pasé 60 a mi cuenta de ahorros');
    expect(w.movs.lista, isEmpty);
    expect(w.ultimo.correcciones.map((c) => c.etiqueta), contains('De Yape'));
    await w.correr(
      w.ultimo.correcciones.firstWhere((c) => c.etiqueta == 'De Yape').mensaje,
    );
    expect(w.movs.lista.single.cuentaId, 'yape');
    expect(w.movs.lista.single.cuentaDestinoId, 'ahorros');
  });

  test(
    'lo que no se entiende se dice y se ofrece; lo demás se guarda',
    () async {
      final w = MundoVoz();
      await w.correr('gasté 20 en taxi y la cosa rara esa del coso');
      expect(w.movs.lista, hasLength(1));
      // Va en la nota: no se pierde.
      expect(w.movs.lista.single.nota, contains('coso'));
    },
  );

  test('las órdenes sobre lo que ya existe no crean nada nuevo', () async {
    for (final (f, queda) in [
      // Borrar pide confirmar antes.
      ('borra comprar pan', 1),
      ('completa comprar pan', 1),
      ('mueve comprar pan para el viernes a las 10am', 1),
      ('ya compré el pan táchalo', 1),
    ]) {
      final w = MundoVoz();
      await w.tareas.crear(titulo: 'comprar pan');
      await w.correr(f);
      final t = await w.tareas.listar();
      expect(t, hasLength(queda), reason: '$f: ${w.ultimo.respuesta}');
      expect(w.movs.lista, isEmpty, reason: f);
    }
  });

  test('"deshaz lo que acabas de guardar" quita todo lo último', () async {
    final w = MundoVoz();
    await w.correr(grave);
    await w.chat.enviar(historial: const [], mensaje: 'deshaz lo que acabas de guardar');
    expect(await w.eventos.listar(), isEmpty);
    expect(w.movs.lista, isEmpty);
    expect(await w.tareas.listar(), isEmpty);
    // Sin nada reciente lo dice, no borra otra cosa.
    final t = await w.chat.enviar(historial: const [], mensaje: 'deshaz lo que acabas de guardar');
    expect(t.respuesta, contains('No tengo nada'));
  });

  test('"adelanta una hora…" corre el evento a esa hora', () async {
    final w = MundoVoz();
    await w.correr('clase de baile el sábado a las 6 de la tarde');
    await w.chat.enviar(historial: const [], mensaje: 'adelanta una hora la clase de baile');
    expect(w.eventos.lista, hasLength(1));
    // 5 p. m. en Lima.
    expect(w.eventos.lista.single.iniciaEn, DateTime.utc(2026, 12, 19, 22));
  });

  test('lo que comiste ayer y tus tareas vencidas tienen respuesta', () async {
    final w = MundoVoz();
    for (final f in [
      'qué almorcé ayer',
      'qué tareas se me pasaron',
      'qué es lo siguiente que tengo',
    ]) {
      final t = await w.chat.enviar(historial: const [], mensaje: f);
      expect(t.tablasCambiadas, isEmpty, reason: f);
      expect(t.respuesta, isNot(contains('frases cortas como')), reason: f);
    }
  });

  test('"pagué la luz" deja hecho el pago fijo y Deshacer lo devuelve', () async {
    final w = MundoVoz();
    await w.correr('pagué la luz');
    expect(w.plan.pagados, [('b', w.movs.lista.single.id)]);
    await w.ultimo.deshacer!.ejecutar();
    expect(w.movs.lista, isEmpty);
    expect(w.plan.cambios['b'], {
      'proxima_fecha': '2026-12-08',
      'activo': true,
    });
  });

  test('con su propio monto también es el pago fijo; muy distinto, no', () async {
    final w = MundoVoz();
    await w.correr('pagué 92 de luz');
    expect(w.movs.lista.single.monto, 92);
    expect(w.plan.pagados, hasLength(1));

    // Un foco no es el recibo.
    final x = MundoVoz();
    await x.correr('pagué 6 por una luz para la bici');
    expect(x.plan.pagados, isEmpty);
  });

  test('"me acosté a las 11" completa la noche que ya tenía el despertar', () async {
    final w = MundoVoz();
    final noche = DateTime.utc(2026, 12, 16);
    // Se levantó a las 6:30 a. m. de Lima.
    final previa = NocheSueno(
      noche: noche,
      despertado: DateTime.utc(2026, 12, 17, 11, 30),
    );
    w.sueno.lista[noche] = previa;
    await w.correr('anoche me acosté a las 11');
    final n = w.sueno.lista[noche]!;
    expect(n.acostado, DateTime.utc(2026, 12, 17, 4));
    expect(n.despertado, previa.despertado);
    expect(w.ultimo.respuesta, contains('7 h 30 min'));
    await w.ultimo.deshacer!.ejecutar();
    expect(w.sueno.lista[noche]!.acostado, isNull);
  });

  test('sin saber a qué hora se levantó, pregunta y no guarda', () async {
    final w = MundoVoz();
    await w.correr('me acosté a las 11');
    expect(w.sueno.lista, isEmpty);
    expect(w.ultimo.respuesta, contains('A qué hora te despertaste'));
  });

  group('préstamos', () {
    test('prestado o fiado nunca es gasto ni ingreso', () async {
      for (final f in [
        'mi hermano me prestó 100 soles',
        'debo 40 soles a Andrés',
        'me prestaron 100 soles',
        'le debo 30 dólares a Ana',
        'le presté plata a Juan',
        'Ana me prestó 2 libros',
        'me prestaron 2 horas el auditorio mañana',
        'recuérdame que Hugo me debe 70',
      ]) {
        final w = MundoVoz();
        await w.correr(f);
        expect(w.movs.lista, isEmpty, reason: f);
        expect(w.ultimo.respuesta, isNotEmpty, reason: f);
      }
    });

    test('guarda el nombre como lo dijo, y se deshace', () async {
      final w = MundoVoz();
      await w.correr('debo 40 soles a Andrés');
      expect(w.deudas.lista.single.persona, 'Andrés');
      expect(w.ultimo.respuesta, 'Anotado: le debes S/ 40.00 a Andrés.');
      await w.ultimo.deshacer!.ejecutar();
      expect(w.deudas.lista, isEmpty);
    });

    test('sin saber quién pregunta; en dólares se pasa a soles', () async {
      final w = MundoVoz();
      await w.correr('me prestaron 100 soles');
      expect(w.deudas.lista, isEmpty);
      expect(w.ultimo.respuesta, contains('¿a quién le debes'));
      await w.correr('le debo 30 dólares a Ana');
      final d = w.deudas.lista.single;
      expect((d.monto, d.nota), (112.5, r'US$ 30'));
    });

    test('«Luis me pagó» mira su deuda y pregunta cuánto', () async {
      final w = MundoVoz();
      await w.correr('Luis me debe 80');
      await w.correr('Luis me pagó');
      expect(w.ultimo.respuesta, 'Luis te debe S/ 80.00. ¿Cuánto te pagó?');
      expect(w.ultimo.correcciones.single.mensaje, 'Luis me pagó 80');
      await w.correr('Luis me pagó 50');
      expect(w.deudas.lista.single.pendiente, 30);
      expect(w.movs.lista, isEmpty);
      await w.ultimo.deshacer!.ejecutar();
      expect(w.deudas.lista.single.pendiente, 80);
      await w.correr('gasté 10 en pan y Luis ya me pagó todo');
      expect(w.deudas.lista.single.cerrada, isTrue);
      expect(w.movs.lista.single.monto, 10);
    });

    test('«Luis me pagó» sin deuda también responde', () async {
      final w = MundoVoz();
      await w.correr('Luis me pagó');
      expect(w.ultimo.respuesta, contains('¿Cuánto fue?'));
    });

    test('«me debe todavía 30» no suma otra deuda', () async {
      final w = MundoVoz();
      await w.correr('Luis me debe 80');
      await w.correr('Luis me debe todavía 30');
      expect(w.deudas.lista.single.pendiente, 80);
    });
  });

  group('días seguidos', () {
    test('del 10 al 14 de enero ocupa los cinco días', () async {
      final w = MundoVoz();
      await w.correr('viaje a Arequipa del 10 al 14 de enero');
      final e = w.eventos.lista.single;
      expect(e.titulo, 'Viaje a Arequipa');
      expect(e.todoElDia, isTrue);
      expect(e.iniciaEn.toUtc(), DateTime.utc(2027, 1, 10, 5));
      expect(e.terminaEn!.toUtc(), DateTime.utc(2027, 1, 14, 5));
      expect(
        w.ultimo.respuesta,
        contains('del domingo 10 de enero al jueves 14 de enero de 2027'),
      );
    });

    test('pasa de un mes y de un año al otro', () async {
      final w = MundoVoz();
      await w.correr('viaje del 28 de diciembre al 3 de enero');
      final e = w.eventos.lista.single;
      expect(e.iniciaEn.toUtc(), DateTime.utc(2026, 12, 28, 5));
      expect(e.terminaEn!.toUtc(), DateTime.utc(2027, 1, 3, 5));
    });
  });

  test('avena con plátano y lomo saltado: dos comidas, cada una en lo suyo', () {
    final cs = entender(
      'desayuné avena con plátano y almorcé lomo saltado',
      ahoraBanco,
    );
    expect([for (final c in cs) c.tipo], [TipoCosa.comida, TipoCosa.comida]);
    expect([for (final c in cs) comidaDicha(c.texto)], [
      Comida.desayuno,
      Comida.almuerzo,
    ]);
  });

  group('«mañana no hay clase»', () {
    test('con la clase en el calendario ofrece cancelarla', () async {
      final w = MundoVoz();
      await w.correr('clase de inglés mañana a las 6 de la tarde');
      await w.correr('mañana no hay clase');
      expect(w.ultimo.respuesta, contains('¿Cancelo «Clase de inglés»'));
      expect(w.apuntes, isEmpty);
      expect(w.eventos.lista, hasLength(1));
    });

    test('sin clase ese día queda como apunte, no como tarea', () async {
      final w = MundoVoz();
      await w.correr('mañana no hay clase');
      expect(w.apuntes.single, 'No hay clase (el 18 de diciembre)');
      expect(await w.tareas.listar(), isEmpty);
    });
  });

  group('cada cosa con lo suyo', () {
    test('dentista y un préstamo, sin tildes', () async {
      final w = MundoVoz();
      await w.correr('dentista manana 5pm y me presto 100 mi hermano');
      expect(w.eventos.lista.single.titulo, 'Dentista');
      expect(w.deudas.lista.single.monto, 100);
      expect(w.movs.lista, isEmpty);
    });

    test('tres líneas: dos preguntas contestadas, un pago y una deuda', () async {
      final w = MundoVoz();
      await w.correr(
        'cuanto puedo gastar hoy\npague la luz y me presto 100 mi hermano\n'
        'que tengo el viernes',
      );
      // El recibo fijo vale 80: los 100 son del préstamo.
      expect(w.movs.lista.single.monto, 80);
      expect(w.movs.lista.single.fecha.day, 17);
      expect(w.movs.lista.single.nota, 'Luz');
      expect(w.deudas.lista.single.persona, 'Mi hermano');
      expect(w.deudas.lista.single.monto, 100);
      expect(await w.tareas.listar(), isEmpty);
    });

    test('el salto de línea separa siempre', () {
      List<String> tipos(String s) => [
        for (final c in entender(s, ahoraBanco)) c.tipo.name,
      ];
      expect(tipos('gaste 10 en pan\ndentista manana 5pm\r\ncomprar leche'), [
        'gasto',
        'evento',
        'tarea',
      ]);
      expect(tipos('comprar pan\nleche\nhuevos'), ['tarea', 'tarea', 'tarea']);
      expect(tipos('gastos de hoy:\npan 5\nleche 4'), ['gasto', 'gasto']);
      final c = entender('dentista mañana a las 5\nmejor a las 6', ahoraBanco);
      expect(c.single.inicio, DateTime.utc(2026, 12, 18, 18));
    });

    test('el pago fijo no toma el monto de otra cosa', () async {
      for (final f in [
        'pague la luz y mi hermano 100',
        'pague la luz y un taxi 100',
        'pague la luz y gaste 100 en ropa',
        'pague la luz y le devolvi 100 a ana',
      ]) {
        final w = MundoVoz();
        await w.correr(f);
        // Con un monto suelto primero lo muestra.
        if (w.tarjeta.actual != null) await w.correr('sí');
        final luz = w.movs.lista.where((m) => m.nota.startsWith('Luz'));
        expect(luz.single.monto, 80, reason: f);
      }
      // Los dos recibos juntos no dan por pagado uno solo.
      final w = MundoVoz();
      await w.correr('pague la luz y el agua 120');
      expect(w.movs.lista.single.monto, 120);
      expect(w.plan.pagados, isEmpty);
    });

    test('lo que no entiende lo dice, no lo mete en otra cosa', () async {
      for (final (f, resto) in [
        ('dentista mañana 5pm y se rompio el foco', 'Se rompio el foco'),
        ('dentista mañana 5pm y ana quiere 40', 'Ana quiere 40'),
        ('gaste 20 en taxi y ana quiere 40', 'Ana quiere 40'),
        ('gaste 20 en taxi y se rompio el foco', 'Se rompio el foco'),
      ]) {
        final w = MundoVoz();
        await w.correr(f);
        expect(w.ultimo.respuesta, contains('No supe qué hacer con «$resto»'));
        for (final e in w.eventos.lista) {
          expect(e.titulo, 'Dentista');
        }
        for (final m in w.movs.lista) {
          expect((m.nota, m.monto), ('Taxi', 20.0));
        }
      }
    });
  });

  group('compras, días dichos y lo que se repite', () {
    test('mandar a comprar es una tarea, nunca comida', () async {
      for (final f in [
        'compra huevos leche y pan',
        'cómprame huevos, leche y pan',
        'hay que comprar huevos y pan',
        'falta comprar pan',
      ]) {
        final w = MundoVoz();
        await w.correr(f);
        expect(await w.tareas.listar(), isNotEmpty, reason: f);
        expect(w.movs.lista, isEmpty, reason: f);
        expect(w.ultimo.toolsUsadas, everyElement(isNot(contains('comida'))));
      }
    });

    test('la entrada no se come el día', () async {
      for (final f in [
        'se me olvidó anotar que ayer gasté 35 en gasolina',
        'se me olvido anotar que ayer gaste 35 en gasolina',
        'me olvidé de apuntar que ayer gasté 35 en gasolina',
        'anota que ayer gasté 35 en gasolina',
        'ah y ayer gasté 35 en gasolina',
      ]) {
        final w = MundoVoz();
        await w.correr(f);
        final m = w.movs.lista.single;
        expect((m.monto, m.fecha.day, m.nota), (35.0, 16, 'Gasolina'), reason: f);
      }
    });

    test('cada fin de mes es un solo pago que se repite', () async {
      for (final f in [
        'cada fin de mes pagar el alquiler 800',
        'todos los fines de mes pagar el alquiler 800',
        'pagar el alquiler 800 el último día de cada mes',
      ]) {
        final w = MundoVoz();
        await w.correr(f);
        // Ya lo tiene en sus pagos (S/ 800 cada mes): no se repite ni se
        // crea una tarea.
        expect(await w.tareas.listar(), isEmpty, reason: f);
        expect(w.ultimo.respuesta, contains('Alquiler'), reason: f);
        final g = MundoVoz();
        await g.correr(f.replaceFirst('el alquiler 800', 'la cochera 200'));
        final p = g.plan.nuevos.values.single;
        expect((p.nombre, p.monto, p.diaAncla), ('Cochera', 200, 31), reason: f);
        expect(p.frecuencia.name, 'mensual', reason: f);
      }
      // En un mes corto cae el último día que haya.
      final c = entender('cada fin de mes pagar la luz', DateTime.utc(2027, 2, 3, 10));
      expect(c.single.inicio?.day, 28);
    });

    test('pagos sin deuda anotada: lo dicho no se pierde', () async {
      final w = MundoVoz();
      await w.correr('le devolví 50 a mi primo');
      expect(w.ultimo.respuesta, contains('No tengo anotado que le debas'));
      await w.correr(w.ultimo.correcciones.single.mensaje);
      expect(w.movs.lista.single.monto, 50);

      final x = MundoVoz();
      await x.correr('Luis me pagó');
      expect(x.ultimo.respuesta, contains('¿Cuánto fue?'));
      await x.correr('50');
      expect((x.movs.lista.single.monto, x.movs.lista.single.nota), (50.0, 'Luis'));
    });

    test('apunte sin "que" y sueldo con su nombre', () async {
      final w = MundoVoz();
      await w.correr('anota que mi talla de zapato es 41');
      expect(w.ultimo.respuesta, contains('Mi talla de zapato es 41'));
      for (final f in ['me llegó el sueldo 1800', 'ya llegó mi sueldo 1800', 'me llego 1800 de sueldo']) {
        final x = MundoVoz();
        await x.correr(f);
        expect((x.movs.lista.single.nota, x.movs.lista.single.monto), ('Sueldo', 1800.0), reason: f);
      }
    });
  });

  group('notas completas y varias fechas', () {
    test('un solo precio por toda la compra', () async {
      for (final f in [
        'compré huevos leche y pan 22 soles',
        'compre huevos leche y pan 22 soles',
        'compré huevos leche y pan por 22',
      ]) {
        final w = MundoVoz();
        await w.correr(f);
        final m = w.movs.lista.single;
        expect((m.monto, m.nota), (22.0, 'Huevos leche y pan'), reason: f);
      }
    });

    test('el lugar se queda en la nota aunque diga la categoría', () async {
      for (final f in ['27 en el chifa', 'gasté 27 en el chifa', 'pagué 27 en el chifa']) {
        final w = MundoVoz();
        await w.correr(f);
        final m = w.movs.lista.single;
        expect((m.monto, m.nota), (27.0, 'Chifa'), reason: f);
        expect(m.categoriaId, isNotNull);
      }
    });

    test('dos fechas, dos reuniones', () async {
      final w = MundoVoz();
      await w.correr('reunión el 10 y el 14');
      expect(
        [for (final e in w.eventos.lista) (e.titulo, fechasDia(e.iniciaEn))]
          ..sort((a, b) => a.$2.compareTo(b.$2)),
        [('Reunión', '1-10'), ('Reunión', '1-14')],
      );
      List<(String, DateTime?)> d(String s) => [
        for (final c in entender(s, ahoraBanco)) (c.titulo, c.inicio),
      ];
      expect(d('reunion con ana el 10 y 14 de enero a las 5pm'), [
        ('Reunion con ana', DateTime.utc(2027, 1, 10, 17)),
        ('Reunion con ana', DateTime.utc(2027, 1, 14, 17)),
      ]);
      expect(d('reunion el 10 a las 3pm y el 14 a las 5pm'), [
        ('Reunion', DateTime.utc(2027, 1, 10, 15)),
        ('Reunion', DateTime.utc(2027, 1, 14, 17)),
      ]);
      expect(d('examen el 10, el 14 y el 20 de enero'), hasLength(3));
      // Siguen siendo una sola cosa.
      expect(d('viaje del 10 al 14 de enero'), hasLength(1));
      expect(d('clase lunes y miércoles a las 5pm'), hasLength(1));
      expect(d('qué tengo el 10 y el 14'), hasLength(1));
    });
  });
}

String fechasDia(DateTime d) {
  final l = d.toUtc().subtract(const Duration(hours: 5));
  return '${l.month}-${l.day}';
}
