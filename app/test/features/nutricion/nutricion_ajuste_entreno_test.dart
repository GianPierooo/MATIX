import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/nutricion/domain/ajuste_entreno.dart';
import 'package:matix/features/nutricion/domain/perfil.dart';

void main() {
  const metas = MetasNutricion(
    kcal: 2400,
    proteina: 130,
    carbos: 300,
    grasa: 70,
    aguaMl: 2500,
  );

  test('sin entreno: sin ajuste', () {
    expect(ajusteEntreno(entrena: false, metas: metas), isNull);
    expect(metasConEntreno(metas, null), same(metas));
  });

  test('calistenia 45 min: +270 kcal, +13 g, +500 ml', () {
    final a = ajusteEntreno(
      entrena: true,
      metas: metas,
      minutos: 45,
      titulo: 'Empuje',
    )!;
    expect(a.kcal, 270);
    expect(a.proteina, 13);
    final m = metasConEntreno(metas, a);
    expect(m.kcal, 2670);
    expect(m.proteina, 143);
    expect(m.carbos, 300 + 68);
    expect(m.aguaMl, 3000);
    expect(a.texto, startsWith('Hoy entrenas (Empuje): sumé 270 kcal'));
  });

  test('box es más intenso y se topa en 500', () {
    expect(
      ajusteEntreno(
        entrena: true,
        metas: metas,
        minutos: 30,
        intenso: true,
      )!.kcal,
      270,
    );
    expect(
      ajusteEntreno(
        entrena: true,
        metas: metas,
        minutos: 120,
        intenso: true,
      )!.kcal,
      500,
    );
  });
}
