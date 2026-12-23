// La hoja de anotar con varias cosas a la vez: una tarjeta por cosa, se
// guardan todas, se deshacen por separado y nada se pierde.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:matix/features/asistente/entender/entender_providers.dart';
import 'package:matix/features/asistente/entender/guardar_cosas.dart';
import 'package:matix/features/captura/presentation/captura_sheet.dart';
import 'package:matix/features/captura/presentation/tarjeta_cosa.dart';
import 'package:matix/features/finanzas/application/finanzas_chat.dart';
import 'package:matix/features/finanzas/domain/catalogo_finanzas.dart';
import 'package:matix/features/finanzas/domain/deudas.dart';
import 'package:matix/features/finanzas/domain/planificacion.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../agenda/comandos_agenda_test.dart' show MemEventos;
import '../asistente/fakes_asistente.dart';
import '../asistente/voz_chat.dart' show CuentasVoz;

class _Mundo {
  final tareas = MemTareas();
  final eventos = MemEventos();
  final movs = MemMovs();
  final nutri = MemNutricion();
  final deudas = MemDeudas();
  final plan = MemPlan();
  var programados = <Programado>[];

  late final guardador = GuardadorCosas(
    tareas: tareas,
    eventos: eventos,
    movimientos: movs,
    nutricion: nutri,
    planificacion: plan,
    deudaPorFrase: FinanzasChat(
      movimientos: movs,
      catalogo: CuentasVoz(),
      planificacion: plan,
      deudas: deudas,
    ).intentar,
  );
  late final datos = DatosAreas(
    arbol: ArbolCategorias(CuentasVoz.categorias),
    alimentos: nutri.cat,
    programados: programados,
    deudas: deudas.lista,
  );

