// Cuánto entiende Matix de lo que se le dicta, con el chat completo y sin IA
// (docs/fixtures/voz_es*.json, datos inventados). Una frase cuenta como buena
// solo si TODO lo que dice queda guardado o contestado con su tipo, día, hora
// y monto, y no se inventa nada de más. Lo que se dudó sale en la tarjeta: aquí
// se acepta tal cual y se mide lo entendido; cuántas salen se cuenta aparte
// (dictado_banco_test.dart). Si algo baja de su mínimo, se rompió.
import 'package:flutter_test/flutter_test.dart';

import 'voz_chat.dart';
import 'voz_medidor.dart';

void main() {
  const minimos = {
    'voz_es': 98.0,
    'voz_es_2a': 85.0,
    'voz_es_2b': 95.0,
    'voz_es_2c': 95.0,
    'voz_es_2d': 96.0,
    // Se midieron a ciegas una sola vez (ver Asistente_Sin_IA.md, 14) y
    // desde ahí cuidan que no se retroceda.
    'voz_es_reservado': 90.0,
    'voz_es_final_a': 92.0,
    'voz_es_final_b': 96.0,
    'voz_es_final_c': 93.0,
    // Préstamos, días seguidos y títulos: frases reportadas y sus parientes.
    'voz_es_ronda2': 98.0,
  };
  minimos.forEach((banco, minimo) {
    test('$banco: al menos $minimo %', () async {
      final m = Medicion();
      for (final f in leerBanco(banco)) {
        final o = await MundoVoz().correr(f.frase, acepta: true);
        m.sumar(f, evaluar(f.cosas, o), o);
      }
      // ignore: avoid_print
      print('$banco ${m.resumen}');
      expect(m.pct, greaterThanOrEqualTo(minimo), reason: m.fallas.join('\n'));
    });
  });
}
