import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/nutricion/domain/alimento.dart';
import 'package:matix/features/nutricion/domain/perfil.dart';
import 'package:matix/features/nutricion/domain/recomendar_comida.dart';
import 'package:matix/features/nutricion/domain/registro.dart';

/// El catálogo real, leído de la semilla de la migración: así el test falla
/// si una combinación nombra algo que no existe.
List<Alimento> catalogoSemilla() {
  final sql = File(
    '../supabase/migrations/0058_nutricion.sql',
  ).readAsStringSync();
  final alimentos = RegExp(
    r"\('([^']+)', '\{[^']*\}', ([\d.]+), ([\d.]+), ([\d.]+), ([\d.]+), "
    r"([\d.]+), '\{([^']*)\}'",
  ).allMatches(sql);
  final porciones = <String, List<Porcion>>{};
  for (final m in RegExp(
    r"\('([^']+)', '([^']+)', (\d+), (\d)\)",
  ).allMatches(sql)) {
    (porciones[m[1]!] ??= []).add(
      Porcion(
        id: '${m[1]}${m[4]}',
        nombre: m[2]!,
        gramos: double.parse(m[3]!),
        orden: int.parse(m[4]!),
      ),
    );
  }
  return [
    for (final m in alimentos)
      Alimento(
        id: m[1]!,
        nombre: m[1]!,
        kcal: double.parse(m[2]!),
        proteina: double.parse(m[3]!),
        carbos: double.parse(m[4]!),
        grasa: double.parse(m[5]!),
        etiquetas: m[7]!.split(','),
        porciones: porciones[m[1]] ?? const [],
      ),
  ];
}

