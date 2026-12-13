import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/nutricion/domain/alimento.dart';
import 'package:matix/features/nutricion/domain/ayuda_metas.dart';
import 'package:matix/features/nutricion/domain/perfil.dart';
import 'package:matix/features/nutricion/domain/registro.dart';

void main() {
  final ahora = DateTime.utc(2026, 12, 14, 18); // 13:00 Lima
  final hoy = DateTime.utc(2026, 12, 14);
  Alimento a(
    String id,
    String n,
    double kcal,
    double prot,
    String p,
    double g, {
    bool fav = false,
    List<String> et = const [],
  }) => Alimento(
    id: id,
    nombre: n,
    kcal: kcal,
    proteina: prot,
    favorito: fav,
    etiquetas: et,
    porciones: [Porcion(id: 'p$id', nombre: p, gramos: g)],
  );
  final pollo = a('pollo', 'Pechuga de pollo', 165, 31, '1 filete', 120);
  final yogur = a('yog', 'Yogur griego', 97, 9, '1 vaso', 200, fav: true);
  final pan = a('pan', 'Pan francés', 290, 9, '1 unidad', 35);
  final cat = [pollo, yogur, pan];

  RegistroComida reg(
    String id,
    DateTime en, {
    double kcal = 500,
    double p = 30,
  }) => RegistroComida(
    id: 'r',
    comidoEn: en,
    comida: Comida.almuerzo,
    nombre: id,
    alimentoId: id,
    porcion: id == 'pollo' ? '1 filete' : '',
    macros: Macros(kcal: kcal, proteina: p),
  );

  test('falta proteína: propone de lo tuyo, lo más proteico primero', () {
    final s = sugerenciaProteina(
      proteinaHoy: 60,
      metaProteina: 100,
      historial: [
        reg('pollo', ahora.subtract(const Duration(days: 1))),
        reg('pan', ahora),
      ],
      catalogo: cat,
      ahora: ahora,
    )!;
    expect(s.faltaG, 40);
    // El pan da 3 g en su porción: no entra.
    expect(s.ideas.map((i) => i.atajo.alimento.id), ['pollo', 'yog']);
    expect(
      s.texto,
      'Te faltan 40 g de proteína. Por ejemplo: pechuga de pollo '
      '(1 filete, 37 g) o yogur griego (1 vaso, 18 g).',
    );
  });

  test('falta poco: no molesta', () {
    expect(
      sugerenciaProteina(
        proteinaHoy: 90,
        metaProteina: 100,
        historial: const [],
        catalogo: cat,
        ahora: ahora,
      ),
      isNull,
    );
  });

  test('sin historial ni favoritos: usa proteína alta del catálogo', () {
    final huevo = a(
      'h',
      'Huevo',
      155,
      13,
      '2 unidades',
      100,
      et: ['proteina_alta'],
    );
    final s = sugerenciaProteina(
      proteinaHoy: 0,
      metaProteina: 100,
      historial: const [],
      catalogo: [huevo, pan],
      ahora: ahora,
    )!;
    expect(s.ideas.single.atajo.alimento.id, 'h');
  });

  test('resumen semanal: días cumplidos y promedios', () {
    const metas = MetasNutricion(
      kcal: 2000,
      proteina: 100,
      carbos: 250,
      grasa: 60,
      aguaMl: 2000,
    );
    DateTime dia(int atras) =>
        DateTime.utc(2026, 12, 14 - atras, 17); // mediodía de Lima
    final h = [
      reg('pollo', dia(1), kcal: 2000, p: 100),
      reg('pollo', dia(2), kcal: 1000, p: 50),
      reg('pollo', dia(0), kcal: 3000, p: 10), // hoy: no cuenta
      reg('pollo', dia(9), kcal: 2000, p: 100), // fuera de la semana
    ];
    final r = resumenSemana(h, metas, hoy);
    expect(r.diasRegistrados, 2);
    expect(r.diasCumplidos, 1);
    expect(r.kcalPromedio, 1500);
    expect(
      r.texto(metas),
      'Últimos 7 días: cumpliste 1 de 7. Promedio 1500 de 2000 kcal y 75 de '
      '100 g de proteína (en los 2 días que registraste).',
    );
  });
}
