// Imprime la línea de tiempo de la semana simulada (SIMULAR=1).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'semana_simulada.dart';

void main() {
  test('línea de tiempo de la semana', () {
    final b = StringBuffer();
    var total = 0;
    final semana = semanaCompleta();
    for (var i = 0; i < 7; i++) {
      final l = lineaDelDia(i, semana);
      total += l.length;
      b.writeln(
        '== ${kDias[i]} ${diaN(i).day}/${diaN(i).month} (${l.length} avisos)',
      );
      for (final d in l) {
        b.writeln(lineaTexto(d));
      }
    }
    b.writeln('TOTAL: $total');
    if (Platform.environment['SIMULAR'] != null) {
      File(Platform.environment['SIMULAR']!).writeAsStringSync(b.toString());
    }
    expect(total, greaterThan(0));
  });
}
