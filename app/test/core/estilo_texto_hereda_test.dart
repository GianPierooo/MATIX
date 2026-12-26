// Guardia: un DefaultTextStyle / AnimatedDefaultTextStyle con un TextStyle
// suelto REEMPLAZA el estilo del tema y el texto pierde la letra de la app
// (sale con la del sistema). Tiene que heredar: DefaultTextStyle.merge o
// DefaultTextStyle.of(context).style.merge(...). RichText tampoco hereda:
// usar Text.rich.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// Zonas de otras áreas que se revisan por su cuenta.
const _fuera = ['lib/features/asistente/', 'lib/features/sueno/modo_cama/'];

void main() {
  test('los estilos de texto heredan la letra de la app', () {
    final malos = <String>[];
    final archivos = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'));
    for (final f in archivos) {
      final ruta = f.path.replaceAll('\\', '/');
      if (_fuera.any(ruta.contains)) continue;
      final lineas = f.readAsLinesSync();
      for (var i = 0; i < lineas.length; i++) {
        final l = lineas[i];
        if (l.contains('RichText(')) {
          malos.add('$ruta:${i + 1} RichText (usa Text.rich)');
        }
        if (!RegExp(r'\b(Animated)?DefaultTextStyle\(').hasMatch(l)) continue;
        // Mira las líneas siguientes hasta el style:.
        final tramo = lineas.skip(i).take(6).join(' ');
        final m = RegExp(r'style:\s*([^,]+)').firstMatch(tramo);
        final estilo = m?.group(1) ?? '';
        if (!estilo.contains('DefaultTextStyle.of(') &&
            !estilo.contains('Theme.of(') &&
            !estilo.contains('.merge(')) {
          malos.add('$ruta:${i + 1} $estilo');
        }
      }
    }
    expect(
      malos,
      isEmpty,
      reason: 'No heredan el estilo del tema:\n${malos.join('\n')}',
    );
  });
}
