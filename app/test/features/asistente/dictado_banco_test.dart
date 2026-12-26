// Bancos de frases como las ENTREGA el reconocedor: sin signos, con números
// partidos, muletillas, correcciones y palabras mal oídas. Se escribieron sin
// ver el código. Manda que nada quede mal guardado sin que se vea.
import 'package:flutter_test/flutter_test.dart';

import 'dictado_medidor.dart';

void main() {
  for (final (banco, minimo, silencio, deMas) in const [
    ('dictado_a', 88.0, 3, 1),
    // Frases contadas como historia: acierta la mitad, pero casi todo se ve.
    ('dictado_b', 54.0, 7, 2),
    ('dictado_c', 78.0, 5, 2),
  ]) {
    test('$banco: mínimo $minimo %, en silencio hasta $silencio', () async {
      final m = await medirDictado('../docs/fixtures/$banco.json');
      // ignore: avoid_print
      print('$banco ${m.resumen}');
      expect(m.pct, greaterThanOrEqualTo(minimo), reason: m.fallas);
      expect(m.enSilencio, lessThanOrEqualTo(silencio), reason: m.fallas);
      expect(m.deMas, lessThanOrEqualTo(deMas), reason: m.fallas);
    });
  }
}
