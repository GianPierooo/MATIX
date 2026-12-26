// "Dividir en pasos" con un repositorio falso: no escribe en la base.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/tareas/data/tareas_repository.dart';
import 'package:matix/features/tareas/domain/tarea.dart';
import 'package:matix/features/tareas/presentation/dividir_en_pasos_sheet.dart';
import 'package:matix/features/tareas/providers/tareas_providers.dart';

class _RepoFalso extends Fake implements TareasRepository {
  final creadas = <(String, int)>[];

  @override
  Future<Subtarea> crearSubtarea({
    required String tareaId,
    required String titulo,
    int orden = 0,
  }) async {
    creadas.add((titulo, orden));
    return Subtarea(
      id: 's$orden',
      tareaId: tareaId,
      titulo: titulo,
      orden: orden,
      creadaEn: DateTime(2026),
    );
  }
}

Widget _app(_RepoFalso repo, String titulo) => ProviderScope(
  overrides: [
    tareasRepositoryProvider.overrideWithValue(repo),
    subtareasDeProvider.overrideWith(
      (ref, id) async => [
        Subtarea(
          id: 'x',
          tareaId: id,
          titulo: 'Ya estaba',
          creadaEn: DateTime(2026),
        ),
      ],
    ),
  ],
  child: MaterialApp(
    home: Scaffold(
      body: DividirEnPasosSheet(tareaId: 't1', titulo: titulo),
    ),
  ),
);

void main() {
  testWidgets('con plantilla: propone, se quita uno y se guardan como '
      'subtareas después de las que ya había', (t) async {
    final repo = _RepoFalso();
    await t.pumpWidget(_app(repo, 'Mudanza al nuevo depa'));
    await t.pumpAndSettle();
    expect(find.textContaining('Te propongo'), findsOneWidget);
    final antes = find.byTooltip('Quitar paso 1').evaluate().length;
    expect(antes, 1);
    final total = find.byType(TextField).evaluate().length - 1;
    expect(total, greaterThanOrEqualTo(2));

    await t.tap(find.byTooltip('Quitar paso 1'));
    await t.pumpAndSettle();
    await t.tap(find.textContaining('Guardar'));
    await t.pumpAndSettle();
    expect(repo.creadas.length, total - 1);
    expect(repo.creadas.first.$2, 1); // va después de "Ya estaba"
  });

  testWidgets('sin plantilla: no inventa y se escriben rápido', (t) async {
    final repo = _RepoFalso();
    await t.pumpWidget(_app(repo, 'Pagar la luz'));
    await t.pumpAndSettle();
    expect(find.textContaining('Escribe los pasos'), findsOneWidget);
    expect(find.byTooltip('Quitar paso 1'), findsNothing);
    expect(find.text('Guardar pasos'), findsOneWidget);

    await t.enterText(
      find.byType(TextField).last,
      'ver el recibo; pagar en la app',
    );
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pumpAndSettle();
    await t.tap(find.text('Guardar 2 pasos'));
    await t.pumpAndSettle();
    expect(repo.creadas, [('Ver el recibo', 1), ('Pagar en la app', 2)]);
  });
}
