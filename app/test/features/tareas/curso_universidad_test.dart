import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:matix/core/universidad_activa.dart';
import 'package:matix/features/tareas/presentation/nueva_tarea_screen.dart';
import 'package:matix/features/tareas/providers/tareas_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _abrir(WidgetTester tester, {required bool universidad}) async {
  SharedPreferences.setMockInitialValues({kUniversidadActiva: universidad});
  tester.view.physicalSize = const Size(400, 3000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        categoriasProvider.overrideWith((ref) async => const []),
        cursosProvider.overrideWith((ref) async => const []),
        proyectosProvider.overrideWith((ref) async => const []),
      ],
      child: MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(size: Size(400, 3000)),
          child: const NuevaTareaScreen(),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

void main() {
  setUpAll(() => initializeDateFormatting('es'));

  testWidgets('con Universidad apagada no sale "Curso"', (tester) async {
    await _abrir(tester, universidad: false);
    expect(find.text('CATEGORÍA', skipOffstage: false), findsOneWidget);
    expect(find.text('CURSO', skipOffstage: false), findsNothing);
  });

  testWidgets('con Universidad prendida sí sale "Curso"', (tester) async {
    await _abrir(tester, universidad: true);
    expect(find.text('CURSO', skipOffstage: false), findsOneWidget);
  });
}
