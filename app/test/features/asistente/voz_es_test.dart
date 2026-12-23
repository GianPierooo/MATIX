// Cuánto entiende Matix de lo que se le dicta, con el chat completo y sin IA
// (docs/fixtures/voz_es*.json, datos inventados). Una frase cuenta como buena
// solo si TODO lo que dice queda guardado o contestado con su tipo, día, hora
// y monto, y no se inventa nada de más. Si algo baja de su mínimo, se rompió.
import 'package:flutter_test/flutter_test.dart';

import 'voz_chat.dart';
import 'voz_medidor.dart';

void main() {
  const minimos = {'voz_es': 98.0, 'voz_es_2a': 83.0, 'voz_es_2b': 94.0, 'voz_es_2c': 93.0, 'voz_es_2d': 95.0};
  minimos.forEach((banco, minimo) {
    test('$banco: al menos $minimo %', () async {
      final m = Medicion();
      for (final f in leerBanco(banco)) {
        final o = await MundoVoz().correr(f.frase);
        m.sumar(f, evaluar(f.cosas, o), o);
      }
      // ignore: avoid_print
      print('$banco ${m.resumen}');
      expect(m.pct, greaterThanOrEqualTo(minimo), reason: m.fallas.join('\n'));
    });
  });
}