void main() {
  final cat = catalogoSemilla();
  const metas = MetasNutricion.porDefecto;

  List<Recomendacion> pide(
    Momento m, {
    Macros comido = Macros.cero,
    Map<String, Gusto> gustos = const {},
    List<RegistroComida> recientes = const [],
    List<String> pasadas = const [],
    bool entreno = false,
  }) => recomendar(
    momento: m,
    catalogo: cat,
    metas: metas,
    comido: comido,
    gustos: gustos,
    recientes: recientes,
    pasadas: pasadas,
    entreno: entreno,
  );

  test('todo lo que se recomienda existe en el catálogo con su porción', () {
    expect(cat.length, greaterThan(70));
    final nombres = {for (final a in cat) a.nombre: a};
    for (final c in combos) {
      for (final (n, _) in c.partes) {
        expect(nombres[n], isNotNull, reason: '${c.clave}: $n');
        expect(nombres[n]!.porciones, isNotEmpty, reason: n);
      }
    }
    expect({for (final c in combos) c.clave}.length, combos.length);
  });

  test('cada momento tiene al menos 4 opciones y nada frito', () {
    for (final m in Momento.values) {
      final xs = pide(m);
      expect(xs.length, greaterThanOrEqualTo(4), reason: m.name);
      for (final r in xs) {
        expect(
          r.partes.any((p) => p.alimento.etiquetas.contains('frito')),
          isFalse,
        );
      }
    }
  });

  test('las cifras salen del catálogo', () {
    final r = pide(
      Momento.almuerzo,
    ).firstWhere((x) => x.combo.clave == 'lentejas-huevo');
    // 400 g de lentejas con arroz, 1 huevo de 50 g y 150 g de ensalada.
    expect(r.macros.kcal, closeTo(520 + 71.5 + 27, 0.1));
    expect(r.macros.proteina, closeTo(22 + 6.3 + 1.35, 0.1));
    expect(
      r.detalle,
      '1 plato de lentejas con arroz, 1 huevo y 1 plato de ensalada mixta',
    );
  });

  test('se registra tal cual, en la comida que toca', () {
    final r = pide(Momento.despues).first;
    final filas = r.filas(DateTime.utc(2026, 9, 7, 15));
    expect(filas.length, r.partes.length);
    expect(filas.every((f) => f['comida'] == 'snack'), isTrue);
    expect(
      filas.fold<double>(0, (s, f) => s + (f['kcal'] as double)),
      closeTo(r.macros.kcal, 0.5),
    );
  });

  test('plurales que se leen bien', () {
    final r = pide(
      Momento.desayuno,
    ).firstWhere((x) => x.combo.clave == 'pan-huevo');
    expect(r.detalle, '2 panes franceses, 2 huevos y 1 plátano de seda');
  });

  test('primero sale algo económico', () {
    for (final m in Momento.values) {
      expect(pide(m).first.combo.economica, isTrue, reason: m.name);
    }
  });

  test('"Dame otra" recorre todas sin repetir y luego vuelve a empezar', () {
    final pasadas = <String>[];
    final total = pide(Momento.almuerzo).length;
    for (var i = 0; i < total; i++) {
      final r = pide(Momento.almuerzo, pasadas: pasadas).first;
      expect(pasadas, isNot(contains(r.combo.clave)));
      pasadas.add(r.combo.clave);
    }
    expect(
      pide(Momento.almuerzo, pasadas: pasadas).first.combo.clave,
      pasadas.first,
    );
  });

  test('aprende por conteo: sube lo que aceptas y baja lo que pasas', () {
    final antes = pide(Momento.almuerzo);
    final favorita = antes.last.combo.clave;
    final primera = antes.first.combo.clave;
    final luego = pide(
      Momento.almuerzo,
      gustos: {
        favorita: const Gusto(aceptadas: 5),
        primera: const Gusto(descartadas: 8),
      },
    );
    int pos(List<Recomendacion> xs, String c) =>
        xs.indexWhere((r) => r.combo.clave == c);
    expect(pos(luego, favorita), lessThan(pos(antes, favorita)));
    expect(pos(luego, primera), greaterThan(0));
    expect(luego[pos(luego, favorita)].porQue, contains('5 veces'));
  });

  test('no repite lo que comiste estos días', () {
    final primera = pide(Momento.almuerzo).first;
    final luego = pide(
      Momento.almuerzo,
      recientes: [
        RegistroComida(
          id: '1',
          comidoEn: DateTime.utc(2026, 9, 6, 18),
          comida: Comida.almuerzo,
          nombre: primera.partes.first.alimento.nombre,
          macros: Macros.cero,
        ),
      ],
    );
    expect(luego.first.combo.clave, isNot(primera.combo.clave));
  });

  test('si ya comiste bastante, la cena sale más ligera', () {
    double media(List<Recomendacion> xs) =>
        xs.take(2).fold<double>(0, (s, r) => s + r.macros.kcal) / 2;
    expect(
      media(pide(Momento.cena, comido: const Macros(kcal: 2200, proteina: 90))),
      lessThanOrEqualTo(media(pide(Momento.cena))),
    );
    // Pasado de la meta no se rompe ni manda a no comer.
    expect(
      pide(Momento.cena, comido: const Macros(kcal: 4000, proteina: 200)),
      isNotEmpty,
    );
  });

  test('un alimento borrado del catálogo saca solo esa combinación', () {
    final xs = recomendar(
      momento: Momento.almuerzo,
      catalogo: cat.where((a) => a.nombre != 'Lentejas con arroz').toList(),
      metas: metas,
      comido: Macros.cero,
    );
    expect(xs, isNotEmpty);
    expect(xs.any((r) => r.combo.clave == 'lentejas-huevo'), isFalse);
  });

  group('qué momento toca', () {
    Momento? a(
      int h, {
      Set<Comida> ya = const {},
      bool entreno = false,
      bool entrenara = false,
    }) => momentoAhora(
      ahora: DateTime.utc(2026, 9, 7, h),
      registradas: ya,
      entreno: entreno,
      entrenara: entrenara,
    );
    test('por la hora', () {
      expect(a(7), Momento.desayuno);
      expect(a(13), Momento.almuerzo);
      expect(a(20), Momento.cena);
    });
    test('si ya registraste, pasa a la siguiente', () {
      expect(a(9, ya: {Comida.desayuno}), Momento.almuerzo);
      expect(a(20, ya: {Comida.cena}), isNull);
    });
    test('antes y después de entrenar', () {
      expect(a(17, entrenara: true), Momento.antes);
      expect(a(17, entreno: true), Momento.despues);
      expect(a(9, ya: {Comida.desayuno}, entreno: true), Momento.despues);
      // A la hora del desayuno, el desayuno ya repone.
      expect(a(8, entreno: true), Momento.desayuno);
    });
  });
}
