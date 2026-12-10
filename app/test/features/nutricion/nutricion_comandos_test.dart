import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/nutricion/domain/alimento.dart';
import 'package:matix/features/nutricion/domain/comandos_nutricion.dart';
import 'package:matix/features/nutricion/domain/registro.dart';

Alimento _a(
  String id,
  String nombre,
  List<String> sin, [
  List<Porcion> porciones = const [],
]) => Alimento(
  id: id,
  nombre: nombre,
  kcal: 100,
  sinonimos: sin,
  porciones: porciones,
);

final _catalogo = [
  _a(
    'lomo',
    'Lomo saltado con arroz',
    ['lomo'],
    [const Porcion(id: 'p', nombre: '1 plato', gramos: 450)],
  ),
  _a('ayc', 'Arroz con pollo', []),
  _a(
    'arroz',
    'Arroz blanco cocido',
    ['arroz'],
    [
      const Porcion(id: 't', nombre: '1 taza', gramos: 170),
      const Porcion(id: 'pl', nombre: '1 plato', gramos: 250, orden: 1),
    ],
  ),
  _a('pan', 'Pan francés', ['pan', 'pan de mesa']),
  _a('pani', 'Pan integral', ['pan de molde integral']),
  _a('panch', 'Pan con chicharrón', []),
  _a('palta', 'Palta', ['aguacate']),
  _a('huevo', 'Huevo', ['huevos']),
  _a('manz', 'Manzana', []),
  _a('ceviche', 'Ceviche de pescado', ['cebiche', 'ceviche']),
  _a('leche', 'Leche entera', ['leche']),
  _a('ley', 'Leche evaporada', ['leche de tarro']),
];

void main() {
  group('detectar', () {
    test('comidas con verbo', () {
      final o = detectarNutricion('Almorcé lomo saltado') as OrdenComer;
      expect(o.comida, Comida.almuerzo);
      expect(o.items.single.consulta, 'lomo saltado');

      final d = detectarNutricion('desayuné 2 panes con palta') as OrdenComer;
      expect(d.comida, Comida.desayuno);
      expect(d.items.single.consulta, 'pan con palta');
      expect(d.items.single.cantidad, 2);

      final c = detectarNutricion('me comí una manzana') as OrdenComer;
      expect(c.comida, isNull);
      expect(c.items.single.consulta, 'manzana');
    });

    test('varios alimentos, unidades y comida dicha', () {
      final o =
          detectarNutricion(
                'comí de cena un plato y medio de arroz, 2 huevos y palta',
              )
              as OrdenComer;
      expect(o.comida, Comida.cena);
      expect(o.items.map((i) => i.consulta), ['arroz', 'huevo', 'palta']);
      expect(o.items[0].cantidad, 1.5);
      expect(o.items[0].unidad, 'plato');
      expect(o.items[1].cantidad, 2);
    });

    test('lo mismo que ayer', () {
      final o = detectarNutricion('cené lo mismo que ayer') as OrdenComer;
      expect(o.mismoQueAyer, isTrue);
      expect(o.comida, Comida.cena);
    });

    test('agua', () {
      expect((detectarNutricion('tomé 2 vasos de agua') as OrdenAgua).vasos, 2);
      expect((detectarNutricion('un vaso de agua') as OrdenAgua).vasos, 1);
      expect((detectarNutricion('agua 500') as OrdenAgua).ml, 500);
      expect((detectarNutricion('tomé agua') as OrdenAgua).vasos, 1);
      expect(
        (detectarNutricion('me tomé 1 litro de agua') as OrdenAgua).ml,
        1000,
      );
    });

    test('un vaso de leche no es agua', () {
      final o = detectarNutricion('tomé un vaso de leche') as OrdenComer;
      expect(o.items.single.consulta, 'leche');
      expect(o.items.single.unidad, 'vaso');
    });

    test('peso', () {
      expect((detectarNutricion('peso 63,5') as OrdenPeso).kg, 63.5);
      expect((detectarNutricion('hoy pesé 63 y medio') as OrdenPeso).kg, 63.5);
      expect((detectarNutricion('mi peso es 64 kilos') as OrdenPeso).kg, 64);
      expect(detectarNutricion('peso 5'), isNull);
    });

    test('consultas', () {
      for (final f in [
        '¿Cuánto llevo hoy?',
        'cuántas calorías llevo',
        'cómo voy con la comida',
        'qué comí hoy',
      ]) {
        expect(detectarNutricion(f), isA<OrdenConsulta>(), reason: f);
      }
    });

    test('lo que no es de nutrición pasa de largo', () {
      for (final f in [
        'crea tarea comprar pan mañana',
        'qué tareas tengo hoy',
        'anota: idea',
        'hola',
        'comí',
      ]) {
        expect(detectarNutricion(f), isNull, reason: f);
      }
    });
  });

  group('resolver en el catálogo', () {
    Resolucion res(String q, {double c = 1, String? u}) =>
        resolverItem(ItemDicho(q, cantidad: c, unidad: u), _catalogo);

    test('sinónimo exacto gana', () {
      final r = res('pan') as Resuelto;
      expect(r.items.single.alimento.id, 'pan');
      expect((res('arroz') as Resuelto).items.single.alimento.id, 'arroz');
      expect((res('cebiche') as Resuelto).items.single.alimento.id, 'ceviche');
    });

    test('plato compuesto entero antes que partirlo', () {
      expect(
        (res('arroz con pollo') as Resuelto).items.single.alimento.id,
        'ayc',
      );
      expect(
        (res('pan con chicharron') as Resuelto).items.single.alimento.id,
        'panch',
      );
    });

    test('si no existe junto, parte en "con"', () {
      final r = res('pan con palta', c: 2) as Resuelto;
      expect(r.items.map((i) => i.alimento.id), ['pan', 'palta']);
      expect(r.items.first.cantidad, 2);
      expect(r.items.last.cantidad, 1);
    });

    test('la unidad dicha elige la porción', () {
      final r = res('arroz', u: 'plato') as Resuelto;
      expect(r.items.single.porcion.nombre, '1 plato');
      final t = res('arroz') as Resuelto;
      expect(t.items.single.porcion.nombre, '1 taza');
    });

    test('dudoso y no encontrado', () {
      expect(res('leche de'), isA<Resolucion>());
      expect(res('pizza hawaiana'), isA<NoEncontrado>());
    });
  });
}
