import 'package:flutter_test/flutter_test.dart';

import 'conversa_medidor.dart';

void main() {
  // Los reservados se midieron a ciegas antes: 73.9, 66.1, 78.3 y 91.0.
  const minimos = {
    'conversa_es': 97.0,
    'conversa_reservado_1': 96.0,
    'conversa_reservado_2': 94.0,
    'conversa_reservado_3': 90.0,
    'conversa_reservado_4': 94.0,
  };
  minimos.forEach((banco, minimo) {
    test('$banco: al menos $minimo %', () {
      final m = medirConversa('../docs/fixtures/$banco.json');
      // ignore: avoid_print
      print('$banco ${m.resumen}\n${m.fallas.join('\n')}');
      expect(m.pct, greaterThanOrEqualTo(minimo));
    });
  });
}
