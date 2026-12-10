import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/nutricion/domain/peso.dart';
import 'package:matix/features/nutricion/domain/registro.dart';

void main() {
  test('la tendencia suaviza un pico y va en orden de fecha', () {
    final pesos = [
      RegistroPeso(fecha: DateTime.utc(2026, 12, 3), kg: 62),
      RegistroPeso(fecha: DateTime.utc(2026, 12, 1), kg: 60),
      RegistroPeso(fecha: DateTime.utc(2026, 12, 2), kg: 60),
    ];
    final t = tendenciaPeso(pesos);
    expect(t.map((e) => e.fecha.day), [1, 2, 3]);
    expect(t[1].kg, 60);
    expect(t[2].kg, 60.5);
  });

  test('ritmo semanal: null con pocos datos, positivo si sube', () {
    expect(
      ritmoSemanal([RegistroPeso(fecha: DateTime.utc(2026), kg: 60)]),
      isNull,
    );
    final pesos = [
      for (var d = 0; d <= 14; d++)
        RegistroPeso(fecha: DateTime.utc(2026, 11, 1 + d), kg: 60 + d * 0.05),
    ];
    final r = ritmoSemanal(pesos)!;
    expect(r, greaterThan(0.2));
    expect(r, lessThan(0.35));
  });
}
