// Hábitos diarios, sueño, alarma y correcciones dichas por voz.
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/asistente/entender/corregir_dicho.dart';
import 'package:matix/features/asistente/entender/sueno_dicho.dart';
import 'package:matix/features/asistente/habitos/habito_dicho.dart';

import 'habitos_medidor.dart';
import 'voz_chat.dart';

const _hoy = '2026-12-17', _ayer = '2026-12-16';

Future<MundoVoz> _dice(List<String> dichos) async {
  final m = MundoVoz(conversa: true, conFijos: false, confirma: true);
  for (final d in dichos) {
    m.ultimo = await m.chat.enviar(historial: const [], mensaje: d);
  }
  return m;
}

void main() {
  List<(String, String, bool)> hechos(MundoVoz m) => [
    for (final h in m.habitosDia.hechos) (h.clave, h.dia, h.minimo),
  ];

  for (final (dichos, espera) in <(List<String>, List<(String, String, bool)>)>[
    (['ya hice mi inglés'], [('ingles', _hoy, false)]),
    (['ayer leí'], [('leer', _ayer, false)]),
    (['ya estudié inglés y también leí'], [('ingles', _hoy, false), ('leer', _hoy, false)]),
    (['hice el mínimo de estirar'], [('estirar', _hoy, true)]),
    (['leí tres páginas nada más'], [('leer', _hoy, false)]),
    (['ayer no hice inglés pero hoy sí'], [('ingles', _hoy, false)]),
    (['hoy no pude con el inglés'], []),
    (['ya leí tu mensaje'], []),
    (['me olvidé de leer'], []),
    // Lo recién marcado se corrige.
    (['hice inglés', 'no fue ayer'], [('ingles', _ayer, false)]),
    (['medité', 'no era estirar'], [('estirar', _hoy, false)]),
    (['ya hice inglés', 'solo lo mínimo'], [('ingles', _hoy, true)]),
    (['leí', 'ah no mentira'], []),
    (['leí', 'deshaz eso'], []),
    (['hoy no hice inglés', 'ya lo hice'], [('ingles', _hoy, false)]),
    // Lo dudoso se pregunta.
    (['creo que hice inglés ayer'], []),
    (['creo que hice inglés ayer', 'sí'], [('ingles', _ayer, false)]),
    (['ya hice mi hábito'], []),
    (['ya hice mi hábito', 'inglés'], [('ingles', _hoy, false)]),
  ]) {
    test(dichos.join(' // '), () async {
      final m = await _dice(dichos);
      expect(hechos(m), espera, reason: m.ultimo.respuesta);
      expect(m.tareas.filas, isEmpty);
    });
  }

  test('la duda se pregunta', () async {
    for (final f in ['creo que hice inglés ayer', 'ya hice mi hábito', 'ponme alarma', 'me acosté a las 2']) {
      expect((await _dice([f])).ultimo.respuesta, contains('¿'), reason: f);
    }
  });

  test('marcar dos veces el mismo día no duplica', () async {
    final m = await _dice(['ya hice inglés', 'hice inglés']);
    expect(hechos(m), hasLength(1));
    expect(m.ultimo.respuesta, contains('ya estaba marcado'));
  });

  test('cambiar la hora, corregirla y deshacerla', () async {
    var m = await _dice(['cambia el aviso de leer para las 10 y media']);
    expect(m.habitosDia.horas, {'leer': '22:30'});
    m = await _dice(['avísame a las 9 para leer', 'mejor a las 8']);
    expect(m.habitosDia.horas, {'leer': '20:00'});
    m = await _dice(['avísame a las 9 para leer', 'deshaz eso']);
    expect(m.habitosDia.horas, isEmpty);
  });

  test('un recordatorio de un día no cambia la hora de siempre', () async {
    final m = await _dice(['recuérdame meditar mañana a las 7']);
    expect(m.habitosDia.horas, isEmpty);
    expect(m.tareas.filas, hasLength(1));
  });

  test('abre Inglés, y lo demás de la frase se anota igual', () async {
    expect((await _dice(['ponme a repasar inglés'])).ultimo.navegacion, 'ingles');
    final m = await _dice(['ya hice inglés y gasté 15 en taxi']);
    expect(hechos(m), hasLength(1));
    expect(m.movs.lista.single.monto, 15);
  });

  test('sin plan de inglés no lo marca: lo dice y lo abre', () {
    final l = leerHabitos('ya hice inglés', ahoraBanco, [
      HabitoSuyo(id: '', titulo: 'Inglés', clave: 'ingles'),
    ]);
    expect(l!.acciones.single.que, QueHabito.hecho);
    expect(l.acciones.single.habito!.id, isEmpty);
  });

  test('alarma y sueño: la hora que falta se contesta corta', () async {
    var m = await _dice(['ponme una alarma', 'a las 6 y media']);
    expect((m.alarmas.single.hour, m.alarmas.single.minute), (6, 30));
    m = await _dice(['me acosté a la una', '8 y media']);
    expect(m.sueno.lista, hasLength(1));
  });

  test('una alarma del Reloj no se puede quitar, y se dice', () async {
    final m = await _dice(['pon alarma a las 6', 'borra eso']);
    expect(m.alarmas, hasLength(1));
    expect(m.ultimo.respuesta, contains('apágala ahí'));
  });

  test('corrige el rango dormido, cuántos vasos y el día de un gasto', () async {
    var m = await _dice(['dormí de doce a siete', 'no de una a siete']);
    expect(m.ultimo.respuesta, contains('de 1:00 am a 7:00 am'));
    m = await _dice(['me tomé un vaso de agua', 'eran dos']);
    expect(m.ultimo.respuesta, contains('500 ml'));
    m = await _dice(['gasté 20 en menú', 'no fue ayer']);
    expect(m.movs.lista, hasLength(1));
    expect(m.ultimo.respuesta, contains('ayer'));
  });

  test('horas sueltas de alarma y sueño', () {
    expect(horasDeSueno('alarma 6 15'), contains('6:15'));
    expect(horasDeSueno('me desperté 5 y 50'), contains('a las 5:50'));
    expect(horasDeSueno('me levanté y gasté 12 50 en pan'), contains('12 50'));
    expect(horasDeSueno('compré 6 15 veces'), 'compré 6 15 veces');
  });

  test('dos alarmas en una frase; el motivo no es otra tarea', () async {
    var m = await _dice(['dos alarmas para mañana una a las seis y otra a las seis y diez']);
    expect([for (final a in m.alarmas) (a.hour, a.minute)], [(6, 0), (6, 10)]);
    m = await _dice(['despiértame a las 6 que tengo que viajar']);
    expect(m.alarmas, hasLength(1));
    expect(m.tareas.filas, isEmpty);
    m = await _dice(['alarma a las 5 que tengo sueño pesado y apunta comprar pan']);
    expect(m.tareas.filas, hasLength(1));
    m = await _dice(['soñé que perdía el bus a las 7']);
    expect(await m.eventos.listar(), isEmpty);
  });

  test('«seis cuarenta» es hora y «doce cincuenta» es precio, no una suma', () async {
    expect(horasDeSueno('alarma para el lunes seis cuarenta'), contains('a las 6:40'));
    for (final (f, monto) in [
      ('gasté doce cincuenta en almuerzo', 12.5),
      ('gasté veinte cincuenta en taxi', 20.5),
      ('me desperté a las 7 y gasté seis cuarenta en pan', 6.4),
      ('gasté cuarenta y cinco en taxi', 45.0),
    ]) {
      expect((await _dice([f])).movs.lista.single.monto, monto, reason: f);
    }
  });

  // Escritas aparte. La b se midió a ciegas antes de tocar nada con ella:
  // Asistente_Sin_IA.md, 16.
  for (final (banco, minimo, silencio) in const [('habitos_a', 141, 3), ('habitos_b', 129, 2)]) {
    test('$banco: al menos $minimo de 150, en silencio hasta $silencio', () async {
      final m = await medirHabitos('../docs/fixtures/$banco.json');
      // ignore: avoid_print
      print('$banco ${m.resumen}');
      expect(m.cuantos('bien'), greaterThanOrEqualTo(minimo), reason: m.fallas);
      expect(m.cuantos('silencio'), lessThanOrEqualTo(silencio), reason: m.fallas);
    }, timeout: const Timeout(Duration(minutes: 5)));
  }

  test('correcciones a la carrera, y lo que no lo es', () {
    expect(aclararCorreccion('no no sí eran 8', 'pagué 80 de taxi'), 'no, eran 8');
    expect(aclararCorreccion('cuarenta y cinco perdón', 'le debo 40 a Rosa'), 'no, eran 45');
    expect(
      aclararCorreccion('eh no el viernes no el sábado', 'dentista el viernes'),
      'no, mejor el sábado',
    );
    expect(aclararCorreccion('a las 5', 'reunión mañana'), isNull);
    expect(aclararCorreccion('no me gusta el pescado', 'cené pescado'), isNull);
    expect(aclararCorreccion('gasté 20 en pan', null), isNull);
  });
}
