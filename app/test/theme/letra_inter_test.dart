// Inter va dentro de la app (assets/fuentes/) y nunca se baja de internet.
// Estas pruebas fallan si a un peso que usa el código le falta su archivo,
// si el pubspec deja de declararlos o si la licencia no viaja con la app.
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/theme/matix_typography.dart';

void main() {
  test('cada peso que usa el código tiene su Inter en la app', () {
    final usados = <int>{400}; // sin fontWeight = w400
    final archivos = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'));
    for (final f in archivos) {
      final txt = f.readAsStringSync();
      for (final m in RegExp(r'FontWeight\.w(\d00)').allMatches(txt)) {
        usados.add(int.parse(m.group(1)!));
      }
      if (txt.contains('FontWeight.bold')) usados.add(700);
      if (txt.contains('FontWeight.normal')) usados.add(400);
    }
    final enApp = {for (final w in pesosInterEnApp.keys) w.value};
    expect(
      usados.difference(enApp),
      isEmpty,
      reason: 'Pesos usados sin su Inter en assets/fuentes/',
    );
    for (final nombre in pesosInterEnApp.values) {
      final f = File('assets/fuentes/Inter-$nombre.ttf');
      expect(f.existsSync(), isTrue, reason: 'Falta ${f.path}');
      expect(f.lengthSync(), greaterThan(250000));
    }
  });

  test('el pubspec lleva las fuentes y la licencia viaja con la app', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(pubspec, contains('- assets/fuentes/'));
    final ofl = File('assets/fuentes/OFL.txt').readAsStringSync();
    expect(ofl, contains('SIL OPEN FONT LICENSE Version 1.1'));
  });

  testWidgets('sin red: Inter sale de la app y la licencia se registra', (
    t,
  ) async {
    prepararLetraMatix();
    final licencias = await t.runAsync(() => LicenseRegistry.licenses.toList());
    expect(licencias!.any((l) => l.packages.contains('Inter')), isTrue);
    // Con allowRuntimeFetching = false, si un peso no estuviera en la app
    // google_fonts lanzaría al cargarlo.
    await t.pumpWidget(
      MaterialApp(
        home: Column(
          children: [
            for (final w in pesosInterEnApp.keys)
              Text('¿Año? ¡Sí!', style: MatixText.body.copyWith(fontWeight: w)),
          ],
        ),
      ),
    );
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await t.pump();
    expect(t.takeException(), isNull);
  });
}
