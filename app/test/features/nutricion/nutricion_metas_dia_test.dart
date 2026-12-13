import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/nutricion/domain/alimento.dart';
import 'package:matix/features/nutricion/domain/metas_dia.dart';
import 'package:matix/features/nutricion/domain/perfil.dart';
import 'package:matix/features/nutricion/domain/registro.dart';
import 'package:matix/features/nutricion/domain/resumen_dia.dart';

void main() {
  const metas = MetasNutricion(
    kcal: 2000,
    proteina: 100,
    carbos: 250,
    grasa: 60,
    aguaMl: 2000,
  );
  final hoy = DateTime.utc(2026, 12, 14);

  /// Un registro al mediodía de Lima (17:00 UTC) del día [d].
  RegistroComida r(DateTime d, double kcal, double prot, {String? id}) =>
      RegistroComida(
        id: 'x',
        comidoEn: DateTime.utc(d.year, d.month, d.day, 17),
        comida: Comida.almuerzo,
        nombre: 'Algo',
        alimentoId: id,
        macros: Macros(kcal: kcal, proteina: prot),
      );

  DateTime menos(int n) => hoy.subtract(Duration(days: n));

  test('racha: cuenta días seguidos cumplidos hasta ayer', () {
    final h = [
      r(menos(1), 2000, 100),
      r(menos(2), 1950, 95),
      r(menos(3), 1200, 100), // kcal fuera de rango: corta
      r(menos(4), 2000, 100),
    ];
    expect(rachaNutricion(h, metas, hoy), 2);
  });

  test('racha: hoy suma si ya cumpliste, y no la rompe si aún no', () {
    final base = [r(menos(1), 2000, 100)];
    expect(rachaNutricion(base, metas, hoy), 1);
    expect(rachaNutricion([...base, r(hoy, 2000, 100)], metas, hoy), 2);
    expect(rachaNutricion([...base, r(hoy, 500, 10)], metas, hoy), 1);
  });

  test('racha: un día sin registrar la corta', () {
    expect(rachaNutricion([r(menos(2), 2000, 100)], metas, hoy), 0);
    expect(textoRacha(0), isNull);
    expect(textoRacha(3), '3 días seguidos cumpliendo tus metas.');
  });

  test('cumplimiento: todo incluye agua y verduras', () {
    final brocoli = Alimento(
      id: 'b',
      nombre: 'Brócoli',
      kcal: 34,
      etiquetas: const ['verduras'],
    );
    final regs = [r(hoy, 2000, 100), r(hoy, 30, 2, id: 'b')];
    final dia = ResumenDia(
      dia: hoy,
      registros: regs,
      agua: [RegistroAgua(id: 'a', registradoEn: hoy, ml: 2000)],
    );
    final c = cumplimientoDia(dia, metas, {'b': brocoli}, metaVerduras: 1);
    expect(c.cumplido, isTrue);
    expect(c.verduras, isTrue);
    expect(c.todo, isTrue);
    final sinAgua = ResumenDia(dia: hoy, registros: regs, agua: const []);
    expect(cumplimientoDia(sinAgua, metas, {}).todo, isFalse);
    expect(verdurasDelDia(regs, {'b': brocoli}), 1);
  });

  test('puntos de la semana: cumplido, sin cumplir y sin registro', () {
    final p = puntosSemana(
      [r(menos(1), 2000, 100), r(menos(2), 800, 20)],
      metas,
      hoy,
    );
    expect(p, hasLength(7));
    expect(p.last.dia, hoy);
    expect(p[5].cumplido, isTrue);
    expect(p[4].cumplido, isFalse);
    expect(p[3].cumplido, isNull);
    expect(inicialDia(hoy), 'L');
  });
}
