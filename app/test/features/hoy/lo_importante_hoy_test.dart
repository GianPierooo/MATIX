import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/hoy/domain/aviso_hoy.dart';
import 'package:matix/features/hoy/presentation/hoy_bloques.dart';
import 'package:matix/features/hoy/providers/avisos_hoy_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Widget app(List<AvisoHoy> avisos, {void Function()? alTocar}) =>
      ProviderScope(
        overrides: [
          avisosHoyProvider.overrideWith((ref) async {
            final d = await ref.watch(descartadosHoyProvider.future);
            return ordenarAvisos(avisos, descartados: d);
          }),
        ],
        child: const MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: LoImportanteHoy())),
        ),
      );

  AvisoHoy aviso(String id, int p, {Future<void> Function()? f}) => AvisoHoy(
    id: id,
    area: AreaAviso.plata,
    prioridad: p,
    titulo: 'Aviso $id',
    accion: 'Hacer $id',
    alAccionar: f,
  );

  testWidgets('muestra hasta 3 por urgencia y "y N más"', (t) async {
    await t.pumpWidget(
      app([aviso('a', 10), aviso('b', 90), aviso('c', 50), aviso('d', 70)]),
    );
    await t.pumpAndSettle();
    expect(find.text('LO IMPORTANTE HOY'), findsOneWidget);
    expect(find.text('Aviso b'), findsOneWidget);
    expect(find.text('Aviso d'), findsOneWidget);
    expect(find.text('Aviso c'), findsOneWidget);
    expect(find.text('Aviso a'), findsNothing);
    expect(find.text('y 1 más'), findsOneWidget);
  });

  testWidgets('el botón corre la acción en un toque', (t) async {
    var hecho = 0;
    await t.pumpWidget(app([aviso('a', 90, f: () async => hecho++)]));
    await t.pumpAndSettle();
    await t.tap(find.text('Hacer a'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));
    expect(hecho, 1);
    // Se pone verde con "Hecho" un momento y luego se refresca.
    expect(find.text('Hecho'), findsOneWidget);
    await t.pump(const Duration(milliseconds: 1200));
    await t.pumpAndSettle();
  });

  testWidgets('deslizar lo descarta por hoy', (t) async {
    await t.pumpWidget(app([aviso('a', 90), aviso('b', 40)]));
    await t.pumpAndSettle();
    await t.drag(find.text('Aviso a'), const Offset(-600, 0));
    await t.pumpAndSettle();
    expect(find.text('Aviso a'), findsNothing);
    expect(find.text('Aviso b'), findsOneWidget);
  });

  testWidgets('sin avisos no ocupa lugar', (t) async {
    await t.pumpWidget(app(const []));
    await t.pumpAndSettle();
    expect(find.text('LO IMPORTANTE HOY'), findsNothing);
  });
}
