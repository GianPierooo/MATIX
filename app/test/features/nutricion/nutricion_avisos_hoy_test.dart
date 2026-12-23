import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/hoy/domain/aviso_hoy.dart';
import 'package:matix/features/nutricion/domain/avisos_nutricion.dart';
import 'package:matix/features/nutricion/domain/perfil.dart';

void main() {
  const metas = MetasNutricion(
    kcal: 2200,
    proteina: 140,
    carbos: 250,
    grasa: 70,
    aguaMl: 2800,
  );
  DateTime a(int h) => DateTime(2026, 12, 14, h);

  test('de mañana no avisa nada', () {
    expect(
      avisosNutricion(ahoraLima: a(11), metas: metas, aguaMl: 0, proteina: 0),
      isEmpty,
    );
  });

  test('por la tarde con poca agua avisa con +1 vaso', () {
    final l = avisosNutricion(
      ahoraLima: a(16),
      metas: metas,
      aguaMl: 500,
      proteina: 0,
    );
    expect(l, hasLength(1));
    expect(l.single.id, 'comida:agua');
    expect(l.single.area, AreaAviso.comida);
    expect(l.single.accion, '+1 vaso');
    expect(l.single.detalle, contains('Te faltan 10 vasos'));
  });

  test('si vas al día con el agua no avisa', () {
    expect(
      avisosNutricion(
        ahoraLima: a(16),
        metas: metas,
        aguaMl: 1800,
        proteina: 0,
      ),
      isEmpty,
    );
  });

  test('de noche avisa proteína pendiente si faltan 20 g o más', () {
    final l = avisosNutricion(
      ahoraLima: a(20),
      metas: metas,
      aguaMl: 2800,
      proteina: 100,
    );
    expect(l.single.titulo, 'Te faltan 40 g de proteína');
    expect(
      avisosNutricion(
        ahoraLima: a(20),
        metas: metas,
        aguaMl: 2800,
        proteina: 125,
      ),
      isEmpty,
    );
  });

  test('si nunca anotas agua no te dice a diario que vas bajo', () {
    expect(
      avisosNutricion(
        ahoraLima: a(16),
        metas: metas,
        aguaMl: 0,
        proteina: 200,
        registraAgua: false,
      ),
      isEmpty,
    );
  });
}
