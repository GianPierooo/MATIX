import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/bienvenida/bienvenida.dart';
import 'package:matix/features/bienvenida/presentation/arranque.dart';
import 'package:matix/features/tareas/domain/tarea.dart';
import 'package:matix/features/tareas/providers/tareas_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _app() => const ProviderScope(
  child: MaterialApp(
    home: Arranque(child: Scaffold(body: Text('APP'))),
  ),
);

void main() {
  testWidgets('primer arranque: splash, bienvenida; Saltar lleva a avisos', (
    t,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await t.pumpWidget(_app());
    await t.pump();
    expect(find.text('Matix'), findsOneWidget); // splash
    await t.pump(const Duration(milliseconds: 1500));
    await t.pump();
    expect(find.text('Hola, soy Matix'), findsOneWidget);
    await t.tap(find.text('Saltar'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 900));
    expect(find.text('Te aviso a tiempo'), findsOneWidget);
    await t.tap(find.text('Ahora no'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('Hola, soy Matix'), findsNothing);
    final p = await SharedPreferences.getInstance();
    expect(p.getBool(kBienvenidaVista), isTrue);
  });

  testWidgets('se recorren las 4 pantallas sin pedir el nombre', (t) async {
    SharedPreferences.setMockInitialValues({});
    await t.pumpWidget(_app());
    await t.pump(const Duration(milliseconds: 1500));
    await t.pump();
    await t.tap(find.text('Empezar'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 900));
    expect(find.text('Anota en segundos'), findsOneWidget);
    // El chat está apagado: la bienvenida ya no lo promete.
    expect(find.textContaining('presionado'), findsNothing);
    await t.tap(find.text('Siguiente'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 900));
    // Ya sabe quién es: saluda con "Gian" por defecto, sin campo de nombre.
    expect(find.text('Hola, Gian'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    await t.ensureVisible(find.text('Hacer ejercicio'));
    await t.pump();
    await t.tap(find.text('Hacer ejercicio'));
    await t.pump(const Duration(milliseconds: 400));
    await t.tap(find.text('Siguiente'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 900));
    expect(find.text('Te aviso a tiempo'), findsOneWidget);
    await t.tap(find.text('Ahora no'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));
    final p = await SharedPreferences.getInstance();
    expect(p.getString('perfil_nombre'), isNull);
    expect(p.getStringList(kBienvenidaMetas), ['Hacer ejercicio']);
    expect(p.getBool(kBienvenidaVista), isTrue);
    expect(find.text('APP'), findsOneWidget);
  });

  testWidgets('el paso 3 saluda con el nombre del perfil', (t) async {
    SharedPreferences.setMockInitialValues({'perfil_nombre': 'Gian Piero'});
    await t.pumpWidget(_app());
    await t.pump(const Duration(milliseconds: 1500));
    await t.pump();
    await t.tap(find.text('Empezar'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 900));
    await t.tap(find.text('Siguiente'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 900));
    expect(find.text('Hola, Gian Piero'), findsOneWidget);
  });

  testWidgets('si ya la viste, solo el splash y la app', (t) async {
    SharedPreferences.setMockInitialValues({kBienvenidaVista: true});
    await t.pumpWidget(_app());
    await t.pump(const Duration(milliseconds: 1500));
    await t.pump();
    expect(find.text('Hola, soy Matix'), findsNothing);
    expect(find.text('APP'), findsOneWidget);
  });

  testWidgets('teléfono nuevo de alguien que ya usa Matix: no sale la '
      'bienvenida', (t) async {
    SharedPreferences.setMockInitialValues({});
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          tareasProvider.overrideWith(
            (ref) async => [
              Tarea(
                id: 'a',
                titulo: 'Algo',
                creadaEn: DateTime.utc(2026),
                actualizadaEn: DateTime.utc(2026),
              ),
            ],
          ),
        ],
        child: const MaterialApp(
          home: Arranque(child: Scaffold(body: Text('APP'))),
        ),
      ),
    );
    await t.pump(const Duration(milliseconds: 1500));
    await t.pump();
    expect(find.text('Hola, soy Matix'), findsNothing);
    expect(find.text('APP'), findsOneWidget);
    final p = await SharedPreferences.getInstance();
    expect(p.getBool(kBienvenidaVista), isTrue);
  });
}
