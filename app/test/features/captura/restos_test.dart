// Hábitos en la hoja, deudas al revés y alarmas del Reloj. La b y la c se
// midieron a ciegas antes de tocar nada con ellas: Asistente_Sin_IA.md, 17.
import 'package:flutter_test/flutter_test.dart';

import 'restos_hoja.dart';

void main() {
  for (final (banco, minimo, silencio) in const [
    ('restos_a', 79, 0),
    ('restos_b', 76, 0),
    ('restos_c', 53, 1),
  ]) {
    testWidgets('$banco: al menos $minimo, en silencio hasta $silencio', (t) async {
      final m = await medirRestos(t, '../docs/fixtures/$banco.json');
      // ignore: avoid_print
      print('$banco ${m.resumen}');
      expect(m.cuantos('bien'), greaterThanOrEqualTo(minimo), reason: m.fallas);
      expect(m.cuantos('silencio'), lessThanOrEqualTo(silencio), reason: m.fallas);
    });
  }
}