  Future<void> abrir(WidgetTester t) async {
    programados = await plan.listarProgramados();
    SharedPreferences.setMockInitialValues({});
    await initializeDateFormatting('es');
    t.view.physicalSize = const Size(1200, 2800);
    addTearDown(t.view.reset);
    await t.pumpWidget(
      ProviderScope(
        overrides: [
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
    await t.pump();
    await t.pump(const Duration(seconds: 1));
  }

  Future<void> escribir(WidgetTester t, String s) async {
    await t.enterText(find.byType(TextField), s);
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
  }

  Future<void> tocar(WidgetTester t, String s) async {
    await t.tap(find.text(s).last);
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    await t.pump(const Duration(seconds: 1));
  }
}

void main() {
  const tres =
      'gasté 25 en taxi, reunión con Rosa el viernes 4pm y comprar pan';

  testWidgets('tres cosas: tres tarjetas, se guardan y se deshacen', (t) async {
    final m = _Mundo();
    await m.abrir(t);
    await m.escribir(t, tres);
    expect(find.byType(TarjetaCosa), findsNWidgets(3));
    await m.tocar(t, 'Guardar 3 cosas');

    expect(m.movs.lista.single.monto, 25);
    expect(m.eventos.lista.single.titulo, contains('Rosa'));
    expect((await m.tareas.listar()).single.titulo, 'Comprar pan');
    expect(find.text('Guardé 3 cosas'), findsOneWidget);

    await m.tocar(t, 'Deshacer');
    expect(find.text('¿Qué deshago?'), findsOneWidget);
    await t.tap(find.textContaining('Comprar pan').last);
    await t.pump(const Duration(seconds: 1));
    expect(await m.tareas.listar(), isEmpty);
    expect(m.movs.lista, hasLength(1), reason: 'solo se deshizo una');
    await m.tocar(t, 'Deshacer todo');
    expect(m.movs.lista, isEmpty);
    expect(m.eventos.papelera, hasLength(1));
    await t.pump(const Duration(seconds: 8));
  });

  testWidgets('quitar una tarjeta no la guarda y se puede recuperar', (
    t,
  ) async {
    final m = _Mundo();
    await m.abrir(t);
    await m.escribir(t, tres);
    await t.tap(find.byTooltip('Quitar').first);
    await t.pump(const Duration(milliseconds: 400));
    expect(find.byType(TarjetaCosa), findsNWidgets(2));
    await m.tocar(t, 'Recuperar la que quité');
    expect(find.byType(TarjetaCosa), findsNWidgets(3));
    await t.tap(find.byTooltip('Quitar').first);
    await t.pump(const Duration(milliseconds: 400));
    await m.tocar(t, 'Guardar 2 cosas');
    expect(m.movs.lista, isEmpty);
    expect(m.eventos.lista, hasLength(1));
    await t.pump(const Duration(seconds: 8));
  });

  testWidgets('lo que falta se queda en la hoja; lo demás se guarda', (
    t,
  ) async {
    final m = _Mundo();
    await m.abrir(t);
    await m.escribir(t, 'comprar pan y pagué el taxi');
    expect(find.text('Dime cuánto fue'), findsOneWidget);
    await m.tocar(t, 'Guardar');
    expect((await m.tareas.listar()).single.titulo, 'Comprar pan');
    // La hoja sigue abierta con el gasto pendiente.
    expect(find.byType(TarjetaCosa), findsOneWidget);
    expect(find.text('Dime cuánto fue'), findsOneWidget);

    // Se toca, se pone el monto y se guarda.
    await t.tap(find.byType(TarjetaCosa));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    await t.enterText(find.widgetWithText(TextField, 'Monto'), '12');
    await m.tocar(t, 'Listo');
    await m.tocar(t, 'Guardar gasto');
    expect(m.movs.lista.single.monto, 12);
    await t.pump(const Duration(seconds: 8));
  });

  testWidgets('corregir el tipo en una tarjeta manda', (t) async {
    final m = _Mundo();
    await m.abrir(t);
    await m.escribir(t, 'comprar pan y llamar a Rosa');
    await t.tap(find.byType(TarjetaCosa).first);
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    await t.tap(find.widgetWithText(ChoiceChip, 'Apunte'));
    await t.pump();
    await m.tocar(t, 'Listo');
    // Sigue corregida aunque se escriba algo más.
    await m.escribir(t, 'comprar pan y llamar a Rosa mañana');
    expect(
      t.widget<TarjetaCosa>(find.byType(TarjetaCosa).first).cosa.tipo.name,
      'apunte',
    );
  });

  // Tal como llega a veces el dictado: sin tildes.
  testWidgets('un préstamo dicho con otra cosa es su propia tarjeta', (
    t,
  ) async {
    final m = _Mundo();
    await m.abrir(t);
    await m.escribir(t, 'dentista manana 5pm y me presto 100 mi hermano');
    expect(find.byType(TarjetaCosa), findsNWidgets(2));
    await m.tocar(t, 'Guardar 2 cosas');
    expect(m.eventos.lista.single.titulo, 'Dentista');
    final d = m.deudas.lista.single;
    expect((d.persona, d.monto, d.direccion), (
      'Mi hermano',
      100.0,
      DireccionDeuda.debo,
    ));
    expect(m.movs.lista, isEmpty);
    await t.pump(const Duration(seconds: 8));
  });

  testWidgets('cada línea es lo suyo y la luz no toma los 100', (t) async {
    final m = _Mundo();
    await m.abrir(t);
    await m.escribir(
      t,
      'cuanto puedo gastar hoy\npague la luz y me presto 100 mi hermano\n'
      'que tengo el viernes',
    );
    expect(find.byType(TarjetaCosa), findsNWidgets(4));
    await m.tocar(t, 'Guardar 2 cosas');
    // Lo que vale el recibo fijo de prueba.
    expect(m.movs.lista.single.monto, 80);
    expect(m.movs.lista.single.nota, isNot(contains('hermano')));
    expect(m.deudas.lista.single.monto, 100);
    await t.pump(const Duration(seconds: 8));
  });

  testWidgets('sin saber quién prestó, se queda en la hoja', (t) async {
    final m = _Mundo();
    await m.abrir(t);
    await m.escribir(t, 'comprar pan y me prestaron 100');
    expect(find.text('Dime a quién le debes'), findsOneWidget);
    await m.tocar(t, 'Guardar');
    expect(m.deudas.lista, isEmpty);
    expect(m.movs.lista, isEmpty);
    expect(find.byType(TarjetaCosa), findsOneWidget);
    await t.pump(const Duration(seconds: 8));
  });

  testWidgets('compra y cada fin de mes: tareas, con el día y la repetición', (
    t,
  ) async {
    final m = _Mundo();
    await m.abrir(t);
    await m.escribir(
      t,
      'compra huevos leche y pan\ncada fin de mes pagar el alquiler 800\n'
      'se me olvido anotar que ayer gaste 35 en gasolina',
    );
    expect(find.byType(TarjetaCosa), findsNWidgets(3));
    await m.tocar(t, 'Guardar 3 cosas');
    final tareas = await m.tareas.listar();
    expect(tareas.map((x) => x.titulo).toSet(), {
      'Comprar huevos leche y pan',
      'Pagar el alquiler 800',
    });
    expect(
      tareas.firstWhere((x) => x.titulo.startsWith('Pagar')).repeticion?.name,
      'mensual',
    );
    final hoy = DateTime.now().toUtc().subtract(const Duration(hours: 5));
    final ayer = hoy.subtract(const Duration(days: 1));
    expect(m.movs.lista.single.monto, 35);
    expect(m.movs.lista.single.fecha.day, ayer.day);
    await t.pump(const Duration(seconds: 8));
  });

  testWidgets('devolver sin deuda anotada se queda en la hoja', (t) async {
    final m = _Mundo();
    await m.abrir(t);
    await m.escribir(t, 'comprar pan y le devolvi 50 a mi primo');
    expect(find.textContaining('No tengo una deuda con'), findsOneWidget);
    await m.tocar(t, 'Guardar');
    expect(find.byType(TarjetaCosa), findsOneWidget);
    expect(m.deudas.lista, isEmpty);
    await t.pump(const Duration(seconds: 8));
  });
}
