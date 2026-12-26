// Cuánto confía Matix en lo que entendió, y qué hace con cada nivel: guarda,
// lo muestra antes o lo deja por revisar sin inventar.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/asistente/aprendizaje/aprendizaje_repository.dart';
import 'package:matix/features/asistente/entender/confianza.dart';
import 'package:matix/features/asistente/entender/cosa.dart';
import 'package:matix/features/asistente/entender/entender.dart';
import 'package:matix/features/asistente/entender/por_confirmar.dart';
import 'package:matix/features/asistente/entender/relato.dart';
import 'package:matix/features/matix/data/matix_chat_local.dart';

import 'voz_chat.dart';

Confianza _de(String s) => confianzaDe(s, entender(s, ahoraBanco), ahoraBanco);

const historia =
    'fui al mercado y gasté 35 en verduras después mi tía dijo que el arroz '
    'costaba 90 pero no compró nada y mañana tengo que llamar al gasfitero '
    'porque gotea el caño';

void main() {
  group('confianza', () {
    for (final s in const [
      'gasté 15 en taxi',
      'cita con el dentista mañana a las 5',
      'comprar pan y leche',
      'recuérdame llamar a mi tía el sábado',
      'ponme alarma a las 6 y media',
    ]) {
      test('alta: $s', () => expect(_de(s).alta, isTrue, reason: '${_de(s)}'));
    }
    test('"siento ochenta y nueve" es 189', () {
      expect(entender('me compré unas zapatillas a siento ochenta y nueve', ahoraBanco).single.orden()?.monto ?? entender('me compré unas zapatillas a siento ochenta y nueve', ahoraBanco).single.monto, 189);
    });
    for (final s in const [
      'entraron 300 dólares por las fotos',
      'me pasó veinte soles Jimena',
      'me pagaron 500 y guardé 100 para la moto',
      'mi primo gastó 300 en una bici',
      'casi compro un televisor de 900 pero no pagué',
      'me costó como ochenta y',
    ]) {
      test('no alta: $s', () => expect(_de(s).alta, isFalse, reason: '${_de(s)}'));
    }

    test('plata que solo se menciona no es suya', () {
      expect(soloMencionaPlata('mi primo gastó 300 en una bici', ahoraBanco), isTrue);
      expect(soloMencionaPlata('gasté 300 en una bici', ahoraBanco), isFalse);
    });

    test('un saludo no trae nada que guardar', () {
      expect(traeAlgo('hola qué tal', ahoraBanco), isFalse);
      expect(traeAlgo('la cuota esa de 270 sigue ahí', ahoraBanco), isTrue);
    });
  });

  group('relato', () {
    test('marca lo seguro y señala lo que no entendió', () {
      expect(esRelato(historia), isTrue);
      final r = leerRelato(historia, ahoraBanco);
      final marcadas = [
        for (final (i, c) in r.cosas.indexed) if (!r.fuera.contains(i)) c,
      ];
      expect(
        marcadas.where((c) => c.tipo == TipoCosa.gasto).map((c) => c.orden()?.monto ?? c.monto),
        [35],
      );
      expect(marcadas.any((c) => c.titulo.contains('gasfitero')), isTrue);
      expect(marcadas.any((c) => c.texto.contains('90')), isFalse);
      expect(r.sueltos.join(' '), contains('90'));
    });

    test('una lista larga pero ordenada va marcada completa', () {
      final r = leerRelato(
        'lunes gimnasio a las 6 de la mañana martes dentista a las 5 '
        'miércoles cena con mis suegros a las 8 de la noche y jueves descanso',
        ahoraBanco,
      );
      expect(r.cosas, hasLength(4));
      expect(r.fuera, isEmpty);
      expect(r.sueltos, isEmpty);
    });
  });

  group('en el chat', () {
    test('la historia no guarda nada hasta marcar; lo no entendido queda en Apuntes', () async {
      final m = MundoVoz(conversa: true, conFijos: false);
      m.ultimo = await m.chat.enviar(historial: const [], mensaje: historia);
      expect(m.movs.lista, isEmpty);
      expect(m.ultimo.respuesta, contains('No entendí: «'));
      await m.chat.enviar(historial: const [], mensaje: MatixChatLocal.guardarTarjeta);
      expect(m.movs.lista.single.monto, 35);
      expect(m.apuntes.single, startsWith('Por revisar: '));
      expect(m.tarjeta.actual, isNull);
    });

    test('desmarcar algo no lo guarda', () async {
      final m = MundoVoz(conversa: true, conFijos: false);
      await m.chat.enviar(historial: const [], mensaje: historia);
      final p = m.tarjeta.actual!;
      await m.tarjeta.marcar(p.cosas.indexWhere((c) => c.tipo == TipoCosa.gasto), false);
      await m.chat.enviar(historial: const [], mensaje: MatixChatLocal.guardarTarjeta);
      expect(m.movs.lista, isEmpty);
      expect((await m.tareas.listar()).single.titulo, contains('gasfitero'));
    });

    test('sin nada marcado no guarda y lo dice', () async {
      final m = MundoVoz(conversa: true, conFijos: false);
      await m.chat.enviar(historial: const [], mensaje: historia);
      for (var i = 0; i < m.tarjeta.actual!.cosas.length; i++) {
        await m.tarjeta.marcar(i, false);
      }
      m.ultimo = await m.chat.enviar(historial: const [], mensaje: MatixChatLocal.guardarTarjeta);
      expect(m.ultimo.respuesta, contains('no guardé nada'));
      expect(m.movs.lista, isEmpty);
      expect(m.tarjeta.actual, isNotNull);
    });

    test('lo que no se entiende queda tal cual y lo dice', () async {
      final m = MundoVoz(conversa: true, conFijos: false);
      const s = 'abono de 640 de la comisión de ventas';
      m.ultimo = await m.chat.enviar(historial: const [], mensaje: s);
      expect(m.apuntes.single, 'Por revisar: $s');
      expect(m.ultimo.respuesta, contains('Por revisar'));
      expect(m.ultimo.deshacer, isNotNull);
    });

    test('la plata de otro no se anota sola', () async {
      final m = MundoVoz(conversa: true, conFijos: false);
      await m.chat.enviar(historial: const [], mensaje: 'mi primo gastó 300 en una bici');
      expect(m.movs.lista, isEmpty);
    });
  });

  group('se recuerda en el teléfono', () {
    test('con lo desmarcado y lo no entendido', () {
      final r = leerRelato(historia, ahoraBanco);
      final p = PorConfirmar(historia, r.cosas, fuera: {0}, sueltos: r.sueltos, relato: true);
      final q = PorConfirmar.fromJson(
        jsonDecode(jsonEncode(p.toJson())) as Map<String, dynamic>,
      );
      expect(q.fuera, {0});
      expect(q.sueltos, r.sueltos);
      expect(q.relato, isTrue);
      expect(q.marcadas, hasLength(r.cosas.length - 1));
    });

    test('una tarjeta guardada por la versión anterior se lee toda marcada', () {
      final j = PorConfirmar('x', entender('comprar pan', ahoraBanco)).toJson();
      expect(j.keys, ['original', 'cosas']);
      expect(PorConfirmar.fromJson(j).marcadas, hasLength(1));
    });

    test('juntar dos tarjetas y sacar una no mueve las marcas', () {
      Cosa c(String s) => entender(s, ahoraBanco).single;
      final p = PorConfirmar('a', [c('comprar pan'), c('gasté 5 en pan')], fuera: const {1})
          .mas(PorConfirmar('b', [c('gasté 9 en taxi')], fuera: const {0}));
      expect(p.fuera, {1, 2});
      expect(p.con([null, p.cosas[1], p.cosas[2]]).fuera, {0, 1});
    });
  });

  test('una cosa que se tragó a la siguiente no va marcada', () {
    const s = 'me compré un libro de segunda por 18 soles está un poco subrayado '
        'pero no importa lo empiezo esta noche y mi hermana me debe todavía 15 '
        'soles del último que le conseguí';
    final r = leerRelato(s, ahoraBanco);
    final i = r.cosas.indexWhere((c) => c.monto == 18);
    expect(r.fuera, contains(i), reason: '${r.cosas}');
    expect(r.sueltos.join(), contains('lo empiezo'));
  });

  test('un gasto de un día ya pasado "para mi hijo" no es algo por pagar', () async {
    final m = MundoVoz(conversa: true, conFijos: false, confirma: true);
    await m.chat.enviar(
      historial: const [],
      mensaje: 'el lunes gasté noventa en zapatillas para mi hijo',
    );
    expect(m.movs.lista.single.monto, 90);
    expect(m.tarjeta.actual, isNull);
  });

  test('un gasfitero a las nueve es de la mañana; otra cosa se pregunta', () async {
    for (final (s, pregunta) in const [
      ('recuérdame mañana a las nueve llamar al gasfitero', false),
      ('recuérdame mañana a las nueve llamar a Rosa', true),
    ]) {
      final m = MundoVoz(conversa: true, conFijos: false, confirma: true);
      final t = await m.chat.enviar(historial: const [], mensaje: s);
      expect((await m.tareas.listar()).length, 1, reason: s);
      expect(t.respuesta.contains('de la noche?'), pregunta, reason: t.respuesta);
    }
  });

  test('en pausa no usa ni aprende; lo enseñado a propósito sí queda', () async {
    var pausa = false;
    final r = AprendizajeRepository(
      remoto: MemAprendizaje(),
      almacen: MemAlmacen(),
      enPausa: () => pausa,
    );
    await r.aprender(TipoAlias.termino, 'dentsta', 'dentista');
    pausa = true;
    expect(await r.alias(TipoAlias.termino, 'dentsta'), isNull);
    await r.aprender(TipoAlias.termino, 'solita', 'sola');
    await r.aprender(TipoAlias.termino, 'gimena', 'Jimena', suma: 2);
    pausa = false;
    expect(await r.alias(TipoAlias.termino, 'solita'), isNull);
    expect(await r.alias(TipoAlias.termino, 'gimena'), 'Jimena');
    expect(await r.alias(TipoAlias.termino, 'dentsta'), 'dentista');
  });
}
