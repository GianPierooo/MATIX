// Los fallos que Gian encontró al dictar, uno por uno, y la regla de oro:
// ninguna palabra con contenido se pierde al separar.
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/core/comandos/fechas_es.dart' show normFecha;
import 'package:matix/features/asistente/entender/entender.dart';
import 'package:matix/features/asistente/entender/separar.dart';

import 'voz_medidor.dart';

// Jueves 17 de diciembre de 2026, 10:00 en Lima.
final _ahora = DateTime.utc(2026, 12, 17, 10);

List<String> _leido(String f) => [
  for (final c in entender(f, _ahora))
    [
      c.tipo.name,
      if (c.inicio != null)
        c.inicio!.toIso8601String().substring(5, c.conHora ? 16 : 10),
      if (c.monto != null) c.monto!.toString(),
      if (c.recurrencia != null) 'repite',
    ].join(' '),
];

void main() {
  const casos = {
    'gasté 25 en taxi, reunión con Persona B el viernes 4pm y comprar pan': [
      'gasto 12-17 25.0', 'evento 12-18T16:00', 'tarea', //
    ],
    'gasté 25 en taxi reunión con Ana el viernes 4pm y comprar pan': [
      'gasto 12-17 25.0', 'evento 12-18T16:00', 'tarea', //
    ],
    'gasté 15 en almuerzo y 8 en pasaje': [
      'gasto 12-17 15.0',
      'gasto 12-17 8.0',
    ],
    'dentista mañana 5pm y comprar pan': ['evento 12-18T17:00', 'tarea'],
    'recuérdame llamar a mi mamá y pagar el internet mañana': [
      'tarea 12-18',
      'tarea 12-18',
    ],
    'Pedro me yapeó 30': ['ingreso 12-17 30.0'],
    'Luis me pagó': ['ingreso 12-17'],
    'cuánto puedo gastar hoy': ['pregunta'],
    'qué hago el sábado': ['pregunta'],
    'dormí de 11 a 6': ['sueno 12-16T23:00 7.0'],
    'comí 2 panes con huevo y café': ['comida 12-17'],
    'hoy entrené pecho': ['entreno 12-17'],
    'gym lunes miércoles y viernes 7pm': ['evento 12-18T19:00 repite'],
    'cumpleaños de mi mamá el 3 de marzo': ['evento 03-03'],
    'me olvidé de pagar el agua': ['tarea'],
    'despiértame a las 6': ['alarma 12-18T06:00'],
    'pon alarma a las 6am': ['alarma 12-18T06:00'],
    'qué puedes hacer': ['charla'],
    'estoy triste': ['charla'],
    'pagué la luz': ['gasto 12-17'],
    'dentista mañana a las 5, no, mejor a las 6': ['evento 12-18T18:00'],
  };
  casos.forEach((f, esperado) {
    test(f, () => expect(_leido(f), esperado));
  });

  test('al separar no se pierde ninguna palabra con contenido', () {
    final union = RegExp(
      r'^(?:y|e|ah|ay|uy|luego|despues|tambien|ademas|asi|que|entonces|pero|antes|primero|finalmente|por|ultimo|aparte|de|ahi|encima|otro|otra|otros|otras|como)$',
    );
    Set<String> palabras(String s) => RegExp(r'[a-z0-9]+')
        .allMatches(normFecha(s))
        .map((m) => m[0]!)
        .where((p) => !union.hasMatch(p))
        .toSet();
    final perdidas = <String>[];
    for (final b in ['voz_es', 'voz_es_2a', 'voz_es_2b']) {
      for (final f in leerBanco(b)) {
        final trozos = separarTrozos(f.frase).map((t) => t.texto).join(' ');
        final faltan = palabras(f.frase).difference(palabras(trozos));
        if (faltan.isNotEmpty) perdidas.add('${f.frase} → $faltan');
      }
    }
    expect(perdidas, isEmpty);
  });
}
