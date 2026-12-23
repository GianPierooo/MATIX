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

  const nuevos = {
    // Se perdían en silencio.
    'ponme la alarma a las cinco y media y recuérdame llevar el cargador': [
      'alarma 12-18T05:30', 'tarea', //
    ],
    'salí a montar bicicleta una hora y ahora voy por el segundo vaso de agua':
        ['entreno 12-17', 'agua 12-17 250.0'],
    'taxi 11 soles pan 3 soles': ['gasto 12-17 11.0', 'gasto 12-17 3.0'],
    'compré verduras por 23 con 50 pollo por 19': [
      'gasto 12-17 23.5', 'gasto 12-17 19.0', //
    ],
    'pasaje 3 soles menú 12 y un cafecito 5': [
      'gasto 12-17 3.0', 'gasto 12-17 12.0', 'gasto 12-17 5.0', //
    ],
    // Se guardaban mal: un cobro como ingreso, una fecha de hace un año.
    'me pagaron 1800 por un recibo y el contador me cobró 100': [
      'ingreso 12-17 1800.0', 'gasto 12-17 100.0', //
    ],
    'le di treinta soles a mi sobrino por navidad': ['gasto 12-17 30.0'],
    'dejé 500 de garantía por el depa y me mudo el 30': [
      'gasto 12-17 500.0', 'evento 12-30', //
    ],
    // El día se hereda.
    'ayer gasté 60 en gasolina y 7 en el peaje': [
      'gasto 12-16 60.0', 'gasto 12-16 7.0', //
    ],
    'gasté 20 en recarga y 8 en un café, eso fue ayer': [
      'gasto 12-16 20.0', 'gasto 12-16 8.0', //
    ],
    'el martes a las 4 viene el pintor y tengo que mover los muebles un día antes':
        ['evento 12-22T16:00', 'tarea 12-21'],
    // Preguntas sin forma de pregunta: nunca un gasto ni una tarea.
    'gasté más este mes que el pasado': ['pregunta'],
    'puedo darme el gusto de gastar 100': ['pregunta'],
    'si divido 260 entre 4 a cuánto nos toca': ['pregunta'],
    'dormí lo suficiente o no': ['pregunta'],
    'pídele la factura a Ernesto y archiva los recibos': ['tarea', 'tarea'],
    // Quedaban con otra hora u otro día.
    'despiértame a las 6 menos diez mañana': ['alarma 12-18T05:50'],
    'recuérdame a las 6 y diez bajarle el fuego a la olla': ['tarea 12-17T18:10'],
    'kermesse del barrio este domingo desde las 12': ['evento 12-20T12:00'],
    'el lunes hay capacitación de 9 a 12 de la mañana': ['evento 12-21T09:00'],
    // Se callaba la segunda.
    'mis alumnos me pagaron 75 y 75': ['ingreso 12-17 75.0', 'ingreso 12-17 75.0'],
    'media luca en un chupete y tres soles en canchita': [
      'gasto 12-17 0.5', 'gasto 12-17 3.0', //
    ],
    'en el grifo dejé 90 y en la llantería 15': [
      'gasto 12-17 90.0', 'gasto 12-17 15.0', //
    ],
    'despiértame mañana a las 7 menos cuarto': ['alarma 12-18T06:45'],
    'vendí dos tortas en 70 soles': ['ingreso 12-17 70.0'],
    'cuatro soles con veinte en la bodega': ['gasto 12-17 4.2'],
    'compré pan 3 soles leche 5 con 50 y huevos 8': [
      'gasto 12-17 3.0', 'gasto 12-17 5.5', 'gasto 12-17 8.0', //
    ],
    'peso 72,5': ['peso 12-17 72.5'],
    'peso 72.5': ['peso 12-17 72.5'],
    'peso 72 y medio': ['peso 12-17 72.5'],
    'peso setenta y dos y medio': ['peso 12-17 72.5'],
    'pagué la cuota 7 del celular 129 soles': ['gasto 12-17 129.0'],
  };
  nuevos.forEach((f, esperado) {
    test(f, () => expect(_leido(f), esperado));
  });

  test('al separar no se pierde ninguna palabra con contenido', () {
    final union = RegExp(
      r'^(?:y|e|ah|ay|uy|luego|despues|tambien|ademas|asi|que|entonces|pero|antes|primero|finalmente|por|ultimo|aparte|de|ahi|encima|mejor|otro|otra|otros|otras|como)$',
    );
    Set<String> palabras(String s) => RegExp(r'[a-z0-9]+')
        .allMatches(normFecha(s))
        .map((m) => m[0]!)
        .where((p) => !union.hasMatch(p))
        .toSet();
    final perdidas = <String>[];
    for (final b in ['voz_es', 'voz_es_2a', 'voz_es_2b', 'voz_es_2c', 'voz_es_2d', 'voz_es_reservado', 'voz_es_final_a', 'voz_es_final_b', 'voz_es_final_c', 'voz_es_ronda2']) {
      for (final f in leerBanco(b)) {
        final trozos = separarTrozos(f.frase).map((t) => t.texto).join(' ');
        final faltan = palabras(f.frase).difference(palabras(trozos));
        if (faltan.isNotEmpty) perdidas.add('${f.frase} → $faltan');
      }
    }
    expect(perdidas, isEmpty);
  });
}
