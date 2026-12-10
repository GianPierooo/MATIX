import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/nutricion/domain/alimento.dart';
import 'package:matix/features/nutricion/domain/perfil.dart';
import 'package:matix/features/nutricion/domain/plan.dart';
import 'package:matix/features/nutricion/domain/registro.dart';

Alimento _a(
  String nombre,
  double kcal,
  double prot,
  String porcion,
  double g, [
  List<String> et = const [],
]) => Alimento(
  id: nombre,
  nombre: nombre,
  kcal: kcal,
  proteina: prot,
  etiquetas: et,
  porciones: [Porcion(id: 'p$nombre', nombre: porcion, gramos: g)],
);

final catalogo = [
  _a('Lomo saltado con arroz', 147, 5, '1 plato', 450, ['plato', 'frito']),
  _a('Arroz chaufa de pollo', 176, 7, '1 plato', 400, ['plato', 'frito']),
  _a('Seco de pollo con arroz', 129, 7.6, '1 plato', 450, ['plato']),
  _a('Ají de gallina con arroz', 147, 6.5, '1 plato', 400, ['plato']),
  _a('Sopa de pollo', 50, 4, '1 plato', 400, ['plato']),
  _a('Salchipapa', 290, 7, '1 porción', 300, ['frito', 'ultraprocesado']),
  _a('Pan francés', 290, 9, '1 unidad', 35),
  _a('Avena en hojuelas', 389, 17, '1/2 taza', 40, ['integral']),
  _a('Huevo', 143, 12.6, '1 unidad', 50, ['proteina_alta']),
  _a('Queso fresco', 264, 17.5, '1 tajada', 30, ['proteina_alta']),
  _a('Pechuga de pollo cocida', 165, 31, '1 filete', 150, ['proteina_alta']),
  _a('Pescado cocido', 128, 26, '1 filete', 150, ['proteina_alta']),
  _a('Arroz blanco cocido', 115, 2.5, '1 taza', 170),
  _a('Papa sancochada', 87, 1.9, '1 unidad', 150),
  _a('Plátano de seda', 89, 1.1, '1 unidad', 120, ['fruta']),
  _a('Mandarina', 53, 0.8, '1 unidad', 90, ['fruta']),
  _a('Ensalada mixta', 18, 0.9, '1 plato', 150, ['verduras']),
  _a('Maní tostado', 585, 24, '1 puñado', 30, ['grasa_buena']),
];

const metas = MetasNutricion(
  kcal: 2600,
  proteina: 120,
  carbos: 340,
  grasa: 72,
  aguaMl: 2200,
);

final lunes = DateTime.utc(2026, 12, 7);

