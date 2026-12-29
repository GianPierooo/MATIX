// La hoja de anotar con varias cosas a la vez: una tarjeta por cosa, se
// guardan todas, se deshacen por separado y nada se pierde.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:matix/features/asistente/aprendizaje/aprendizaje_providers.dart';
import 'package:matix/features/asistente/aprendizaje/aprendizaje_repository.dart';
import 'package:matix/features/asistente/aprendizaje/palabras.dart';
import 'package:matix/features/asistente/entender/cosa.dart';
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
import '../asistente/voz_chat.dart' show CuentasVoz, MemAprendizaje, MemAlmacen;

class MundoHoja {
  MundoHoja({this.confirma = false, this.aprende, this.mas = const []});

  /// Otros reemplazos (hábitos de prueba).
  final List<Override> mas;

  final AprendizajeRepository? aprende;

  /// "Confirmar pagos y deudas antes de guardar".
  final bool confirma;
  final tareas = MemTareas();
  final eventos = MemEventos();
  final movs = MemMovs();
  final nutri = MemNutricion();
  final deudas = MemDeudas();
  final plan = MemPlan();
  final metasCompra = MemMetasCompra();
  final metas = MemMetas();
  final avisos = <String>{};
  Future<List<DateTime>> Function(Cosa c)? proponer;
  var programados = <Programado>[];

  late final guardador = GuardadorCosas(
    tareas: tareas,
    eventos: eventos,
    movimientos: movs,
    nutricion: nutri,
    planificacion: plan,
    metasCompra: metasCompra,
    metas: () => metas,
    avisarPago: (p) async => avisos.add(p.id),
    quitarAvisosPago: (id) async => avisos.remove(id),
    proponer: proponer,
    deudaPorFrase: FinanzasChat(
      movimientos: movs,
      catalogo: CuentasVoz(),
      planificacion: plan,
      deudas: deudas,
    ).anotarDeuda,
  );
  late final datos = DatosAreas(
    arbol: ArbolCategorias(CuentasVoz.categorias),
    alimentos: nutri.cat,
    programados: programados,
    deudas: deudas.lista,
    nombres: const ['Tambora'],
  );

