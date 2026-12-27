// Dos cosas en un relato y cuentas entre varios que antes se perdían.
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/asistente/entender/acomodar.dart';
import 'package:matix/features/asistente/entender/cosa.dart';
import 'package:matix/features/asistente/entender/dicho.dart';
import 'package:matix/features/asistente/entender/entender.dart';
import 'package:matix/features/asistente/entender/relato.dart';

import 'voz_chat.dart';

void main() {
  List<(String, double?)> abonos(String s) => [
    for (final c in entender(s, ahoraBanco)) (c.tipo.name, c.monto),
  ];

  group('devoluciones a varios', () {
    test('cada quien con su monto', () {
      expect(abonos('le devolví 100 a Ana y 20 a Luis'), [('deuda', 100.0), ('deuda', 20.0)]);
      final os = [for (final c in entender('le devolví 100 a Ana y 20 a Luis', ahoraBanco)) c.orden()!];
      expect([for (final o in os) o.persona], ['Ana', 'Luis']);
    });

    test('en dólares, el segundo también', () {
      final os = [
        for (final c in entender('Gladys me debe 95 dólares y Ernesto 60', ahoraBanco)) c.orden()!,
      ];
      expect([for (final o in os) (o.persona, o.dolares)], [('Gladys', 95.0), ('Ernesto', 60.0)]);
    });
  });

  group('acomodar', () {
    for (final (dicho, queda) in const [
      ('pagué el cable y el teléfono todo junto fueron 129 soles', 'pagué el cable y el teléfono por 129 soles'),
      ('el lavado del carro me lo dejaron a 25', 'el lavado del carro me costó 25'),
      ('Manuel me devolvió los 40 que me debía desde noviembre', 'Manuel me devolvió los 40 que me debía'),
      ('hoy vence la tarjeta tengo que pagar 320 soles', 'pagar la tarjeta 320 soles hoy'),
      ('me quedé sin azúcar tengo que comprar en la tarde', 'tengo que comprar azúcar en la tarde'),
    ]) {
      test(dicho, () => expect(acomodar(dicho, ahoraBanco), queda));
    }

    test('lo que ya está claro no se toca', () {
      for (final s in const [
        'compré pan y leche 20 soles',
        'mañana tengo reunión con Ana a las 3 pm',
        'pagué 90 soles de la cena',
      ]) {
        expect(acomodar(s, ahoraBanco), prepararDicho(s, ahoraBanco));
      }
    });
  });

  test('las dos cosas quedan marcadas', () {
    final r = leerRelato(
      'a ver ya cancelé el recibo de luz y agua vinieron juntos este mes ciento treinta y ocho soles '
      'y mañana tengo que ir a la notaría a firmar y legalizar la carta de mi papá porque él está en Piura',
      ahoraBanco,
    );
    expect(r.fuera, isEmpty);
    expect([for (final c in r.cosas) c.tipo], [TipoCosa.gasto, TipoCosa.tarea]);
    expect(r.cosas.first.monto, 138);
    expect(r.cosas.last.dia, DateTime.utc(2026, 12, 18));
  });

  test('lo que comió y lo que le costó', () {
    final cs = entender('almorcé un menú de 13 soles', ahoraBanco);
    expect([for (final c in cs) c.tipo], [TipoCosa.comida, TipoCosa.gasto]);
    expect(cs.last.monto, 13);
  });

  test('lo que casi compra no se marca', () {
    final r = leerRelato(
      'estaba por comprarme una casaca de 190 soles pero me arrepentí en la caja '
      'al final solo me llevé una correa de 35',
      ahoraBanco,
    );
    expect([for (final (i, c) in r.cosas.indexed) if (!r.fuera.contains(i)) c.monto], isNot(contains(190)));
  });

  test('un espacio antes de la coma no deja «\$1»', () {
    expect(prepararDicho('compré pan , leche y huevos', ahoraBanco), isNot(contains(r'$1')));
  });
}
