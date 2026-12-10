import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/screens/barra_pestanas.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('por defecto es la barra de siempre', () {
    expect(barraPorDefecto.map((p) => p.name), [
      'inicio',
      'tareas',
      'calendario',
      'proyectos',
    ]);
  });

  test('leer y escribir: lo raro vuelve a la de siempre', () {
    const b = [
      PestanaBarra.inicio,
      PestanaBarra.nutricion,
      PestanaBarra.finanzas,
      PestanaBarra.tareas,
    ];
    expect(barraDesdeTexto(barraATexto(b)), b);
    expect(barraDesdeTexto(null), barraPorDefecto);
    expect(barraDesdeTexto('inicio,tareas'), barraPorDefecto);
    expect(barraDesdeTexto('inicio,inicio,tareas,proyectos'), barraPorDefecto);
    expect(barraDesdeTexto('inicio,tareas,apuntes,proyectos'), barraPorDefecto);
  });

  test('elegir una que ya está las intercambia (nunca hay repetidas)', () {
    final b = elegirEnPosicion(barraPorDefecto, 2, PestanaBarra.nutricion);
    expect(b, [
      PestanaBarra.inicio,
      PestanaBarra.tareas,
      PestanaBarra.nutricion,
      PestanaBarra.proyectos,
    ]);
    final c = elegirEnPosicion(b, 0, PestanaBarra.proyectos);
    expect(c, [
      PestanaBarra.proyectos,
      PestanaBarra.tareas,
      PestanaBarra.nutricion,
      PestanaBarra.inicio,
    ]);
    expect(elegirEnPosicion(c, 1, PestanaBarra.tareas), c);
  });

  test('Apuntes no se ofrece en la barra', () {
    expect(PestanaBarra.values.map((p) => p.name), isNot(contains('apuntes')));
  });

  testWidgets('el selector de Ajustes guarda la barra', (tester) async {
    SharedPreferences.setMockInitialValues({
      'matix.barra_pestanas': 'inicio,tareas,nutricion,proyectos',
    });
    final container = ProviderContainer();
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: Scaffold(body: BarraPestanasTile())),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Nutrición'), findsOneWidget);
    expect(find.text('Volver a la de siempre'), findsOneWidget);

    await tester.tap(find.text('Volver a la de siempre'));
    await tester.pumpAndSettle();
    expect(container.read(barraPestanasProvider), barraPorDefecto);
    final prefs = await SharedPreferences.getInstance();
    expect(
      prefs.getString('matix.barra_pestanas'),
      'inicio,tareas,calendario,proyectos',
    );
  });
}
