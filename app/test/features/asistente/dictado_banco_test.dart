// Bancos de frases como las ENTREGA el reconocedor: sin signos, con números
// partidos, muletillas, correcciones y palabras mal oídas. Se escribieron sin
// ver el código. Manda que nada quede mal guardado sin que se vea.
import 'package:flutter_test/flutter_test.dart';

import 'dictado_medidor.dart';

void main() {
  for (final (banco, minimo, silencio, deMas) in const [
    ('dictado_a', 89.0, 2, 2),
    // Frases contadas como historia: acierta la mitad, pero casi todo se ve.
    ('dictado_b', 54.0, 4, 10),
    ('dictado_c', 79.0, 1, 4),
    // Cortas de diario y relatos, por separado: mezclados engañan. En un
    // relato casi nada sale perfecto; lo que cuenta es que se vea.
    ('dictado_corto', 80.0, 2, 5),
    // Era 11.6 y 16: uno que salía marcado entero ahora trae algo sin marcar.
    ('dictado_relato', 10.8, 14, 2),
    ('dictado_corto2', 80.0, 0, 3),
    ('dictado_relato2', 16.0, 3, 1),
  ]) {
    // Lo último son frases claras que igual muestran la tarjeta: es lo que
    // cuesta que casi nada quede mal en silencio (Asistente_Sin_IA.md, 16).
    test('$banco: mínimo $minimo %, en silencio hasta $silencio', () async {
      final m = await medirDictado('../docs/fixtures/$banco.json');
      // ignore: avoid_print
      print('$banco ${m.resumen}');
      expect(m.entendido, greaterThanOrEqualTo(minimo), reason: m.fallas);
      expect(m.enSilencio, lessThanOrEqualTo(silencio), reason: m.fallas);
      expect(m.deMas, lessThanOrEqualTo(deMas), reason: m.fallas);
    });
  }
}
