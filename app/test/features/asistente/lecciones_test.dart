// Ninguna frase de las que ya se entienden puede tomarse por una corrección:
// se perdería lo que quiso anotar.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/asistente/aprendizaje/palabras.dart';
import 'package:matix/features/asistente/entender/ruido.dart';

void main() => test('las frases de los bancos no son lecciones', () {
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
  const suyos = NombresPropios(
    personas: ['Ana', 'Luis', 'Marco', 'Carla'],
    cosas: ['Tambora', 'Yape', 'BCP'],
  );
  final l = fs.toList(), malas = <String>[];
  for (var i = 0; i < l.length; i++) {
    for (final k in [0, 1, 7, 113, 500, 1201]) {
      final antes = l[(i + k) % l.length];
      final x = leccionDe(l[i], anterior: antes, suyos: suyos);
      if (x != null) malas.add('${l[i]} | tras: $antes');
    }
  }
  expect(l.length, greaterThan(3000));
  expect(malas, isEmpty, reason: malas.take(20).join('\n'));
});
