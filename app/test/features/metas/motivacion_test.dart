// Datos inventados: nada de lo que Gian escribe en sus porqués va a tests.
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/metas/domain/motivacion.dart';

Porque p(
  String id, {
  TipoPorque tipo = TipoPorque.porque,
  bool plata = false,
  String? meta,
  String? fin,
}) => Porque(
  id: id,
  texto: 'Texto de prueba $id',
  tipo: tipo,
  sobrePlata: plata,
  metaId: meta,
  finMetaId: fin,
);

DateTime d(int dia) => DateTime.utc(2026, 12, dia);

void main() {
  group('motivacionDelDia', () {
    test('sin porqués, una del banco y cambia cada día', () {
      final a = motivacionDelDia(const [], d(1));
      final b = motivacionDelDia(const [], d(2));
      expect(a.esPropia, isFalse);
      expect(kBancoMotivacion, contains(a.texto));
      expect(a.texto, isNot(b.texto));
      expect(a.etiqueta, 'Para hoy');
    });

    test('con 3 o más, solo los suyos y nunca repite seguido', () {
      final l = [p('a'), p('b'), p('c', tipo: TipoPorque.noQuiero)];
      String? antes;
      final vistos = <String>{};
      for (var i = 1; i <= 30; i++) {
        final m = motivacionDelDia(l, d(i));
        expect(m.esPropia, isTrue);
        expect(m.texto, isNot(antes));
        antes = m.texto;
        vistos.add(m.porqueId!);
      }
      expect(vistos, {'a', 'b', 'c'});
    });

    test('con 1 o 2, intercala uno suyo y una del banco', () {
      final l = [p('a')];
      final dias = [for (var i = 1; i <= 6; i++) motivacionDelDia(l, d(i))];
      for (var i = 1; i < dias.length; i++) {
        expect(dias[i].esPropia, isNot(dias[i - 1].esPropia));
        expect(dias[i].texto, isNot(dias[i - 1].texto));
      }
      expect(dias.where((m) => m.esPropia).length, 3);
    });

    test('es estable dentro del mismo día', () {
      final l = [p('a'), p('b'), p('c')];
      expect(
        motivacionDelDia(l, DateTime.utc(2026, 12, 5, 7)).texto,
        motivacionDelDia(l, DateTime.utc(2026, 12, 5, 23)).texto,
      );
    });

    test('etiqueta y pose según el tipo', () {
      final m = motivacionDelDia([
        p('a', tipo: TipoPorque.noQuiero),
        p('b', tipo: TipoPorque.noQuiero),
        p('c', tipo: TipoPorque.noQuiero),
      ], d(3));
      expect(m.etiqueta, 'Lo que no quieres volver a vivir');
      expect(m.gesto, TipoPorque.noQuiero.gesto);
    });

    test('el banco no tiene emojis ni markdown', () {
      for (final f in kBancoMotivacion) {
        expect(f, isNot(contains('*')));
        expect(
          RegExp(r'[\u{1F300}-\u{1FAFF}]', unicode: true).hasMatch(f),
          isFalse,
        );
      }
    });
  });

  test('porquesDeMeta: ligados y los de plata', () {
    final l = [
      p('a', meta: 'm1'),
      p('b', fin: 'f1'),
      p('c', plata: true),
      p('d'),
    ];
    expect(porquesDeMeta(l, metaId: 'm1').map((x) => x.id), ['a']);
    expect(porquesDeMeta(l, finMetaId: 'f1', esPlata: true).map((x) => x.id), [
      'b',
      'c',
    ]);
    expect(porquesDeMeta(l, finMetaId: 'f2', esPlata: true).map((x) => x.id), [
      'c',
    ]);
  });

  group('leerOrdenPorque', () {
    test('anota una motivación', () {
      final o = leerOrdenPorque('Anota una motivación: hoy sí se puede');
      expect(o!.texto, 'Hoy sí se puede');
      expect(o.tipo, TipoPorque.frase);
      expect(o.sobrePlata, isFalse);
    });

    test('por qué quiero el dinero, conserva tildes y mayúsculas', () {
      final o = leerOrdenPorque('por qué quiero el dinero: para ayudar a Ana');
      expect(o!.texto, 'Para ayudar a Ana');
      expect(o.tipo, TipoPorque.porque);
      expect(o.sobrePlata, isTrue);
    });

    test('lo que no quiero volver a vivir', () {
      final o = leerOrdenPorque(
        'Matix, anota lo que no quiero volver a vivir: quedarme sin nada',
      );
      expect(o!.tipo, TipoPorque.noQuiero);
      expect(o.texto, 'Quedarme sin nada');
    });

    test('anota un porqué, sin dos puntos y con comillas', () {
      final o = leerOrdenPorque('apunta un porqué "mi familia"');
      expect(o!.texto, 'Mi familia');
      expect(o.tipo, TipoPorque.porque);
    });

    test('sin texto o sin orden, null', () {
      expect(leerOrdenPorque('anota una motivación:'), isNull);
      expect(leerOrdenPorque('anota comprar pan'), isNull);
      expect(leerOrdenPorque('porque quiero dormir'), isNull);
    });
  });

  test('pidenMotivacion', () {
    for (final f in [
      'dame mi motivación',
      'Dame una motivación del día',
      'motívame',
      'mi motivación de hoy',
      'dime mis porqués',
      'Oye Matix, dame mi motivación?',
    ]) {
      expect(pidenMotivacion(f), isTrue, reason: f);
    }
    for (final f in ['anota una motivación: algo', 'dame mi saldo']) {
      expect(pidenMotivacion(f), isFalse, reason: f);
    }
  });
}
