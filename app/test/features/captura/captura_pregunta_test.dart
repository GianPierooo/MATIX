// La hoja de anotar guarda y, si falta algo útil, pregunta en una hoja corta.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:matix/core/comandos/fechas_es.dart' as fechas;
import 'package:matix/features/asistente/conversar/conversador.dart';
import 'package:matix/features/asistente/conversar/conversar_providers.dart';
import 'package:matix/features/asistente/entender/entender_providers.dart';
import 'package:matix/features/asistente/entender/guardar_cosas.dart';
import 'package:matix/features/captura/presentation/captura_sheet.dart';
import 'package:matix/features/finanzas/domain/catalogo_finanzas.dart';
import 'package:matix/features/matix/data/matix_chat_local.dart';
import 'package:matix/features/matix/providers/asistente_providers.dart';
import 'package:matix/features/matix/providers/matix_chat_providers.dart';
import 'package:matix/features/planificador/domain/disponibilidad.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../agenda/comandos_agenda_test.dart' show MemEventos;
import '../asistente/avisos_planeados.dart';
import '../asistente/fakes_asistente.dart';
import '../asistente/voz_chat.dart' show CuentasVoz, MemAlmacen;

void main() {
  late MemTareas tareas;
  late MemEventos eventos;

  Future<void> anotar(WidgetTester t, String s) async {
    SharedPreferences.setMockInitialValues({});
    await initializeDateFormatting('es');
    t.view.physicalSize = const Size(1200, 2800);
    addTearDown(t.view.reset);
    tareas = MemTareas();
    eventos = MemEventos();
    final nutri = MemNutricion();
    final charla = Conversador(
      tareas: tareas,
      eventos: eventos,
      almacen: MemAlmacen(),
      agenda: () async =>
          AgendaLibre(disponibilidad: DisponibilidadSemanal.porDefecto),
    );
    final guardador = GuardadorCosas(
      tareas: tareas,
      eventos: eventos,
      movimientos: MemMovs(),
      nutricion: nutri,
      planificacion: MemPlan(),
      proponer: (c) => charla.horasPara(c, fechas.ahoraLima()),
    );
    final datos = DatosAreas(
      arbol: ArbolCategorias(CuentasVoz.categorias),
      alimentos: nutri.cat,
    );
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          asistenteLocalProvider.overrideWithValue(true),
          conversadorProvider.overrideWithValue(charla),
          matixChatRepositoryProvider.overrideWithValue(
            MatixChatLocal(
              tareas: tareas,
              crearApunte: (_) async => 'a',
              guardador: guardador,
              conversador: charla,
            ),
          ),
          guardadorCosasProvider.overrideWithValue(guardador),
          datosAreasYaProvider.overrideWithValue(datos),
          leerDatosAreasProvider.overrideWithValue(() async => datos),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (c) => TextButton(
                onPressed: () => abrirCaptura(c),
                child: const Text('abrir'),
              ),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('abrir'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), s);
    await t.pump(const Duration(milliseconds: 500));
    await t.tap(find.textContaining('Guardar').last);
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    await t.pump(const Duration(seconds: 1));
  }

  Future<void> tocar(WidgetTester t, String s) async {
    await t.tap(find.text(s).last);
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    await t.pump(const Duration(seconds: 1));
  }

  testWidgets('pregunta, responde con un toque y Deshacer quita todo', (
    t,
  ) async {
    await anotar(t, 'lavar la ropa');
    expect((await tareas.listar()).single.titulo, 'Lavar la ropa');
    expect(find.textContaining('¿Cuándo lo haces?'), findsOneWidget);
    await t.enterText(find.byType(TextField), 'mañana');
    await t.tap(find.byTooltip('Enviar'));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    await t.pump(const Duration(seconds: 1));
    expect((await tareas.listar()).single.venceEn, isNotNull);
    expect(find.byType(TextField), findsNothing);
    await tocar(t, 'Deshacer');
    expect(await tareas.listar(), isEmpty);
    await t.pump(const Duration(seconds: 8));
  });

  testWidgets('Así está bien cierra y no toca lo guardado', (t) async {
    await anotar(t, 'lavar la ropa');
    await tocar(t, 'Así está bien');
    expect(find.byType(TextField), findsNothing);
    expect((await tareas.listar()).single.venceEn, isNull);
    await t.pump(const Duration(seconds: 8));
  });

  testWidgets('cerrar tocando fuera deja la tarea guardada', (t) async {
    await anotar(t, 'lavar la ropa');
    await t.tapAt(const Offset(10, 10));
    await t.pump(const Duration(seconds: 1));
    await t.pump(const Duration(seconds: 1));
    expect(find.byType(TextField), findsNothing);
    expect((await tareas.listar()).single.titulo, 'Lavar la ropa');
    await t.pump(const Duration(seconds: 8));
  });

  Future<void> decir(WidgetTester t, String s) async {
    await t.enterText(find.byType(TextField), s);
    await t.tap(find.byTooltip('Enviar'));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    await t.pump(const Duration(seconds: 1));
  }

  Future<DateTime> suena() async => fechas.ahoraLima(
    avisosPlaneados(
      await tareas.listar(),
      await eventos.listar(),
      DateTime.now().toUtc(),
    ).values.single,
  );

  testWidgets('en la tarde: Así está bien deja la hora y el aviso programado', (
    t,
  ) async {
    await anotar(t, 'lavar la ropa');
    await decir(t, 'mañana en la tarde');
    for (final h in ['3 pm', '4 pm', '5 pm']) {
      expect(find.widgetWithText(OutlinedButton, h), findsOneWidget);
    }
    await tocar(t, 'Así está bien');
    expect(find.byType(TextField), findsNothing);
    expect(find.textContaining('3 pm'), findsOneWidget);
    final d = await suena();
    expect((d.hour, d.minute), (14, 45));
    await t.pump(const Duration(seconds: 8));
  });

  testWidgets('en la noche: tocar otra hora mueve el aviso', (t) async {
    await anotar(t, 'lavar la ropa');
    await decir(t, 'mañana en la noche');
    await tocar(t, '8 pm');
    final d = await suena();
    expect((d.hour, d.minute), (19, 45));
    await t.pump(const Duration(seconds: 8));
  });

  testWidgets('cerrar sin contestar la hora: se ve cuál quedó y suena', (
    t,
  ) async {
    await anotar(t, 'mañana temprano lavar la ropa');
    await t.tapAt(const Offset(10, 10));
    await t.pump(const Duration(seconds: 1));
    await t.pump(const Duration(seconds: 1));
    expect(find.textContaining('7 am'), findsOneWidget);
    final d = await suena();
    expect((d.hour, d.minute), (6, 45));
    await t.pump(const Duration(seconds: 8));
  });

  testWidgets('un lugar raro se ve en la hoja y se quita de un toque', (
    t,
  ) async {
    await anotar(t, 'reunión con Ana mañana a las 3 de la tarde');
    await decir(t, 'qwerty lololo');
    expect(find.textContaining('¿Dónde es?'), findsOneWidget);
    await decir(t, 'pizarra morada');
    expect(eventos.lista.single.ubicacion, 'Pizarra morada');
    await tocar(t, 'Quitar lugar');
    expect(eventos.lista.single.ubicacion, isNull);
    final d = await suena();
    expect((d.hour, d.minute), (14, 50));
    await t.pump(const Duration(seconds: 8));
  });

  testWidgets('si no falta nada, se cierra como siempre', (t) async {
    await anotar(t, 'llamar al banco mañana a las 3 de la tarde');
    expect(find.byType(TextField), findsNothing);
    expect(await tareas.listar(), hasLength(1));
    await t.pump(const Duration(seconds: 8));
  });

  testWidgets('dicho de una vez: muestra la hora puesta con sus botones', (
    t,
  ) async {
    await anotar(t, 'llamar al banco mañana en la tarde');
    expect(find.textContaining('3 pm'), findsOneWidget);
    expect(find.textContaining('¿'), findsNothing);
    var d = await suena();
    expect((d.hour, d.minute), (14, 45));
    await tocar(t, '4 pm');
    d = await suena();
    expect((d.hour, d.minute), (15, 45));
    await t.pump(const Duration(seconds: 8));
  });
}
