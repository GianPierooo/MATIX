import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/asistente/entender/cosa.dart';
import 'package:matix/features/asistente/entender/entender.dart';
import 'package:matix/features/finanzas/domain/deudas.dart';

import 'voz_chat.dart';

/// Otras formas de decir lo mismo sobre una deuda.
void main() {
  List<(String, double, DireccionDeuda)> deudas(String t) => [
    for (final c in entender(t, ahoraBanco))
      if (c.deuda != null) (c.deuda!.persona, c.monto!, c.deuda!.direccion!),
  ];
  const meDeben = DireccionDeuda.meDeben;

  for (final (dicho, espera) in [
    ('Valeria Ronald y Milena tienen que darme 40 soles por cabeza', [('Valeria', 40.0), ('Ronald', 40.0), ('Milena', 40.0)]),
    ('está debiéndome Leonardo 75 y Mónica 90', [('Leonardo', 75.0), ('Mónica', 90.0)]),
    ('cada uno de los mellizos Lucas y Adrián me debe 15 soles', [('Lucas', 15.0), ('Adrián', 15.0)]),
    ('cada una de las gemelas Brenda y Ximena me debe 20 soles', [('Brenda', 20.0), ('Ximena', 20.0)]),
  ]) {
    test(dicho, () {
      expect(deudas(dicho), [for (final (q, m) in espera) (q, m, meDeben)]);
    });
  }

  test('devolverle a varios no es un gasto', () {
    for (final t in [
      'a Hugo le regresé 48 soles y a Perla le regresé 105',
      'ya saldé lo que debía con Emilio 200 soles y con Greta 60',
      'ya les devolví la plata a Iker 60 y a Luzmila 15',
    ]) {
      final cs = entender(t, ahoraBanco);
      expect(cs, hasLength(2), reason: t);
      expect(cs.any((c) => c.tipo == TipoCosa.gasto), isFalse, reason: '$t: $cs');
    }
  });

  test('Lucas es una persona y las lucas son soles', () {
    expect(entender('gasté 20 lucas en taxi', ahoraBanco).single.monto, 20);
    expect(entender('llamar a Lucas mañana', ahoraBanco).single.titulo, contains('Lucas'));
  });

  test('lo que no se compró no se anota', () {
    final cs = entender(
      'me ofrecieron un parlante en 140 soles pero no lo compré lo que sí me llevé fue un cargador de 20',
      ahoraBanco,
    );
    expect(cs.single.monto, 20);
  });

  test('la corrección del monto manda', () {
    final cs = entender('gasté 85 soles en el veterinario no mentira fueron 95', ahoraBanco);
    expect(cs.single.monto, 95);
  });
}
