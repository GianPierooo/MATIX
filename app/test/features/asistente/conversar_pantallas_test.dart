// "¿Cómo te fue?" y lo aprendido, tocando los botones.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:matix/features/asistente/aprendizaje/aprendizaje_providers.dart';
import 'package:matix/features/finanzas/providers/movimientos_providers.dart';
import 'package:matix/features/aprender/presentation/lo_que_sabe_screen.dart';
import 'package:matix/core/comandos/fechas_es.dart' as fechas;
import 'package:matix/features/asistente/conversar/asunto.dart';
import 'package:matix/features/asistente/conversar/como_te_fue_sheet.dart';
import 'package:matix/features/asistente/conversar/conversador.dart';
import 'package:matix/features/asistente/conversar/conversar_providers.dart';
import 'package:matix/features/asistente/conversar/habitos_repository.dart';
import 'package:matix/features/planificador/domain/disponibilidad.dart';
import 'package:matix/features/tareas/providers/tareas_providers.dart';

import 'fakes_asistente.dart';
import 'voz_chat.dart';

void main() {
  late MemTareas tareas;
  late HabitosRepository habitos;
  late String id;

  // Dentro de la prueba: así corren con su reloj.
  Future<void> armar() async {
    tareas = MemTareas();
    habitos = HabitosRepository(remoto: MemHabitos(), almacen: MemAlmacen());
    id = (await tareas.crear(titulo: 'Preparar la exposición')).id;
  }

  Widget app(Widget w) => ProviderScope(
    overrides: [
      tareasRepositoryProvider.overrideWithValue(tareas),
      habitosRepoProvider.overrideWithValue(habitos),
      categoriasProvider.overrideWith((ref) async => []),
      movimientosListProvider.overrideWith((ref) async => []),
      aliasAprendidosProvider.overrideWith((ref) async => []),
      agendaLibreProvider.overrideWithValue(
        () async =>
            AgendaLibre(disponibilidad: DisponibilidadSemanal.porDefecto),
      ),
    ],
    child: MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (c) => ListView(
            children: [
              w,
              TextButton(
                onPressed: () => mostrarComoTeFue(c, id),
                child: const Text('Abrir'),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Future<void> tocar(WidgetTester t, String s) async {
    await t.tap(find.text(s));
    await t.pumpAndSettle();
  }

  testWidgets('la terminé: la completa y anota cuánto tomó', (t) async {
    await armar();
    await t.pumpWidget(app(const SizedBox()));
    await tocar(t, 'Abrir');
    await tocar(t, 'La terminé');
    expect((await tareas.obtener(id)).completada, isTrue);
    await tocar(t, '1 hora');
    final l = await habitos.listar();
    expect(l.firstWhere((h) => h.que == 'minutos').valor, '60');
    expect(find.text('¿Cuánto te tomó?'), findsNothing);
  });

  testWidgets('sin ganas: ofrece 10 minutos y los separa', (t) async {
    await armar();
    await t.pumpWidget(app(const SizedBox()));
    await tocar(t, 'Abrir');
    await tocar(t, 'No pude');
    await tocar(t, 'No tuve ganas');
    expect(find.textContaining('Solo 10 minutos'), findsOneWidget);
    await t.tap(find.byType(OutlinedButton).first);
    await t.pumpAndSettle();
    final x = await tareas.obtener(id);
    expect(x.bloqueFin!.difference(x.bloqueInicio!).inMinutes, 10);
    expect(
      x.bloqueInicio!.isAfter(fechas.limaAInstante(fechas.ahoraLima())),
      isTrue,
    );
  });

  testWidgets('me faltó algo: queda como paso', (t) async {
    await armar();
    await t.pumpWidget(app(const SizedBox()));
    await tocar(t, 'Abrir');
    await tocar(t, 'No pude');
    await tocar(t, 'Me faltó algo');
    await t.enterText(find.byType(TextField), 'el proyector');
    await t.pump();
    await tocar(t, 'Ponerlo como paso');
    expect(
      (await tareas.listarSubtareasDe(id)).single.titulo,
      'Conseguir: el proyector',
    );
  });

  testWidgets('lo aprendido se ve y se olvida', (t) async {
    SharedPreferences.setMockInitialValues({});
    await armar();
    for (var i = 0; i < 5; i++) {
      await habitos.anotar(Asunto.tramite, 'minutos', 'dato', valor: '45');
    }
    await t.pumpWidget(
      app(const SizedBox(height: 560, child: LoQueSabeScreen())),
    );
    await t.pumpAndSettle();
    expect(find.textContaining('45 minutos'), findsOneWidget);
    await t.tap(find.byTooltip('Olvidar'));
    await t.pumpAndSettle();
    expect(find.textContaining('45 minutos'), findsNothing);
    expect(await habitos.listar(), isEmpty);
  });
}