void main() {
  test('lunesDe', () {
    expect(lunesDe(DateTime.utc(2026, 12, 10)), lunes);
    expect(lunesDe(DateTime.utc(2026, 12, 13)), lunes);
    expect(lunesDe(lunes), lunes);
  });

  test('arma 7 días con las 4 comidas y cerca de la meta', () {
    final filas = generarPlan(lunes: lunes, catalogo: catalogo, metas: metas);
    final fechas = filas.map((f) => f['fecha']).toSet();
    expect(fechas, hasLength(7));
    for (final fecha in fechas) {
      final delDia = filas.where((f) => f['fecha'] == fecha).toList();
      expect(delDia.map((f) => f['comida']).toSet(), {
        'desayuno',
        'almuerzo',
        'cena',
        'snack',
      });
      final kcal = delDia.fold<double>(0, (a, f) => a + (f['kcal'] as double));
      expect(kcal, closeTo(2600, 2600 * 0.15), reason: fecha.toString());
    }
  });

  test('guía del plato: verdura en almuerzo y cena, proteína siempre', () {
    final filas = generarPlan(lunes: lunes, catalogo: catalogo, metas: metas);
    for (final c in ['almuerzo', 'cena']) {
      final dias = filas.where((f) => f['comida'] == c);
      expect(dias.where((f) => f['rol'] == 'verdura'), hasLength(7));
    }
    final desayunos = filas.where((f) => f['comida'] == 'desayuno');
    expect(desayunos.where((f) => f['rol'] == 'proteina'), hasLength(7));
    expect(filas.any((f) => f['nombre'] == 'Salchipapa'), isFalse);
    expect(filas.any((f) => f['nombre'] == 'Sopa de pollo'), isFalse);
  });

  test('no repite almuerzo dos días seguidos y máximo un frito', () {
    final filas = generarPlan(lunes: lunes, catalogo: catalogo, metas: metas);
    final platos = [
      for (final f in filas)
        if (f['rol'] == 'plato') f['nombre'] as String,
    ];
    expect(platos, hasLength(7));
    for (var i = 1; i < platos.length; i++) {
      expect(platos[i], isNot(platos[i - 1]));
    }
    const fritos = {'Lomo saltado con arroz', 'Arroz chaufa de pollo'};
    expect(platos.where(fritos.contains).length, lessThanOrEqualTo(1));
  });

  test('prefiere lo que más comes', () {
    final historial = [
      for (var i = 0; i < 5; i++)
        RegistroComida(
          id: 'r$i',
          comidoEn: DateTime.utc(2026, 12, 1 + i, 13),
          comida: Comida.cena,
          alimentoId: 'Pescado cocido',
          nombre: 'Pescado cocido',
          macros: const Macros(kcal: 190),
        ),
    ];
    final filas = generarPlan(
      lunes: lunes,
      catalogo: catalogo,
      metas: metas,
      historial: historial,
    );
    final cenas = filas.where(
      (f) => f['comida'] == 'cena' && f['rol'] == 'proteina',
    );
    expect(
      cenas.first['nombre'],
      anyOf('Pescado cocido', 'Pechuga de pollo cocida'),
    );
    expect(
      cenas.where((f) => f['nombre'] == 'Pescado cocido').length,
      greaterThanOrEqualTo(3),
    );
  });

  test('desde: no toca los días pasados de la semana', () {
    final filas = generarPlan(
      lunes: lunes,
      catalogo: catalogo,
      metas: metas,
      desde: DateTime.utc(2026, 12, 10),
    );
    expect(filas.map((f) => f['fecha']).toSet(), {
      '2026-12-10',
      '2026-12-11',
      '2026-12-12',
      '2026-12-13',
    });
  });

  test('cantidadPara redondea a media porción entre 0,5 y 3', () {
    final arroz = catalogo.firstWhere((a) => a.nombre == 'Arroz blanco cocido');
    // 1 taza = 195,5 kcal.
    expect(cantidadPara(arroz, 390), 2);
    expect(cantidadPara(arroz, 300), 1.5);
    expect(cantidadPara(arroz, 10), 0.5);
    expect(cantidadPara(arroz, 5000), 3);
  });

  ItemPlan item(Map<String, dynamic> f, String id) =>
      ItemPlan.fromJson({...f, 'id': id});

  test('reemplazoDe cambia por otro del mismo rol con kcal parecidas', () {
    final filas = generarPlan(lunes: lunes, catalogo: catalogo, metas: metas);
    final almuerzo = [
      for (final f in filas.where(
        (f) => f['fecha'] == '2026-12-07' && f['comida'] == 'almuerzo',
      ))
        item(f, 'x${f['orden']}'),
    ];
    final plato = almuerzo.firstWhere((i) => i.rol == RolPlan.plato);
    final r = reemplazoDe(plato, almuerzo, catalogo, const [])!;
    expect(r['nombre'], isNot(plato.nombre));
    expect(r['rol'], 'plato');
    expect(r['kcal'] as double, closeTo(plato.macros.kcal, 400));
  });

  test('ItemPlan: fromJson, porción y filas de registro con copia', () {
    final f = generarPlan(
      lunes: lunes,
      catalogo: catalogo,
      metas: metas,
    ).firstWhere((f) => f['nombre'] == 'Huevo');
    final i = item(f, 'h');
    expect(i.descripcionPorcion, '2 x 1 unidad');
    expect(i.fecha, lunes);
    final filas = filasRegistroDesdePlan([
      i,
    ], comidoEn: DateTime.utc(2026, 12, 7, 13));
    expect(filas.single['nombre'], 'Huevo');
    expect(filas.single['comida'], 'desayuno');
    expect(filas.single['kcal'], 143);
  });

  test('próxima del plan: la comida actual o la siguiente sin marcar', () {
    final filas = generarPlan(
      lunes: lunes,
      catalogo: catalogo,
      metas: metas,
    ).where((f) => f['fecha'] == '2026-12-07').toList();
    final items = [
      for (var k = 0; k < filas.length; k++) item(filas[k], 'i$k'),
    ];
    // 13:00 en Lima: almuerzo.
    final p = proximaDelPlan(items, DateTime(2026, 12, 7, 13))!;
    expect(p.comida, Comida.almuerzo);
    // 21:00 y la cena ya marcada: nada.
    final sinCena = [
      for (final i in items)
        if (i.comida != Comida.cena) i,
    ];
    expect(proximaDelPlan(sinCena, DateTime(2026, 12, 7, 21)), isNull);
  });
}
