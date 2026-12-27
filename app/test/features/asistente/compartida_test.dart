import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/asistente/entender/compartida.dart';
import 'package:matix/features/asistente/entender/cosa_json.dart';
import 'package:matix/features/asistente/entender/dicho.dart' show prepararDicho;
import 'package:matix/features/asistente/entender/entender.dart';
import 'package:matix/features/asistente/entender/relato.dart';
import 'package:matix/features/finanzas/domain/deudas.dart';
import 'package:matix/features/matix/data/matix_chat_local.dart';

import 'plata_graves_medidor.dart';
import 'voz_chat.dart';

/// "me_deben Luis 50", "debo Rosa 60", "gasto 30".
List<String> _que(List<Cosa> cs) => [
  for (final c in cs)
    if (c.reparto != null)
      '¿reparto ${c.reparto!.total.round()}?'
    else if (c.tipo == TipoCosa.deuda)
      '${c.orden()!.direccion!.api} ${c.orden()!.persona} ${c.orden()!.monto}'
    else
      '${c.tipo.name} ${c.monto ?? c.titulo}',
];

List<String> _lee(String f) => _que(entender(f, ahoraBanco));

void main() {
  test('dicho el reparto, sale una por persona', () {
    const casos = {
      'Luis y Ana me deben 50 cada uno': ['me_deben Luis 50.0', 'me_deben Ana 50.0'],
      'Luis y Ana me deben 100 a medias': ['me_deben Luis 50.0', 'me_deben Ana 50.0'],
      'Luis y Ana me deben 100, Luis 60 y Ana 40': ['me_deben Luis 60.0', 'me_deben Ana 40.0'],
      'entre Ana y yo le debemos 200 a Luis, mitad y mitad': ['debo Luis 100.0'],
      'entre Ana y yo le debemos 200 a Luis, a mí me tocan 80': ['debo Luis 80.0'],
      'pagué 90 de la cena con Ana y Luis a partes iguales': [
        'gasto 30.0', 'me_deben Ana 30.0', 'me_deben Luis 30.0', //
      ],
      'pagué 60 del taxi y Ana me debe la mitad': ['gasto 60.0', 'me_deben Ana 30.0'],
      'le debo a Bruno y a Carla 40 a cada uno': ['debo Bruno 40.0', 'debo Carla 40.0'],
    };
    casos.forEach((f, q) => expect(_lee(f), q, reason: f));
  });

  test('no dicho, no inventa cuánto', () {
    for (final f in [
      'entre Ana y yo le debemos 200 a Luis',
      'Luis y Ana me deben 100',
      'pagué 90 de la cena, somos tres',
      'le presté 100 a Luis y Ana',
      'le debo 80 a Luis y a Ana',
      'pague 60 del regalo entre ana luis y yo',
      'me prestaron 300 mi primo Renzo y mi tía',
    ]) {
      expect(_lee(f), [matches(r'^¿reparto \d+\?$')], reason: f);
    }
  });

  test('lo que no es entre varios sigue como estaba', () {
    const casos = {
      'Comercial Luis y Ana me debe 100': ['me_deben Comercial Luis y Ana 100.0'],
      'mis primos me deben 150': ['me_deben mis primos 150.0'],
      'Luis me debe 40 y Ana 60': ['me_deben Luis 40.0', 'me_deben Ana 60.0'],
      'le presté 100 a Luis y 50 a Ana': ['me_deben Luis 100.0', 'me_deben Ana 50.0'],
      'le presté 100 a Luis y Ana me debe 50': ['me_deben Luis 100.0', 'me_deben Ana 50.0'],
      'Bruno me debe 80 soles del partido y Rocío me debe 25': [
        'me_deben Bruno 80.0', 'me_deben Rocío 25.0', //
      ],
      'gasté 90 en la cena con Ana y Luis': ['gasto 90.0'],
      'pagué 90 de la cena con Ana y Luis y cada uno pagó lo suyo': ['gasto 90.0'],
    };
    casos.forEach(
      (f, q) => expect(
        [for (final x in _lee(f)) x.toLowerCase()],
        [for (final x in q) x.toLowerCase()],
        reason: f,
      ),
    );
  });

  test('los céntimos cuadran con el total', () {
    final cs = entender('Luis, Ana y Beto me deben 100 a partes iguales', ahoraBanco);
    expect(cs, hasLength(3));
    expect(
      cs.fold<double>(0, (a, c) => a + c.orden()!.monto!),
      closeTo(100, .001),
    );
  });

  test('se guarda a medias y vuelve igual', () {
    final c = entender('pagué 90 de la cena, somos tres', ahoraBanco).single;
    final v = cosaDeJson(
      jsonDecode(jsonEncode(cosaAJson(c))) as Map<String, dynamic>,
    );
    expect(_que(repartir(v, v.reparto!.iguales!)), _que(repartir(c, c.reparto!.iguales!)));
  });

  group('en el chat', () {
    late MundoVoz m;
    setUp(() => m = MundoVoz(conversa: true, conFijos: false, confirma: true));
    Future<String> di(String x) async =>
        (await m.chat.enviar(historial: const [], mensaje: x)).respuesta;

    test('pregunta, no guarda con un "sí" y guarda al contestar', () async {
      expect(await di('Luis y Ana me deben 100'), contains('¿son entre todos'));
      expect(await di('sí'), contains('¿son entre todos'));
      expect(await di(MatixChatLocal.guardarTarjeta), contains('Todavía no'));
      expect(await guardado(m), isEmpty);
      expect(await di('50 cada uno'), contains('Ana te debe, S/ 50.00'));
      await di('sí');
      expect([
        for (final h in await guardado(m)) '${h['persona']} ${h['monto']}',
      ], unorderedEquals(['Luis 50.0', 'Ana 50.0']));
      expect(m.tarjeta.actual, isNull);
    });

    test('la parte que me toca', () async {
      await di('entre Ana y yo le debemos 200 a Luis');
      await di('a mí me tocan 80');
      await di('sí');
      final h = (await guardado(m)).single;
      expect([h['persona'], h['monto'], h['sentido']], ['Luis', 80.0, 'debo']);
    });

    test('nadie me debe: queda el gasto entero', () async {
      await di('pagué 90 de la cena, somos tres');
      await di('Nadie me debe');
      await di('sí');
      final h = (await guardado(m)).single;
      expect([h['tipo'], h['monto']], ['gasto', 90.0]);
    });

    test('sin nombres los pregunta y mientras tanto guarda lo demás', () async {
      await di('pagué 90 de la cena, somos tres');
      expect(await di('30 cada uno'), contains('¿Quiénes te deben'));
      expect(await di('sí'), contains('¿Quiénes te deben'));
      expect([for (final h in await guardado(m)) h['tipo']], ['gasto']);
      await di('Luis y Ana');
      await di('sí');
      expect((await guardado(m)).where((h) => h['tipo'] == 'deuda'), hasLength(2));
    });

    test('un "no" la descarta sin guardar nada', () async {
      await di('Luis y Ana me deben 100');
      await di('no');
      expect(await guardado(m), isEmpty);
      expect(m.tarjeta.actual, isNull);
    });
  });

  test('una lista de nombres tras "íbamos" o "estábamos" también es de varios', () async {
    for (final (f, cuantos) in [
      ('pagué 65 soles del taxi íbamos brenda gustavo y yo', 3),
      ('yapeé la pizza 94 soles estábamos ruth césar pamela y yo', 4),
    ]) {
      final m = MundoVoz(conversa: true, conFijos: false, confirma: true);
      await m.chat.enviar(historial: const [], mensaje: f);
      expect(m.tarjeta.actual, isNotNull, reason: f);
      expect(entender(f, ahoraBanco).single.reparto?.entre, cuantos, reason: f);
    }
  });

  test('lo que se perdía: el "ni" del motivo, "50 a mí" y dos montos', () async {
    expect(
      entender('tengo que comprar papa que en la casa ya no hay ni para la cena', ahoraBanco).single.tipo,
      TipoCosa.tarea,
    );
    expect(entender('no tengo ni un sol', ahoraBanco).single.tipo, TipoCosa.charla);
    expect(prepararDicho('efraín 50 a mí me tocan 80', ahoraBanco), contains('50 a mí'));
    final m = MundoVoz(conversa: true, conFijos: false, confirma: true);
    await m.chat.enviar(
      historial: const [],
      mensaje: 'compré un cargador 40 soles 45 soles perdón y también unos audífonos a veinticinco',
    );
    expect(m.tarjeta.actual, isNotNull);
  });

  group('dos cosas en un mismo trozo de un relato', () {
    test('las separa', () {
      const casos = {
        'pagué 80 de luz y mañana llamo al gasfitero': 2,
        'gasté 20 en taxi y 15 en almuerzo': 2,
        'le escribí a mi prima y el viernes llevar los papeles': 2,
        'pagué la entrada 22 y la canchita 19': 2,
      };
      casos.forEach((f, k) => expect(partirRelato(f, ahoraBanco), hasLength(k), reason: f));
    });

    test('lo que es una sola cosa queda entero', () {
      for (final f in [
        'compré pan y leche 20 soles',
        'pagué 120 de luz y internet',
        'gasté 45 en arroz y azúcar para la casa',
        'comí arroz y 2 huevos',
      ]) {
        expect(partirRelato(f, ahoraBanco), hasLength(1), reason: f);
      }
    });

    test('"ayer" vale para lo que se gastó ahí', () {
      final r = leerRelato(
        'ayer fui al mercado con mi hermana y compré pan y leche, gasté 30, y '
        'de paso recogí la ropa de la lavandería, el sábado llevo el carro al '
        'taller',
        ahoraBanco,
      );
      final g = r.cosas.firstWhere((c) => c.monto == 30);
      expect(g.dia, DateTime.utc(2026, 12, 16));
      expect(r.cosas.any((c) => c.dia == DateTime.utc(2026, 12, 19)), isTrue);
    });
  });
}
