// Dos bancos de correcciones en secuencia, escritos sin ver el código. Lo que
// manda: aprender nunca empeora una frase, y menos un monto, día o persona.
import 'package:flutter_test/flutter_test.dart';

import 'aprender_medidor.dart';
import 'dictado_medidor.dart';

void main() {
  for (final banco in const ['aprender_a', 'aprender_b']) {
    test('$banco: aprende al menos 49 de 51 y no empeora nada', () async {
      final ps = await medirAprender('../docs/fixtures/$banco.json');
      // ignore: avoid_print
      print('$banco ${resumenAprender(ps)}');
      final bien = ps.where((p) => p.con.nota == NotaDictado.bien).length;
      expect(bien, greaterThanOrEqualTo(49), reason: detalleAprender(ps));
      expect(ps.where((p) => p.empeoro), isEmpty, reason: detalleAprender(ps));
    });
  }
}
