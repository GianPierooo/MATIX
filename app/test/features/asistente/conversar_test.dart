// La conversación después de guardar: qué pregunta, cuándo para y qué queda.
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/core/comandos/fechas_es.dart' as fechas;
import 'package:matix/features/asistente/conversar/asunto.dart';
import 'package:matix/features/asistente/conversar/conversador.dart';
import 'package:matix/features/asistente/conversar/habitos.dart';
import 'package:matix/features/asistente/conversar/habitos_repository.dart';
import 'package:matix/features/asistente/conversar/respuestas.dart';
import 'package:matix/features/asistente/conversar/seguimiento.dart';
import 'package:matix/features/asistente/entender/cosa.dart';
import 'package:matix/features/eventos/domain/evento.dart';
import 'package:matix/features/matix/data/matix_chat_repository.dart';
import 'package:matix/features/tareas/domain/tarea.dart';

import 'avisos_planeados.dart';
import 'voz_chat.dart';

void main() {
  late MundoVoz m;
  setUp(() => m = MundoVoz(conversa: true));

  Future<String> di(String t) async {
    await m.correr(t);
    return m.ultimo.respuesta;
  }

  List<String> botones() => m.ultimo.opciones?.opciones ?? const [];
  Future<Tarea> unica() async => (await m.tareas.listar()).single;

  Future<Evento> evento() async => (await m.eventos.listar()).last;

  group('mismo aviso previo, diga la hora cuando la diga', () {
    test('tarea: 15 minutos, desde el inicio o respondiendo', () async {
      await di('llamar al banco mañana a las 4');
      final deUna = await unica();
      m = MundoVoz(conversa: true);
      await di('llamar al banco');
      expect((await unica()).recordarEn, isNull);
      expect(await di('mañana a las 4'), contains('15 minutos antes'));
      final despues = await unica();
      expect(despues.venceEn, deUna.venceEn);
      expect(despues.recordarEn, deUna.recordarEn);
      expect(
        despues.venceEn!.difference(despues.recordarEn!),
        const Duration(minutes: 15),
      );
    });

    test('reunión: 10 minutos aunque nazca sin fecha', () async {
      await di('reunión con Ana el martes a las 3');
      final deUna = await evento();
      m = MundoVoz(conversa: true);
      await di('reunión con Ana');
      expect(await di('el martes a las 3'), contains('10 minutos antes'));
      final despues = await evento();
      expect(despues.iniciaEn, deUna.iniciaEn);
      expect(despues.recordatorioOffsetMin, 10);
      expect(deUna.recordatorioOffsetMin, 10);
    });

    test('Deshacer también quita el aviso', () async {
      await di('llamar al banco');
      await di('mañana a las 4');
      await m.ultimo.deshacer!.ejecutar();
      final quedan = await m.tareas.listar();
      expect(quedan.where((t) => t.recordarEn != null), isEmpty);
    });
  });

  group('una parte del día termina con hora y aviso programado', () {
    Future<Map<String, DateTime>> plan() async => avisosPlaneados(
      await m.tareas.listar(),
      await m.eventos.listar(),
      fechas.limaAInstante(ahoraBanco),
    );
    // Hora de pared del único aviso programado.
    Future<(int, int, int)> suena() async {
      final d = fechas.ahoraLima((await plan()).values.single);
      return (d.day, d.hour, d.minute);
    }

    test('propone horas con botones y ya queda con aviso', () async {
      const casos = {
        'mañana temprano': (['7 am', '8 am', '9 am'], (18, 6, 45)),
        'mañana en la tarde': (['3 pm', '4 pm', '5 pm'], (18, 14, 45)),
        'en la tarde': (['3 pm', '4 pm', '5 pm'], (17, 14, 45)),
        'en la noche': (['7 pm', '8 pm', '9 pm'], (17, 18, 45)),
      };
      for (final MapEntry(key: dice, value: (horas, aviso)) in casos.entries) {
        m = MundoVoz(conversa: true);
        await di('llamar al banco');
        await di(dice);
        expect(botones().take(3), horas, reason: dice);
        // Aunque cierre la app aquí, ya va a sonar.
        expect(await suena(), aviso, reason: dice);
        expect(await di('Así está bien'), contains(horas.first), reason: dice);
        expect(await suena(), aviso, reason: dice);
      }
    });

    test('elegir otra hora o cambiar de parte del día mueve el aviso', () async {
      await di('llamar al banco');
      await di('mañana en la tarde');
      await di('5 pm');
      expect(await suena(), (18, 16, 45));
      m = MundoVoz(conversa: true);
      await di('llamar al banco');
      await di('mañana en la tarde');
      await di('en la noche mejor');
      expect(await suena(), (18, 18, 45));
      await di('Así está bien');
      await di('mejor en la tarde');
      expect(await suena(), (18, 14, 45));
    });

    test('no sé y mejor otro día no la dejan muda', () async {
      await di('llamar al banco');
      await di('mañana en la tarde');
      expect(await di('no sé'), contains('3 pm'));
      expect(await suena(), (18, 14, 45));
      m = MundoVoz(conversa: true);
      await di('llamar al banco');
      await di('mañana en la tarde');
      await di('mejor el sábado');
      expect(await suena(), (19, 14, 45));
    });

    test('con dos iguales pone la suya sin preguntar y deja cambiarla', () async {
      for (final f in ['al banco', 'a Luis']) {
        await di('llamar $f');
        await di('mañana en la tarde');
        await di('5 pm');
      }
      await di('llamar a Ana');
      final r = await di('el sábado en la tarde');
      expect(r, contains('5 pm, como siempre'));
      expect(botones(), isEmpty);
      final id = (await m.tareas.listar())
          .firstWhere((t) => t.titulo == 'Llamar a Ana')
          .id;
      DateTime pared(DateTime d) => fechas.ahoraLima(d);
      expect(pared((await plan())['tarea:$id']!).hour, 16);
      final otra = m.ultimo.correcciones.first;
      expect(otra.etiqueta, '3 pm');
      await di(otra.mensaje);
      expect(pared((await plan())['tarea:$id']!).hour, 14);
    });

    test('no propone una hora ocupada', () async {
      await di('dentista mañana de 3 a 4 de la tarde');
      await di('Así está bien');
      await di('lavar la ropa');
      await di('mañana en la tarde');
      expect(botones(), isNot(contains('3 pm')));
      expect(botones(), contains('4 pm'));
    });

    test('reunión: va al calendario y avisa 10 minutos antes', () async {
      await di('reunión con Ana');
      await di('el martes en la tarde');
      expect(await suena(), (22, 14, 50));
      await di('4 pm');
      expect(await suena(), (22, 15, 50));
    });

    test('nunca más de tres preguntas, y la hora queda puesta', () async {
      for (final f in ['renovar mi brevete', 'pagar la luz', 'reunión con Ana']) {
        m = MundoVoz(conversa: true);
        await di(f);
        var n = 0;
        while (botones().isNotEmpty && n < 9) {
          n++;
          await di(n.isOdd ? 'mañana en la tarde' : 'mañana en la noche');
        }
        expect(n, inInclusiveRange(1, 4), reason: f);
        expect(m.charla!.charla!.hechas, lessThanOrEqualTo(3), reason: f);
        expect(await plan(), hasLength(1), reason: f);
      }
    });

    test('temprano al anotar: Así está bien también deja aviso', () async {
      await di('mañana temprano ir al mercado');
      expect(m.ultimo.respuesta, contains('7 am'));
      await di('Así está bien');
      expect(await suena(), (18, 6, 45));
    });

    test('Deshacer quita la hora y el aviso', () async {
      await di('llamar al banco');
      await di('mañana en la tarde');
      await m.ultimo.deshacer!.ejecutar();
      expect(await plan(), isEmpty);
      expect((await unica()).venceEn, isNull);
    });
  });

  group('todo dicho de una vez', () {
    // Día, hora y minuto en que suena cada cosa, por título.
    Future<Map<String, (int, int, int)>> suenan() async {
      final ts = await m.tareas.listar(), es = await m.eventos.listar();
      final titulos = {
        for (final t in ts) 'tarea:${t.id}': t.titulo,
        for (final e in es) 'evento:${e.id}': e.titulo,
      };
      return {
        for (final x in avisosPlaneados(
          ts,
          es,
          fechas.limaAInstante(ahoraBanco),
        ).entries)
          titulos[x.key]!: (
            fechas.ahoraLima(x.value).day,
            fechas.ahoraLima(x.value).hour,
            fechas.ahoraLima(x.value).minute,
          ),
      };
    }

    List<String> chips() => [
      for (final c in m.ultimo.correcciones) c.etiqueta,
    ];

    test('cada momento sin hora queda con hora, aviso y botones', () async {
      const casos = {
        'llamar al banco mañana en la tarde': (18, 14, 45),
        'llamar al banco en la noche': (17, 18, 45),
        'llamar al banco en la mañana': (18, 8, 45),
        'mañana temprano llamar al banco': (18, 6, 45),
        'llamar al banco después de almuerzo': (17, 13, 45),
        'después del almuerzo llamar al banco mañana': (18, 13, 45),
        'llamar al banco antes de dormir': (17, 21, 45),
        'llamar al banco todos los días en la noche': (17, 18, 45),
      };
      for (final MapEntry(key: f, value: v) in casos.entries) {
        m = MundoVoz(conversa: true);
        final r = await di(f);
        expect(r, isNot(contains('¿')), reason: f);
        expect(chips(), hasLength(2), reason: f);
        expect(await suenan(), {'Llamar al banco': v}, reason: f);
      }
    });

    test('tocar otra hora mueve el aviso, y la próxima empieza por esa', () async {
      await di('llamar al banco mañana en la tarde');
      await di(m.ultimo.correcciones.first.mensaje);
      expect(await suenan(), {'Llamar al banco': (18, 15, 45)});
      await di('llamar a Luis el sábado en la tarde');
      expect((await suenan())['Llamar a Luis'], (19, 15, 45));
    });

    test('saliendo del trabajo: a la hora en que acaba en la agenda', () async {
      await di('trabajo mañana de 9 a 6 de la tarde');
      await di('Así está bien');
      await di('llamar al banco saliendo del trabajo');
      expect((await suenan())['Llamar al banco'], (18, 17, 45));
      final t = await unica();
      expect(t.titulo, 'Llamar al banco');
      expect(t.nota, 'Saliendo del trabajo');
      await di('comprar pan mañana antes del trabajo');
      expect((await suenan())['Comprar pan'], (18, 8, 15));
      // También como respuesta.
      m = MundoVoz(conversa: true);
      await di('trabajo mañana de 9 a 6 de la tarde');
      await di('Así está bien');
      await di('lavar la ropa');
      await di('saliendo del trabajo');
      expect((await suenan())['Lavar la ropa'], (18, 17, 45));
    });

    test('sin trabajo en la agenda no inventa la hora', () async {
      expect(
        await di('llamar al banco saliendo del trabajo'),
        contains('¿Cuándo lo haces?'),
      );
      expect((await unica()).titulo, 'Llamar al banco saliendo del trabajo');
      expect((await unica()).venceEn, isNull);
      // Un "trabajo de mate" no es ir a trabajar.
      m = MundoVoz(conversa: true);
      await di('exposición trabajo de mate mañana de 9 a 11 de la mañana');
      await di('Así está bien');
      await di('llamar al banco mañana saliendo del trabajo');
      final t = await unica();
      expect(t.recordarEn, isNull);
      expect(t.nota, 'Saliendo del trabajo');
    });

    test('mover una tarea mueve su aviso, y Deshacer lo devuelve', () async {
      await di('llamar al banco mañana a las 3 de la tarde');
      await di('mueve la tarea llamar al banco para el sábado a las 5 pm');
      expect(await suenan(), {'Llamar al banco': (19, 16, 45)});
      await m.ultimo.deshacer!.ejecutar();
      expect(await suenan(), {'Llamar al banco': (18, 14, 45)});
      await di('mueve la tarea llamar al banco para el sábado');
      expect(await suenan(), {'Llamar al banco': (19, 14, 45)});
    });

    test('mover una reunión mueve su aviso', () async {
      await di('reunión con Ana mañana a las 3 de la tarde');
      await di('Así está bien');
      await di('mueve la reunión con Ana para el sábado a las 5 pm');
      expect(await suenan(), {'Reunión con Ana': (19, 16, 50)});
    });

    test('varias cosas: cada una con su hora y sus botones', () async {
      await di('llamar al banco mañana en la tarde y comprar pan en la noche');
      expect(await suenan(), {
        'Llamar al banco': (18, 14, 45),
        'Comprar pan': (18, 18, 45),
      });
      final x = m.ultimo.correcciones.firstWhere(
        (c) => c.etiqueta == 'Comprar pan: 8 pm',
      );
      await di(x.mensaje);
      expect((await suenan())['Comprar pan'], (18, 19, 45));
    });

    test('reunión: la hora no se pregunta, y cambiarla no cierra la charla', () async {
      final r = await di('reunión con Ana mañana en la tarde');
      expect(r, allOf(contains('3 pm'), isNot(contains('¿A qué hora?'))));
      expect(await suenan(), {'Reunión con Ana': (18, 14, 50)});
      await di(m.ultimo.correcciones.first.mensaje);
      expect(await suenan(), {'Reunión con Ana': (18, 15, 50)});
      await di('en el depa de Luis');
      expect((await evento()).ubicacion, 'El depa de Luis');
    });

    test('lo que es manera y no momento se queda como lo dijo', () async {
      await di('acostarme temprano mañana');
      expect((await unica()).titulo, 'Acostarme temprano');
      expect((await unica()).recordarEn, isNull);
      m = MundoVoz(conversa: true);
      await di('gasté 20 saliendo del trabajo');
      expect(m.movs.lista.single.monto, 20);
    });

    test('Deshacer quita la tarea con su aviso', () async {
      await di('llamar al banco mañana en la tarde');
      await m.ultimo.deshacer!.ejecutar();
      expect(await suenan(), isEmpty);
    });

    test('solo el día: la cuenta el resumen de esa mañana', () async {
      await di('mañana llamar al banco');
      expect((await unica()).recordarEn, isNull);
      final r = resumenPlaneado(
        await m.tareas.listar(),
        await m.eventos.listar(),
        fechas.limaAInstante(ahoraBanco),
      );
      // El resumen la nombra (ya no dice "1 tarea" sin decir cuál).
      expect(r[18]!.toLowerCase(), contains('llamar al banco'));
      expect(r[19]!.toLowerCase(), isNot(contains('llamar al banco')));
      // Para hoy, dicho después de las 7 am, ya no queda resumen.
      expect(r.keys, isNot(contains(17)));
    });

    test('recuérdame X mañana: no dice una hora que no avisaría', () async {
      for (final f in [
        'recuérdame llamar al banco mañana',
        'crea tarea llamar al banco mañana',
      ]) {
        m = MundoVoz(conversa: true);
        expect(await di(f), isNot(contains('9 am')), reason: f);
        final v = fechas.ahoraLima((await unica()).venceEn!);
        expect((v.day, v.hour, v.minute), (18, 23, 59), reason: f);
      }
    });
  });

  group('¿dónde es?', () {
    Future<void> hasta() async {
      await di('reunión con Ana el martes a las 3');
      expect(m.ultimo.respuesta, contains('¿Dónde es?'));
    }

    test('sin sentido: pregunta otra vez, una sola, y no lo guarda', () async {
      await hasta();
      expect(await di('qwerty lololo'), contains('¿Dónde es?'));
      await di('bla bla ble');
      expect(m.charla!.abierta, isFalse);
      expect((await evento()).ubicacion, isNull);
      await hasta();
      await di('asdf');
      await di('en el depa de Luis');
      expect((await evento()).ubicacion, 'El depa de Luis');
    });

    test('lo que no suena a lugar se muestra y se quita de un toque', () async {
      await hasta();
      expect(await di('pizarra morada'), contains('no me suena'));
      expect((await evento()).ubicacion, 'Pizarra morada');
      final x = m.ultimo.correcciones.single;
      expect(x.etiqueta, 'Quitar lugar');
      await di(x.mensaje);
      final e = await evento();
      expect(e.ubicacion, isNull);
      expect(e.recordatorioOffsetMin, 10);
    });

    test('un lugar de verdad no molesta', () async {
      for (final l in [
        'en el depa de Luis',
        'donde mi tía',
        'Av. Arequipa 1200',
        'la Bisteca',
        'Starbucks',
        'por zoom',
      ]) {
        m = MundoVoz(conversa: true);
        await hasta();
        await di(l);
        expect(m.ultimo.correcciones, isEmpty, reason: l);
        expect((await evento()).ubicacion, isNotNull, reason: l);
      }
    });
  });

  group('hora que puede ser mañana o noche', () {
    test('pregunta con botones y la respuesta mueve hora y aviso', () async {
      expect(
        await di('reunión con Ana el martes a las 7'),
        contains('¿7 de la mañana o de la noche?'),
      );
      expect(botones(), ['7 de la mañana', '7 de la noche', 'Así está bien']);
      await di('de la noche');
      final e = await evento();
      expect(fechas.ahoraLima(e.iniciaEn).hour, 19);
      expect(e.recordatorioOffsetMin, 10);
    });

    test('con dos respuestas iguales ya no pregunta', () async {
      for (final f in ['Ana el martes', 'Luis el miércoles']) {
        await di('reunión con $f a las 7');
        expect(botones(), contains('7 de la noche'));
        await di('7 de la noche');
        await di('Así está bien');
      }
      final r = await di('reunión con Pepe el jueves a las 7');
      expect(r, isNot(contains('de la mañana o')));
      expect(fechas.ahoraLima((await evento()).iniciaEn).hour, 19);
    });

    test('con pista no pregunta y deja la otra a un toque', () async {
      final r = await di('cena con Ana mañana a las 8');
      expect(r, isNot(contains('de la mañana o')));
      expect(fechas.ahoraLima((await evento()).iniciaEn).hour, 20);
      expect(m.ultimo.correcciones.map((c) => c.etiqueta), contains('8 am'));
      m = MundoVoz(conversa: true);
      expect(
        await di('reunión con Ana el martes a las 7 de la noche'),
        isNot(contains('de la mañana o')),
      );
    });

    test('temprano: pone una hora, sin preguntar, y se puede cambiar', () async {
      expect(
        await di('mañana temprano ir al mercado'),
        allOf(contains('7 am por ahora'), isNot(contains('¿'))),
      );
      expect((await unica()).titulo, 'Ir al mercado');
      await di('mejor a las 6 y media');
      final t = await unica();
      final v = fechas.ahoraLima(t.venceEn!);
      expect((v.day, v.hour, v.minute), (18, 6, 30));
      expect(t.venceEn!.difference(t.recordarEn!).inMinutes, 15);
    });
  });

  group('preguntar', () {
    test('guarda primero y siempre deja salir con Así está bien', () async {
      await di('lavar la ropa');
      expect((await unica()).titulo, 'Lavar la ropa');
      expect(botones(), contains('Así está bien'));
      expect(await di('Así está bien'), contains('Quedó así'));
      expect(botones(), isEmpty);
      expect(m.charla!.abierta, isFalse);
    });

    test('nunca más de tres preguntas por cosa', () async {
      for (final f in [
        'quiero lanzar mi negocio',
        'preparar una presentación',
        'tengo que renovar mi brevete',
        'reunión con mi asesor',
      ]) {
        m = MundoVoz(conversa: true);
        await di(f);
        var n = 0;
        while (botones().isNotEmpty && n < 9) {
          n++;
          await di('no sé');
        }
        expect(n, inInclusiveRange(1, 3), reason: f);
      }
    });

    test('lo que ya viene completo no pregunta nada', () async {
      await di('gasté 15 en taxi');
      expect(m.charla!.abierta, isFalse);
      await di('llamar al banco mañana en la tarde');
      expect(botones(), isEmpty);
      final t = await unica();
      expect(fechas.ahoraLima(t.venceEn!).hour, 15);
      expect(t.venceEn!.difference(t.recordarEn!).inMinutes, 15);
    });

    test('dos veces sin entender: cierra y lo anotado queda', () async {
      await di('lavar la ropa');
      await di('azul');
      await di('pizza');
      expect(m.charla!.abierta, isFalse);
      expect((await unica()).titulo, 'Lavar la ropa');
    });

    test('otra cosa en medio se anota aparte y vuelve a la pregunta', () async {
      await di('comprar un regalo para mi mamá');
      final r = await di('ah y gasté 20 en taxi');
      expect(m.movs.lista.single.monto, 20);
      expect(r, contains('Volviendo a «Comprar un regalo para mi mamá»'));
      await di('el sábado');
      expect(fechas.ahoraLima((await unica()).venceEn!).day, 19);
    });

    test('una respuesta se deshace sin borrar la tarea', () async {
      await di('lavar la ropa');
      await di('el sábado');
      await m.ultimo.deshacer!.ejecutar();
      expect((await unica()).venceEn, isNull);
    });
  });

  test('con el interruptor apagado solo guarda', () async {
    final c = Conversador(
      tareas: m.tareas,
      eventos: m.eventos,
      agenda: () async => throw StateError('no hace falta'),
      almacen: MemAlmacen(),
      encendida: () async => false,
    );
    const base = ChatTurno(
      respuesta: 'Anoté.',
      toolsUsadas: [],
      tablasCambiadas: [],
    );
    final t = await c.empezar(
      const Cosa(tipo: TipoCosa.tarea, titulo: 'Lavar', texto: 'lavar'),
      esEvento: false,
      id: 'x',
      base: base,
      ahora: ahoraBanco,
    );
    expect(identical(t, base), isTrue);
    expect(c.abierta, isFalse);
  });

  test('cosa grande: pasos editables y un rato real en la agenda', () async {
    await di('quiero lanzar mi negocio');
    await di('en tres meses');
    await di('quita el 2');
    await di('sí');
    final t = await unica();
    final pasos = await m.tareas.listarSubtareasDe(t.id);
    expect(pasos, hasLength(2));
    await di(botones().first);
    final b = await unica();
    expect(b.bloqueInicio!.isAfter(fechas.limaAInstante(ahoraBanco)), isTrue);
    expect(b.bloqueFin!.isAfter(b.bloqueInicio!), isTrue);
  });

  group('cerrar a mitad', () {
    test('la pregunta vuelve al abrir, sin repetir la tarea', () async {
      final a = MemAlmacen();
      m = MundoVoz(conversa: true, almacen: a);
      await di('lavar la ropa');
      final otro = MundoVoz(conversa: true, almacen: a);
      otro.tareas.filas.addAll(m.tareas.filas);
      final p = await otro.chat.pendiente();
      expect(p!.respuesta, contains('Lavar la ropa'));
      expect(p.opciones!.opciones, contains('Así está bien'));
      await otro.correr('mañana');
      expect((await otro.tareas.listar()).single.venceEn, isNotNull);
    });

    test('al día siguiente ya no insiste', () async {
      final a = MemAlmacen();
      m = MundoVoz(conversa: true, almacen: a);
      await di('lavar la ropa');
      final otro = MundoVoz(
        conversa: true,
        almacen: a,
        reloj: () => ahoraBanco.add(const Duration(days: 2)),
      );
      otro.tareas.filas.addAll(m.tareas.filas);
      expect(await otro.chat.pendiente(), isNull);
    });
  });

  group('lo aprendido', () {
    final ahora = DateTime.utc(2026, 12, 17, 15);
    var n = 0;
    Habito h(String que, String como, {String? v, int hace = 1, String? t}) =>
        Habito(
          id: '${n++}',
          asunto: Asunto.compra,
          que: que,
          como: como,
          valor: v,
          tareaId: t,
          creado: ahora.subtract(Duration(days: hace, minutes: n)),
        );

    test('la duración espera cinco y usa la del medio', () {
      final l = [
        for (final x in ['30', '30', '45', '240']) h('minutos', 'dato', v: x),
      ];
      expect(Habitos(l, ahora).duracion(Asunto.compra), isNull);
      expect(Habitos(l, ahora).lista().single.seguro, isFalse);
      l.add(h('minutos', 'dato', v: '40'));
      expect(Habitos(l, ahora).duracion(Asunto.compra), 40);
    });

    test('tres saltos seguidos callan la pregunta; olvidar la devuelve', () {
      final l = [for (var i = 0; i < 3; i++) h('tope', 'salto')];
      expect(Habitos(l, ahora).seSalta(Asunto.compra, Pregunta.tope), isTrue);
      final a = Habitos(l, ahora).lista().single;
      l.removeWhere(a.filas.contains);
      expect(Habitos(l, ahora).seSalta(Asunto.compra, Pregunta.tope), isFalse);
    });

    test('lo de hace más de 90 días no cuenta', () {
      final l = [
        for (var i = 0; i < 5; i++) h('minutos', 'dato', v: '30', hace: 91),
      ];
      expect(Habitos(l, ahora).duracion(Asunto.compra), isNull);
    });

    test('sin red se cuenta igual y sube después', () async {
      final r = _Remoto()..cae = true;
      final repo = HabitosRepository(
        remoto: r,
        almacen: MemAlmacen(),
        reloj: () => ahora,
      );
      await repo.anotar(Asunto.compra, 'tope', 'salto');
      expect(await repo.listar(), hasLength(1));
      r.cae = false;
      await repo.sincronizar();
      expect(r.m, hasLength(1));
      await repo.olvidarTodo();
      await repo.sincronizar();
      expect(r.m, isEmpty);
      expect(await repo.listar(), isEmpty);
    });
  });

  group('cómo te fue', () {
    final ahora = DateTime.utc(2026, 12, 17, 20);
    Tarea t(String id, {DateTime? fin, bool hecha = false}) => Tarea(
      id: id,
      titulo: 'Tarea $id',
      completada: hecha,
      creadaEn: DateTime.utc(2026, 12),
      actualizadaEn: DateTime.utc(2026, 12),
      bloqueInicio: fin?.subtract(const Duration(hours: 1)),
      bloqueFin: fin,
    );
    Habito seg(String id, String como, DateTime en) => Habito(
      id: '$id$como$en',
      asunto: Asunto.general,
      que: 'seguimiento',
      como: como,
      tareaId: id,
      creado: en,
    );
    final hace1 = ahora.subtract(const Duration(hours: 1));

    test('solo de lo que tuvo un rato que ya pasó, y lo pendiente antes', () {
      expect(paraPreguntar([t('a')], const [], ahora), isNull);
      expect(
        paraPreguntar(
          [t('a', fin: ahora.add(const Duration(hours: 1)))],
          const [],
          ahora,
        ),
        isNull,
      );
      final s = paraPreguntar(
        [t('a', fin: hace1, hecha: true), t('b', fin: hace1)],
        const [],
        ahora,
      );
      expect(s!.tarea.id, 'b');
      expect(s.hecha, isFalse);
    });

    test('no repite, y para en dos al día', () {
      final ya = ahora.subtract(const Duration(minutes: 5));
      expect(
        paraPreguntar([t('a', fin: hace1)], [seg('a', 'no_pude', ya)], ahora),
        isNull,
      );
      expect(
        paraPreguntar(
          [t('c', fin: hace1)],
          [seg('a', 'listo', ya), seg('b', 'listo', ya)],
          ahora,
        ),
        isNull,
      );
    });

    test('si depende de otro, vuelve a los tres días', () {
      final x = t('a', fin: ahora.subtract(const Duration(days: 4)));
      Habito e(int d) => seg('a', 'espera', ahora.subtract(Duration(days: d)));
      expect(paraPreguntar([x], [e(2)], ahora), isNull);
      expect(paraPreguntar([x], [e(3)], ahora)!.tarea.id, 'a');
    });
  });
}

class _Remoto extends MemHabitos {
  bool cae = false;
  @override
  Future<List<Habito>> listar(DateTime d) =>
      cae ? throw Exception() : super.listar(d);
  @override
  Future<void> subir(List<Habito> f) =>
      cae ? throw Exception() : super.subir(f);
}
