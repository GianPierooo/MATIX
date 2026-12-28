import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/asistente/entender/entender.dart';
import 'package:matix/features/modo_cama/domain/ruta_cama.dart';

import 'frases_noche.dart';

final _ahora = DateTime(2026, 12, 26, 23, 10);

/// Lo que pasa con la frase: lo que atiende el Modo cama o, si se la pasa al
/// asistente, lo que este entiende (el chat decide con lo mismo).
String despues(String d) {
  final r = rutaCama(d, _ahora);
  return switch (r.tipo) {
    RutaCama.cerrar => 'cerrar',
    RutaCama.dormir => 'dormir',
    RutaCama.cierre => 'cierre',
    RutaCama.repetir => 'repetir',
    RutaCama.bajar => 'bajar',
    RutaCama.subir => 'subir',
    RutaCama.despacio => 'despacio',
    RutaCama.parar => 'parar',
    RutaCama.seguir => 'seguir',
    RutaCama.recordar => 'recordar',
    RutaCama.consultaAlarma => 'pregunta',
    RutaCama.alarma => 'alarma',
    RutaCama.borrarOtra => 'borrar',
    RutaCama.guia => r.guia!.name,
    RutaCama.desvelo => 'desvelo',
    RutaCama.rutina => 'rutina',
    RutaCama.sonido => 'sonido',
    RutaCama.asistente => _asistente(r.frase),
  };
}

String _asistente(String d) {
  final cs = entender(d, _ahora);
  if (cs.isEmpty) return 'nada';
  final t = cs.first.tipo;
  if (t == TipoCosa.tarea || t == TipoCosa.evento || t == TipoCosa.apunte) {
    return 'dudoso:${t.name}';
  }
  return t.name;
}

void main() {
  // Antes de la ronda 3 (26-dic-2026): 28 de 44.
  test('frases de noche: acierto', () {
    var bien = 0;
    final malas = <String>[];
    for (final (d, esperado) in frasesNoche) {
      final r = despues(d);
      if (r == esperado) {
        bien++;
      } else {
        malas.add('"$d" esperaba $esperado, dio $r');
      }
    }
    // ignore: avoid_print
    print('ACIERTO $bien/${frasesNoche.length}\n${malas.join('\n')}');
    expect(bien, greaterThanOrEqualTo(42), reason: malas.join('\n'));
  });

  test('nada de plata ni metas se guarda sin su tarjeta', () {
    for (final d in [
      'acuérdame que gasté 20 soles en taxi',
      'anota que le debo 50 a Juan',
      'acuérdame de ahorrar 100 para la meta',
    ]) {
      expect(rutaCama(d, _ahora).tipo, isNot(RutaCama.recordar), reason: d);
    }
  });

  test('"para" solo es parar; "para mañana" no', () {
    expect(rutaCama('para', _ahora).tipo, RutaCama.parar);
    expect(
      rutaCama('qué tengo para mañana', _ahora).tipo,
      isNot(RutaCama.parar),
    );
  });

  test('borrar lo recién guardado', () {
    expect(esBorrar('bórralo'), isTrue);
    expect(esBorrar('no era eso'), isTrue);
    expect(esBorrar('qué tengo mañana'), isFalse);
  });

  test('respuestas largas por partes', () {
    final r = partirRespuesta(
      'Mañana tienes 4 cosas:\nClase de prueba a las 9 am\nAlmuerzo con '
      'Ana a la 1 pm\nPagar la luz\nGimnasio a las 7 pm y luego una '
      'reunión larga que no termina nunca con mucho texto',
      largo: 60,
    );
    expect(r.first, 'Mañana tienes 4 cosas: Clase de prueba a las 9 am');
    expect(r.length, greaterThan(1));
    expect(partirRespuesta('Corta.'), ['Corta.']);
  });
}