  Future<void> abrir(
    WidgetTester t, {
    Size tam = const Size(1200, 2800),
    double teclado = 0,
  }) async {
    programados = await plan.listarProgramados();
    SharedPreferences.setMockInitialValues({
      'matix_confirmar_pagos': confirma,
    });
    await initializeDateFormatting('es');
    t.view.physicalSize = tam;
    if (tam.width < 1000) {
      t.view.devicePixelRatio = 1;
      t.view.viewInsets = FakeViewPadding(bottom: teclado);
    }
    addTearDown(t.view.reset);
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          guardadorCosasProvider.overrideWithValue(guardador),
          datosAreasYaProvider.overrideWithValue(datos),
          leerDatosAreasProvider.overrideWithValue(() async => datos),
          if (aprende != null)
            aprendizajeRepoProvider.overrideWithValue(aprende!),
          ...mas,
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
    final m = MundoHoja();
    await m.abrir(t);
    await m.escribir(t, tres);
    expect(find.byType(TarjetaCosa), findsNWidgets(3));
    await m.tocar(t, 'Guardar 3 cosas');

    expect(m.movs.lista.single.monto, 25);
    expect(m.eventos.lista.single.titulo, contains('Rosa'));
    expect((await m.tareas.listar()).single.titulo, 'Comprar pan');
    // Dice qué guardó y para cuándo, no solo cuántas.
    final aviso = t.widget<Text>(find.textContaining('Guardé:')).data!;
    expect(aviso.split('\n'), hasLength(4));
    expect(aviso, contains('25'));
    expect(aviso, matches(RegExp(r'Rosa, .* 4 pm')));
    expect(aviso, contains('\nComprar pan'));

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
    final m = MundoHoja();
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
    final m = MundoHoja();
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
    final m = MundoHoja();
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
    final m = MundoHoja();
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
    final m = MundoHoja();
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
    final m = MundoHoja();
    await m.abrir(t);
    await m.escribir(t, 'comprar pan y me prestaron 100');
    expect(find.text('Dime a quién le debes'), findsOneWidget);
    await m.tocar(t, 'Guardar');
    expect(m.deudas.lista, isEmpty);
    expect(m.movs.lista, isEmpty);
    expect(find.byType(TarjetaCosa), findsOneWidget);
    await t.pump(const Duration(seconds: 8));
  });

  testWidgets('compra y cada fin de mes: tarea y pago, con el día y la repetición', (
    t,
  ) async {
    final m = MundoHoja();
    await m.abrir(t);
    await m.escribir(
      t,
      'compra huevos leche y pan\ncada fin de mes pagar la cochera 200\n'
      'se me olvido anotar que ayer gaste 35 en gasolina',
    );
    expect(find.byType(TarjetaCosa), findsNWidgets(3));
    await m.tocar(t, 'Guardar 3 cosas');
    final tareas = await m.tareas.listar();
    expect(tareas.single.titulo, 'Comprar huevos leche y pan');
    final p = m.plan.nuevos.values.single;
    expect((p.nombre, p.monto, p.diaAncla), ('Cochera', 200, 31));
    expect(p.frecuencia, Frecuencia.mensual);
    final hoy = DateTime.now().toUtc().subtract(const Duration(hours: 5));
    final ayer = hoy.subtract(const Duration(days: 1));
    expect(m.movs.lista.single.monto, 35);
    expect(m.movs.lista.single.fecha.day, ayer.day);
    await t.pump(const Duration(seconds: 8));
  });

  testWidgets('devolver sin deuda anotada se queda en la hoja', (t) async {
    final m = MundoHoja();
    await m.abrir(t);
    await m.escribir(t, 'comprar pan y le devolvi 50 a mi primo');
    expect(find.textContaining('No tengo una deuda con'), findsOneWidget);
    await m.tocar(t, 'Guardar');
    expect(find.byType(TarjetaCosa), findsOneWidget);
    expect(m.deudas.lista, isEmpty);
    await t.pump(const Duration(seconds: 8));
  });

  testWidgets('un pago con su aviso: se guarda y Deshacer quita los dos', (
    t,
  ) async {
    final m = MundoHoja();
    await m.abrir(t);
    await m.escribir(t, 'mañana pago 60 de agua');
    expect(await m.tareas.listar(), isEmpty);
    await m.tocar(t, 'Guardar pago');
    expect(m.plan.nuevos.values.single.monto, 60);
    expect(m.avisos, hasLength(1));
    await m.tocar(t, 'Deshacer');
    expect(m.plan.nuevos, isEmpty);
    expect(m.avisos, isEmpty);
    await t.pump(const Duration(seconds: 8));
  });

  testWidgets('un proyecto mal oído se guarda con su nombre', (t) async {
    final m = MundoHoja();
    await m.abrir(t);
    await m.escribir(t, 'avanzar el logo de tanbora mañana');
    await m.tocar(t, 'Guardar tarea');
    expect((await m.tareas.listar()).single.titulo, contains('Tambora'));
    await t.pump(const Duration(seconds: 8));
  });

  testWidgets('lo dudoso se ve antes aunque la tarjeta esté apagada', (
    t,
  ) async {
    final m = MundoHoja();
    await m.abrir(t);
    await m.escribir(t, 'mi objetivo del próximo año conseguir más clientes');
    expect(find.text('Sin guardar, revísalo'), findsOneWidget);
    expect(find.text('Corregir'), findsOneWidget);
    expect(await m.tareas.listar(), isEmpty);
    await m.tocar(t, 'Cancelar');
    expect(await m.tareas.listar(), isEmpty);
    await t.pump(const Duration(seconds: 8));
  });

  testWidgets('la meta se ve antes de guardar', (t) async {
    final m = MundoHoja();
    await m.abrir(t);
    await m.escribir(t, 'quiero ahorrar 500 para marzo');
    expect(find.textContaining('marzo'), findsWidgets);
    expect(m.metasCompra.filas, isEmpty);
    await m.tocar(t, 'Guardar meta');
    expect(m.metasCompra.filas.values.single['monto'], 500);
    await m.tocar(t, 'Deshacer');
    expect(m.metasCompra.filas, isEmpty);
    await t.pump(const Duration(seconds: 8));
  });

  for (final (boton, esMeta) in [('Es una meta', true), ('Es una tarea', false)]) {
    testWidgets('si duda entre meta y tarea, dos botones: $boton', (t) async {
      final m = MundoHoja();
      await m.abrir(t);
      await m.escribir(t, 'quiero aprender inglés');
      expect(find.text('Es una meta'), findsOneWidget);
      expect(find.text('Es una tarea'), findsOneWidget);
      await m.tocar(t, boton);
      expect(find.text('Es una meta'), findsNothing);
      await m.tocar(t, esMeta ? 'Guardar meta' : 'Guardar tarea');
      expect(m.metas.filas, hasLength(esMeta ? 1 : 0));
      expect(await m.tareas.listar(), hasLength(esMeta ? 0 : 1));
      await t.pump(const Duration(seconds: 8));
    });
  }

  testWidgets('la hora propuesta se ve antes de guardar y es la que queda', (
    t,
  ) async {
    final m = MundoHoja();
    m.proponer = (c) async => [c.dia!.add(const Duration(hours: 16))];
    await m.abrir(t);
    await m.escribir(t, 'lavar la ropa mañana en la tarde y comprar pan');
    await t.pump(const Duration(milliseconds: 500));
    expect(find.textContaining('te propongo 4 pm'), findsOneWidget);
    await m.tocar(t, 'Guardar 2 cosas');
    expect(find.textContaining('Lavar la ropa, mañana 4 pm'), findsOneWidget);
    await t.pump(const Duration(seconds: 8));
  });

  testWidgets('en pantalla chica con teclado, Guardar sigue a la vista', (
    t,
  ) async {
    final m = MundoHoja();
    m.proponer = (c) async => [c.dia!.add(const Duration(hours: 16))];
    await m.abrir(t, tam: const Size(360, 640), teclado: 260);
    await m.escribir(
      t,
      'lavar la ropa mañana en la tarde, mañana pago 60 de agua, '
      'quiero aprender inglés y le debo 50 a Luis para el viernes',
    );
    await t.pump(const Duration(milliseconds: 500));
    expect(t.takeException(), isNull);
    final b = find.ancestor(
      of: find.textContaining('Guardar 3 cosas'),
      matching: find.byType(FilledButton),
    );
    expect(b, findsOneWidget);
    expect(t.getRect(b).bottom, lessThanOrEqualTo(640 - 260));
    expect(b.hitTestable(), findsOneWidget);
    await m.tocar(t, 'Guardar 3 cosas');
    expect(t.takeException(), isNull);
    // La meta en duda se queda en la hoja con sus dos botones.
    expect(find.text('Es una meta'), findsOneWidget);
    expect(m.metas.filas, isEmpty);
    await t.pump(const Duration(seconds: 8));
  });

  testWidgets('lo que aprendió se ve en la hoja y se puede rechazar', (
    t,
  ) async {
    final repo = AprendizajeRepository(
      remoto: MemAprendizaje(),
      almacen: MemAlmacen(),
    );
    aprenderPalabras(const [Palabra('paje', 'pasaje')], repo, ensenada: true);
    aprenderPalabras(const [Palabra('sulamar', 'Zulimar')], repo);
    await repo.listar();
    final m = MundoHoja(aprende: repo);
    await m.abrir(t);
    await m.escribir(t, 'gasté 5 en paje');
    expect(find.text('Entendí «pasaje» donde oí «paje».'), findsOneWidget);
    await m.tocar(t, 'Déjalo así');
    expect(find.textContaining('Entendí'), findsNothing);
    expect(palabrasDe(repo).map((p) => p.oida), ['sulamar']);

    await m.escribir(t, 'gasté 9 en sulamar');
    expect(find.text('¿«sulamar» era «Zulimar»?'), findsOneWidget);
    await m.tocar(t, 'Sí');
    expect(
      t.widget<TextField>(find.byType(TextField)).controller!.text,
      'gasté 9 en Zulimar',
    );
    expect(palabrasDe(repo).single.segura, isTrue);
    await t.pump(const Duration(seconds: 8));
  });
}
