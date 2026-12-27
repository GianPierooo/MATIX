// Ninguna frase de las que ya se entienden puede tomarse por una corrección:
// se perdería lo que quiso anotar.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/asistente/aprendizaje/palabras.dart';
import 'package:matix/features/asistente/entender/ruido.dart';

const _suyos = NombresPropios(
  personas: ['Ana', 'Luis', 'Marco', 'Carla'],
  cosas: ['Tambora', 'Yape', 'BCP'],
);

void main() {
  test('las frases de los bancos no son lecciones', () {
    final fs = <String>{};
    void busca(Object? o) {
      if (o is Map) {
        if (o['frase'] is String) fs.add(o['frase'] as String);
        o.values.forEach(busca);
      }
      if (o is List) o.forEach(busca);
    }

    for (final f in Directory('../docs/fixtures').listSync().whereType<File>()) {
      if (f.path.endsWith('.json')) busca(jsonDecode(f.readAsStringSync()));
    }
    // En orden: el disco lista los archivos distinto en cada máquina, y con
    // eso cambiaba qué frase iba antes de cuál.
    final l = fs.toList()..sort();
    final malas = <String>[];
    for (var i = 0; i < l.length; i++) {
      // Cada frase tras muchas otras, repartidas por todo el banco.
      for (var j = i % 151; j < l.length; j += 151) {
        final x = leccionDe(l[i], anterior: l[j], suyos: _suyos);
        if (x != null) malas.add('${l[i]} | tras: ${l[j]}');
      }
    }
    expect(l.length, greaterThan(3000));
    expect(malas, isEmpty, reason: malas.take(20).join('\n'));
  });

  test('una pregunta o una fecha no corrigen lo que dijo antes', () {
    for (final (antes, luego) in [
      ('la revisión técnica me salió 240', 'cuándo es la reunión con Ana'),
      ('la revisión técnica me salió 240', 'cuando es la reunion con Ana'),
      ('el martes entrevista virtual a las 9', 'qué día es el dentista'),
      ('el martes entrevista virtual a las 9', 'que dia es el dentista'),
      ('me deben 80 de la torta', 'qué hora es ahorita'),
      ('estirar 10 minutos', 'para cuándo es estudiar para el examen'),
      ('cancélame la alarma de mañana', 'cancela la reunión con Ana'),
      ('les presté 400 para la mudanza', 'en marzo es mi mudanza'),
      ('el viernes 8 y todavía no le compro nada', 'ya son las diez o todavía'),
    ]) {
      expect(leccionDe(luego, anterior: antes, suyos: _suyos), isNull, reason: '$antes | $luego');
    }
  });

  test('las correcciones de verdad siguen valiendo', () {
    for (final (antes, luego, bien) in [
      ('gasté 5 en paje', 'era pasaje', 'pasaje'),
      ('gasté 5 en paje', 'no, quise decir pasaje', 'pasaje'),
      ('pagué 80 de mantenimento', 'mantenimiento, con i', 'mantenimiento'),
    ]) {
      final x = leccionDe(luego, anterior: antes, suyos: _suyos);
      expect(x, isA<Corrige>().having((c) => c.ahora, 'ahora', bien), reason: luego);
    }
  });
}
