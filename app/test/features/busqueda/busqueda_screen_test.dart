// La pantalla de búsqueda con datos inventados (sin tocar la base).

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:matix/features/apuntes/providers/apuntes_providers.dart';
import 'package:matix/features/busqueda/presentation/busqueda_screen.dart';
import 'package:matix/features/ejercicio/providers/ejercicio_providers.dart';
import 'package:matix/features/eventos/domain/evento.dart';
import 'package:matix/features/eventos/providers/eventos_providers.dart';
import 'package:matix/features/finanzas/providers/movimientos_providers.dart';
import 'package:matix/features/metas/providers/metas_providers.dart';
import 'package:matix/features/metas/providers/porques_providers.dart';
import 'package:matix/features/nutricion/providers/nutricion_providers.dart';
import 'package:matix/features/proyectos/providers/proyectos_providers.dart';
import 'package:matix/features/tareas/domain/tarea.dart';
import 'package:matix/features/tareas/providers/tareas_providers.dart';
import 'package:matix/features/universidad/providers/universidad_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _app() {
  final ahora = DateTime.now();
  return ProviderScope(
    overrides: [
      tareasProvider.overrideWith(
        (_) async => [
          Tarea(
            id: 't1',
            titulo: 'Pagar la luz',
            creadaEn: ahora,
            actualizadaEn: ahora,
            venceEn: ahora.add(const Duration(days: 2)),
          ),
          Tarea(
            id: 't2',
            titulo: 'Comprar pilas',
            creadaEn: ahora,
            actualizadaEn: ahora,
            venceEn: ahora.add(const Duration(days: 1)),
          ),
        ],
      ),
      eventosProvider.overrideWith(
        (_) async => [
          for (var d = 0; d < 30; d++)
            Evento(
              id: 'e$d',
              titulo: 'Despertar',
              creadoEn: ahora,
              actualizadoEn: ahora,
              iniciaEn: ahora.add(Duration(days: d - 10, hours: 1)),
            ),
        ],
      ),
      proyectosListProvider.overrideWith((_) async => const []),
      movimientosListProvider.overrideWith((_) async => const []),
      programadosProvider.overrideWith((_) async => const []),
      deudasProvider.overrideWith((_) async => const []),
      apuntesListProvider.overrideWith((_) async => const []),
      cursosListProvider.overrideWith((_) async => const []),
      metasProvider.overrideWith((_) async => const []),
      porquesProvider.overrideWith((_) async => const []),
      historialNutricionProvider.overrideWith((_) async => const []),
      sesionesProvider.overrideWith((_) async => const []),
    ],
    child: const MaterialApp(home: BusquedaScreen()),
  );
}

void main() {
  setUpAll(() => initializeDateFormatting('es'));
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('"luz pagar" encuentra "Pagar la luz"', (t) async {
    await t.pumpWidget(_app());
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'luz pagar');
    await t.pumpAndSettle();
    expect(find.text('Pagar la luz'), findsOneWidget);
    expect(find.text('Comprar pilas'), findsNothing);
  });

  testWidgets('un evento repetido sale una sola vez', (t) async {
    await t.pumpWidget(_app());
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'despertar');
    await t.pumpAndSettle();
    expect(find.text('Despertar'), findsOneWidget);
    expect(find.textContaining('se repite'), findsOneWidget);
  });

  testWidgets('chips por área filtran', (t) async {
    await t.pumpWidget(_app());
    await t.pumpAndSettle();
    // "pa" pega por inicio con "pagar" (tarea); "despertar" no.
    await t.enterText(find.byType(TextField), 'pagar');
    await t.pumpAndSettle();
    expect(find.widgetWithText(FilterChip, 'Tareas 1'), findsOneWidget);
  });

  testWidgets('sin resultados: ¿Quisiste decir…? y crear tarea', (t) async {
    await t.pumpWidget(_app());
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'plsas');
    await t.pumpAndSettle();
    expect(find.text('¿Quisiste decir «pilas»?'), findsOneWidget);
    expect(find.textContaining('Crear tarea'), findsOneWidget);
    await t.tap(find.text('¿Quisiste decir «pilas»?'));
    await t.pumpAndSettle();
    expect(find.text('Comprar pilas'), findsOneWidget);
  });

  testWidgets('las búsquedas recientes quedan en el teléfono', (t) async {
    await t.pumpWidget(_app());
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'pilas');
    await t.testTextInput.receiveAction(TextInputAction.search);
    await t.pumpAndSettle();
    final p = await SharedPreferences.getInstance();
    expect(p.getStringList(kBusquedasRecientes), ['pilas']);
    await t.enterText(find.byType(TextField), '');
    await t.pumpAndSettle();
    expect(find.text('RECIENTES'), findsOneWidget);
    expect(find.text('pilas'), findsOneWidget);
  });
}
