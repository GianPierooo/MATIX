import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/nutricion/domain/alimento.dart';
import 'package:matix/features/nutricion/domain/consejos.dart';
import 'package:matix/features/nutricion/domain/perfil.dart';
import 'package:matix/features/nutricion/domain/registro.dart';
import 'package:matix/features/nutricion/domain/resumen_dia.dart';

const metas = MetasNutricion(
  kcal: 2500,
  proteina: 120,
  carbos: 330,
  grasa: 70,
  aguaMl: 2400,
);

Alimento _a(String id, List<String> etiquetas) =>
    Alimento(id: id, nombre: id, kcal: 100, etiquetas: etiquetas);

final cat = {
  for (final a in [
    _a('pollo', ['proteina_alta']),
    _a('ensalada', ['verduras']),
    _a('salchipapa', ['frito', 'ultraprocesado']),
    _a('papas', ['frito']),
    _a('arroz', []),
    _a('platano', ['fruta']),
  ])
    a.id: a,
};

final dia = DateTime.utc(2026, 12, 9);
var _n = 0;

RegistroComida _r(Comida c, String id, double kcal, double prot) =>
    RegistroComida(
      id: 'r${_n++}',
      comidoEn: DateTime.utc(2026, 12, 9, 18),
      comida: c,
      alimentoId: id,
      nombre: id,
      macros: Macros(kcal: kcal, proteina: prot),
    );

ResumenDia _dia(List<RegistroComida> rs, {int agua = 0}) => ResumenDia(
  dia: dia,
  registros: rs,
  agua: [if (agua > 0) RegistroAgua(id: 'a', registradoEn: dia, ml: agua)],
);

void main() {
  test('día vacío no da nota', () {
    final n = notaDelDia(_dia([]), metas, cat);
    expect(n.vacia, isTrue);
    expect(n.sugerencia, isNull);
  });

  test('día completo y bien: sin sugerencia', () {
    final n = notaDelDia(
      _dia([
        _r(Comida.desayuno, 'arroz', 700, 30),
        _r(Comida.almuerzo, 'pollo', 1000, 50),
        _r(Comida.almuerzo, 'ensalada', 50, 2),
        _r(Comida.cena, 'pollo', 700, 40),
      ], agua: 2400),
      metas,
      cat,
    );
    expect(n.fallas, isEmpty);
    expect(n.sugerencia, isNull);
    expect(n.lineas.first, 'Calorías: 2450 de 2500. Llegaste a tu meta.');
    expect(n.lineas, contains('Verduras: 1 vez. Fruta: ninguna vez.'));
  });

  test('poca proteína manda primero y propone huevos con números', () {
    final n = notaDelDia(
      _dia([
        _r(Comida.desayuno, 'arroz', 800, 20),
        _r(Comida.almuerzo, 'salchipapa', 900, 30),
        _r(Comida.cena, 'papas', 700, 50),
      ]),
      metas,
      cat,
    );
    expect(n.fallas.first, Falla.proteina);
    expect(n.fallas, containsAll([Falla.verduras, Falla.fritos, Falla.agua]));
    expect(
      n.sugerencia,
      'Te faltaron 20 g de proteína: mañana suma 4 huevos al desayuno.',
    );
    expect(n.lineas, contains('Fritos o ultraprocesados: 2 veces.'));
  });

  test('mucha proteína faltante pide pollo; comida saltada se lista', () {
    final n = notaDelDia(
      _dia([_r(Comida.almuerzo, 'pollo', 1200, 40)]),
      metas,
      cat,
    );
    expect(n.sugerencia, contains('pechuga de pollo'));
    expect(n.fallas, contains(Falla.kcalBaja));
    expect(n.fallas, contains(Falla.comidaSaltada));
    expect(n.lineas, contains('Sin registrar: desayuno, cena.'));
  });

  test('falla de la semana: la más repetida, empate por prioridad', () {
    expect(fallaDeLaSemana([]), isNull);
    expect(
      fallaDeLaSemana([
        [Falla.agua, Falla.verduras],
        [Falla.verduras],
        [Falla.proteina, Falla.agua],
      ]),
      Falla.verduras,
    );
    expect(
      fallaDeLaSemana([
        [Falla.agua],
        [Falla.proteina],
      ]),
      Falla.proteina,
    );
  });

  test('tip del día: de la falla, estable en el día y cambia al otro', () {
    final t1 = tipDelDia(DateTime.utc(2026, 12, 10), Falla.verduras);
    expect(t1.falla, Falla.verduras);
    expect(tipDelDia(DateTime.utc(2026, 12, 10), Falla.verduras), same(t1));
    expect(
      tipDelDia(DateTime.utc(2026, 12, 11), Falla.verduras),
      isNot(same(t1)),
    );
    expect(tipDelDia(DateTime.utc(2026, 12, 10), null).falla, isNull);
  });

  test('tips: sin emojis ni markdown, y cada falla tiene varios', () {
    final raro = RegExp(
      r'[*_#`]|[\u{1F300}-\u{1FAFF}\u{2600}-\u{27BF}]',
      unicode: true,
    );
    for (final t in tips) {
      expect(raro.hasMatch(t.texto), isFalse, reason: t.texto);
    }
    for (final f in Falla.values) {
      expect(tips.where((t) => t.falla == f).length, greaterThanOrEqualTo(3));
    }
    expect(tips.length, greaterThanOrEqualTo(55));
  });
}
