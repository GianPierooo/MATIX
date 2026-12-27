// "Lo que Matix sabe de ti" y los dos primeros usos: Anotar gasto y Nueva
// tarea. Con CAPTURAS=carpeta y FUENTES=carpeta deja un PNG de cada pantalla.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:matix/core/aprender/aprender_providers.dart';
import 'package:matix/core/aprender/memoria.dart';
import 'package:matix/core/aprender/motor.dart';
import 'package:matix/core/notificaciones/memoria_avisos.dart';
import 'package:matix/core/notificaciones/plan_avisos.dart'
    show AjusteAprendido, kClaveAgua;
import 'package:matix/features/avisos/application/aprender_avisos_app.dart';
import 'package:matix/features/avisos/domain/aprender_avisos.dart';
import 'package:matix/features/aprender/presentation/lo_que_sabe_screen.dart';
import 'package:matix/features/aprender/providers/lo_que_sabe_providers.dart';
import 'package:matix/features/asistente/aprendizaje/aprendizaje_providers.dart';
import 'package:matix/features/asistente/aprendizaje/aprendizaje_repository.dart';
import 'package:matix/features/asistente/conversar/asunto.dart';
import 'package:matix/features/asistente/conversar/conversar_providers.dart';
import 'package:matix/features/asistente/conversar/habitos.dart';
import 'package:matix/features/asistente/conversar/habitos_repository.dart';
import 'package:matix/features/finanzas/data/movimientos_repository.dart';
import 'package:matix/features/finanzas/domain/catalogo_finanzas.dart';
import 'package:matix/features/finanzas/domain/movimiento.dart';
import 'package:matix/features/finanzas/domain/planificacion.dart';
import 'package:matix/features/finanzas/presentation/gasto_rapido_sheet.dart';
import 'package:matix/features/finanzas/providers/movimientos_providers.dart';
import 'package:matix/features/hoy/presentation/hoy_bloques.dart';
import 'package:matix/features/hoy/providers/avisos_hoy_providers.dart';
import 'package:matix/features/tareas/data/tareas_repository.dart';
import 'package:matix/features/tareas/domain/aprendido_tareas.dart';
import 'package:matix/features/tareas/domain/selectores.dart';
import 'package:matix/features/tareas/domain/tarea.dart';
import 'package:matix/features/tareas/presentation/nueva_tarea_screen.dart';
import 'package:matix/features/tareas/providers/tareas_providers.dart';
import 'package:matix/theme/matix_colors.dart';
import 'package:matix/core/comandos/fechas_es.dart'
    show ahoraLima, limaAInstante;
import 'package:matix/features/sueno/application/recuperar_sueno.dart'
    show ajusteSuenoProvider;
import 'package:matix/features/sueno/domain/horario_sueno.dart';
import 'package:matix/features/sueno/domain/registro_sueno.dart';
import 'package:matix/features/sueno/providers/sueno_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _capturas = Platform.environment['CAPTURAS'];
final _borde = GlobalKey();
const _g = TipoMovimiento.gasto;

Future<void> _foto(WidgetTester t, String nombre) async {
  final dir = _capturas;
  if (dir == null) return;
  await t.runAsync(() async {
    final r =
        _borde.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final img = await r.toImage(pixelRatio: 2);
    final b = await img.toByteData(format: ui.ImageByteFormat.png);
    File('$dir/$nombre.png').writeAsBytesSync(b!.buffer.asUint8List());
  });
}

Future<void> _fuentes() async {
  final dir = Platform.environment['FUENTES'];
  if (_capturas == null || dir == null) return;
  Future<ByteData> f(String n) async =>
      ByteData.sublistView(File('$dir/$n').readAsBytesSync());
  await (FontLoader(
    'MaterialIcons',
  )..addFont(f('MaterialIcons-Regular.otf'))).load();
  await (FontLoader('Roboto')
        ..addFont(f('Roboto-Regular.ttf'))
        ..addFont(f('Roboto-Bold.ttf')))
      .load();
}

class _Movs extends Fake implements MovimientosRepository {
  _Movs(this.lista);
  final List<Movimiento> lista;
  final cuentas = <String?>[];

  @override
  Future<List<Movimiento>> listar() async => lista;

  @override
  Future<Movimiento> crear({
    required TipoMovimiento tipo,
    required double monto,
    required String categoria,
    required DateTime fecha,
    String nota = '',
    String? categoriaId,
    String? cuentaId,
    String? cuentaDestinoId,
    List<String> etiquetas = const [],
    Divisa? divisa,
  }) async {
    cuentas.add(cuentaId);
    return Movimiento(
      id: 'n',
      tipo: tipo,
      monto: monto,
      categoria: categoria,
      fecha: fecha,
      nota: nota,
      creadoEn: fecha,
      actualizadoEn: fecha,
      categoriaId: categoriaId,
      cuentaId: cuentaId,
    );
  }
}

class _Alias extends Fake implements AprendizajeRepository {
  final olvidados = <AliasAprendido>[];
  @override
  Future<void> olvidar(AliasAprendido a) async => olvidados.add(a);
}

class _Habitos extends Fake implements HabitosRepository {
  bool olvidado = false;
  @override
  Future<void> olvidarTodo() async => olvidado = true;
}

class _TareasRepo extends Fake implements TareasRepository {}

Movimiento _mov(int hace, String nota, String cat, String cta) {
  final f = DateTime.now().subtract(Duration(days: hace));
  return Movimiento(
    id: '$nota$hace',
    tipo: _g,
    monto: 20,
    categoria: '',
    fecha: DateTime(f.year, f.month, f.day),
    nota: nota,
    creadoEn: f,
    actualizadoEn: f,
    categoriaId: cat,
    cuentaId: cta,
  );
}

/// Hecha hace [hace] días a las [h] de Lima.
Tarea _tarea(int hace, String titulo, int h) {
  final d = DateTime.now().toUtc().subtract(Duration(days: hace));
  final fin = DateTime.utc(d.year, d.month, d.day, h + 5, 5);
  return Tarea(
    id: '$titulo$hace',
    titulo: titulo,
    completada: true,
    completadaEn: fin,
    venceEn: DateTime.utc(d.year, d.month, d.day, 14),
    creadaEn: fin.subtract(const Duration(days: 1)),
    actualizadaEn: fin,
  );
}

final _movimientos = [
  _mov(1, 'Quiosco', 'comida', 'efectivo'),
  for (var i = 1; i <= 5; i++) _mov(i * 4, 'Super Norte', 'super', 'banco'),
  for (var i = 1; i <= 3; i++) _mov(i * 5, 'Taxi App', 'taxi', 'billetera'),
];
final _tareas = [
  for (var i = 1; i <= 5; i++) _tarea(i * 3, 'Comprar pan', 18),
  for (var i = 1; i <= 2; i++) _tarea(i * 4, 'Renovar el DNI', 10),
];

void main() {
  late _Movs movs;
  late _Alias alias;
  late _Habitos habitos;
  setUpAll(() async {
    await initializeDateFormatting('es');
    await _fuentes();
  });

  Future<ProviderContainer> abrir(
    WidgetTester t,
    Widget pantalla, {
    Brightness brillo = Brightness.light,
    double letra = 1,
    Memoria memoria = const Memoria(),
    List<Movimiento>? movimientos,
    List<Tarea>? tareas,
    bool conChat = true,
    Map<String, Object> prefs = const {},
    List<Override> mas = const [],
    Map<String, CuentaAviso> cuentasAvisos = const {},
  }) async {
    SharedPreferences.setMockInitialValues({
      MemoriaAprenderNotifier.clavePrefs: memoria.aTexto(),
      ...prefs,
    });
    MatixColors.usar(brillo);
    addTearDown(() => MatixColors.usar(Brightness.light));
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    movs = _Movs(movimientos ?? _movimientos);
    alias = _Alias();
    habitos = _Habitos();
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          ...mas,
          movimientosRepoProvider.overrideWithValue(movs),
          tareasRepositoryProvider.overrideWithValue(_TareasRepo()),
          tareasProvider.overrideWith((_) async => tareas ?? _tareas),
          cuentasAvisosProvider.overrideWith((_) async => cuentasAvisos),
          categoriasFinProvider.overrideWith(
            (_) async => const [
              CategoriaFin(id: 'comida', nombre: 'Comida', tipo: _g),
              CategoriaFin(id: 'super', nombre: 'Mercado', tipo: _g),
              CategoriaFin(id: 'taxi', nombre: 'Transporte', tipo: _g),
            ],
          ),
          cuentasFinProvider.overrideWith(
            (_) async => const [
              Cuenta(id: 'billetera', nombre: 'Billetera'),
              Cuenta(id: 'banco', nombre: 'Banco'),
              Cuenta(id: 'efectivo', nombre: 'Efectivo'),
            ],
          ),
          presupuestosProvider.overrideWith((_) async => const <Presupuesto>[]),
          topeMesProvider.overrideWith((_) async => null),
          categoriasProvider.overrideWith((_) async => const <CategoriaRef>[]),
          cursosProvider.overrideWith((_) async => const <CursoRef>[]),
          proyectosProvider.overrideWith((_) async => const <ProyectoRef>[]),
          habitosRepoProvider.overrideWithValue(habitos),
          aprendizajeRepoProvider.overrideWithValue(alias),
          aliasAprendidosProvider.overrideWith(
            (_) async => [
              if (conChat)
                const AliasAprendido(
                  tipo: TipoAlias.termino,
                  clave: 'gym',
                  valor: 'Gimnasio',
                ),
            ],
          ),
          loAprendidoProvider.overrideWith(
            (_) async => [
              if (conChat)
                const Aprendido(
                  'Tus trámites te toman más o menos 1 hora',
                  'Van 3 de 5 para estar seguro',
                  seguro: false,
                  filas: [],
                ),
            ],
          ),
        ],
        child: RepaintBoundary(
          key: _borde,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: ThemeData(
              brightness: brillo,
              fontFamily: 'Roboto',
              scaffoldBackgroundColor: MatixColors.bg,
            ),
            builder: (c, w) => MediaQuery(
              data: MediaQuery.of(
                c,
              ).copyWith(textScaler: TextScaler.linear(letra)),
              child: w!,
            ),
            home: pantalla,
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    return ProviderScope.containerOf(t.element(find.byType(Scaffold).first));
  }

  Memoria guardada(ProviderContainer c) => c.read(memoriaAprenderProvider);
  const superCat = Tema(AreaAprender.plata, 'categoria', 'super norte');

  for (final brillo in Brightness.values) {
    testWidgets('todo por área, con el porqué, ${brillo.name}', (t) async {
      await abrir(t, const LoQueSabeScreen(), brillo: brillo);
      expect(find.text('Super Norte va en Mercado'), findsOneWidget);
      expect(find.text('En Super Norte pagas con Banco'), findsOneWidget);
      expect(find.text('Tus últimas 5 veces. Te lo ofrezco'), findsNWidgets(2));
      await _foto(t, 'sabe_arriba_${brillo.name}');
      await t.scrollUntilVisible(find.text('Olvidar todo'), 300);
      await t.pumpAndSettle();
      await _foto(t, 'sabe_abajo_${brillo.name}');
      expect(t.takeException(), isNull);
    });

    testWidgets('Anotar gasto ofrece lo de siempre, ${brillo.name}', (t) async {
      await abrir(t, const Scaffold(body: GastoRapidoSheet()), brillo: brillo);
      expect(find.text('Sale de Efectivo'), findsOneWidget);
      await t.enterText(find.byKey(const Key('gasto-rapido-monto')), '30');
      await t.enterText(find.byType(TextField).last, 'Super Norte');
      await t.pumpAndSettle();
      expect(find.text('Sale de Banco'), findsOneWidget);
      expect(movs.cuentas, isEmpty, reason: 'sin tocar no guarda nada');
      await _foto(t, 'gasto_${brillo.name}');
      expect(t.takeException(), isNull);
    });

    testWidgets('Nueva tarea pone la hora real, ${brillo.name}', (t) async {
      final c = await abrir(
        t,
        const NuevaTareaScreen(tituloInicial: 'Comprar leche'),
        brillo: brillo,
      );
      await t.scrollUntilVisible(
        find.text('Mañana'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await t.tap(find.text('Mañana'));
      await t.pumpAndSettle();
      expect(find.textContaining('6:00 pm'), findsWidgets);
      expect(find.textContaining('Puse las 6:00 pm'), findsOneWidget);
      await _foto(t, 'tarea_${brillo.name}');

      await t.ensureVisible(find.text('Mejor otra'));
      await t.tap(find.text('Mejor otra'));
      await t.pumpAndSettle();
      expect(find.textContaining('9:00 am'), findsWidgets);
      expect(
        find.textContaining('6:00 pm'),
        findsNothing,
        reason: 'no insiste',
      );
      expect(guardada(c).senales.single.gesto, Gesto.deshecho);
      expect(guardada(c).senales.single.tema, temaHora(Asunto.compra));
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('letra al doble: nada se corta', (t) async {
    await abrir(t, const LoQueSabeScreen(), letra: 2);
    await t.scrollUntilVisible(find.text('Olvidar todo'), 300);
    expect(t.takeException(), isNull);
    await abrir(
      t,
      const Scaffold(body: SingleChildScrollView(child: GastoRapidoSheet())),
      letra: 2,
    );
    expect(t.takeException(), isNull);
  });

  testWidgets('con dos veces solo la ofrece y no la pone', (t) async {
    await abrir(t, const NuevaTareaScreen(tituloInicial: 'Renovar brevete'));
    await t.scrollUntilVisible(
      find.text('Mañana'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await t.tap(find.text('Mañana'));
    await t.pumpAndSettle();
    expect(find.textContaining('a las 9:00 am'), findsOneWidget);
    await t.ensureVisible(find.text('Mejor a las 10:00 am'));
    await t.tap(find.text('Mejor a las 10:00 am'));
    await t.pumpAndSettle();
    expect(find.textContaining('a las 10:00 am'), findsOneWidget);
    expect(find.byType(ActionChip), findsNothing);
  });

  testWidgets('elegir otra cuenta la guarda y Matix lo toma en cuenta', (
    t,
  ) async {
    final c = await abrir(t, const Scaffold(body: GastoRapidoSheet()));
    await t.enterText(find.byKey(const Key('gasto-rapido-monto')), '30');
    await t.enterText(find.byType(TextField).last, 'Super Norte');
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('gasto-rapido-cuenta')));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(CheckedPopupMenuItem<String>, 'Billetera'));
    await t.pumpAndSettle();
    expect(find.text('Sale de Billetera'), findsOneWidget);
    await t.tap(find.text('Mercado'));
    await t.pumpAndSettle(const Duration(seconds: 1));
    expect(movs.cuentas, ['billetera']);
    final s = guardada(c).senales.single;
    expect((s.tema.que, s.valor, s.gesto), ('cuenta', 'banco', Gesto.deshecho));
  });

  testWidgets('olvidar una, corregir otra y que quede guardado', (t) async {
    final c = await abrir(t, const LoQueSabeScreen());
    Finder boton(String fila, String tip) => find.descendant(
      of: find.ancestor(of: find.text(fila), matching: find.byType(Row)).first,
      matching: find.byTooltip(tip),
    );
    await t.tap(boton('Super Norte va en Mercado', 'Corregir'));
    await t.pumpAndSettle();
    await t.tap(find.text('Comida').last);
    await t.pumpAndSettle();
    expect(find.text('Super Norte va en Comida'), findsOneWidget);
    expect(find.text('Me lo dijiste tú. Te lo ofrezco'), findsOneWidget);

    await t.tap(boton('Super Norte va en Comida', 'Olvidar'));
    await t.pumpAndSettle();
    expect(find.textContaining('Super Norte va en'), findsNothing);
    expect(find.text('En Super Norte pagas con Banco'), findsOneWidget);
    final disco = Memoria.deTexto(
      (await SharedPreferences.getInstance()).getString(
        MemoriaAprenderNotifier.clavePrefs,
      ),
    );
    expect(disco.olvidadoDesde(superCat), isNotNull);
    expect(guardada(c).fijados, isEmpty);
  });

  testWidgets('Sueño y el Modo cama: se ven, se pausan y se olvidan', (
    t,
  ) async {
    // Datos inventados: 5 noches acostándose a la 1 am y 3 pedidos en la
    // cama a las 11 pm.
    final hoy = ahoraLima();
    final noches = [
      for (var i = 1; i <= 5; i++)
        NocheSueno(
          noche: DateTime.utc(hoy.year, hoy.month, hoy.day - i),
          acostado: limaAInstante(
            DateTime.utc(hoy.year, hoy.month, hoy.day - i + 1, 1),
          ),
        ),
    ];
    final pedidos = jsonEncode([
      for (var i = 1; i <= 3; i++)
        {
          't': 'qué tengo mañana',
          'en': DateTime.utc(
            hoy.year,
            hoy.month,
            hoy.day - i,
            23,
          ).toIso8601String(),
        },
    ]);
    final c = await abrir(
      t,
      const LoQueSabeScreen(),
      prefs: {'modo_cama_aprendido_v1': pedidos},
      mas: [
        horarioSuenoProvider.overrideWith((_) async => HorarioSueno({})),
        nochesSuenoProvider.overrideWith((_) async => noches),
      ],
    );
    const enCama =
        'En la cama sueles pedir «qué tengo mañana» cerca de las 11 pm';
    const acostarse = 'Estos días te acuestas cerca de la 1 am';
    await t.scrollUntilVisible(find.text(acostarse), 200);
    await t.pumpAndSettle();
    // Que se vea el área entera, con su título.
    await t.scrollUntilVisible(find.text('SUEÑO', skipOffstage: false), -60);
    await t.pumpAndSettle();
    expect(find.text('SUEÑO'), findsOneWidget);
    expect(find.text(enCama), findsOneWidget);
    expect(find.text(acostarse), findsOneWidget);
    await _foto(t, 'sabe_sueno');

    final plan = await c.read(ajusteSuenoProvider.future);
    // Pausar Sueño: se calla lo de la cama; el plan sigue igual.
    final pausar = find.descendant(
      of: find.ancestor(of: find.text('SUEÑO'), matching: find.byType(Row)),
      matching: find.text('Pausar'),
    );
    await t.tap(pausar.first);
    await t.pumpAndSettle();
    expect(find.text(enCama), findsNothing);
    expect(find.text(acostarse), findsNothing);
    expect(find.textContaining('plan de sueño y tus avisos'), findsOneWidget);
    final enPausa = await c.read(ajusteSuenoProvider.future);
    expect(enPausa!.metaHoy, plan!.metaHoy);
    await _foto(t, 'sabe_sueno_pausa');
    await t.tap(find.text('Reanudar'));
    await t.pumpAndSettle();
    expect(find.text(enCama), findsOneWidget);

    // Olvidar lo de la cama no toca lo de acostarse.
    await t.tap(
      find.descendant(
        of: find
            .ancestor(of: find.text(enCama), matching: find.byType(Row))
            .first,
        matching: find.byTooltip('Olvidar'),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text(enCama), findsNothing);
    expect(find.text(acostarse), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('pausar Plata la calla; reanudar la devuelve', (t) async {
    await abrir(t, const LoQueSabeScreen());
    await t.tap(find.text('Pausar').first);
    await t.pumpAndSettle();
    expect(find.text('Super Norte va en Mercado'), findsNothing);
    expect(find.textContaining('En pausa'), findsOneWidget);
    await t.tap(find.text('Reanudar'));
    await t.pumpAndSettle();
    expect(find.text('Super Norte va en Mercado'), findsOneWidget);
  });

  for (final conChat in [true, false]) {
    testWidgets('el chat se pausa aparte, con todo pausado (sabe: $conChat)', (
      t,
    ) async {
      final c = await abrir(
        t,
        const LoQueSabeScreen(),
        movimientos: const [],
        tareas: const [],
        conChat: conChat,
        memoria: Memoria(
          pausaTotal: true,
          pausadas: {if (!conChat) AreaAprender.chat},
        ),
      );
      if (conChat) {
        await t.scrollUntilVisible(find.text('Pausar'), 200);
        await t.tap(find.text('Pausar'));
        await t.pumpAndSettle();
        expect(guardada(c).pausadas, {AreaAprender.chat});
      }
      expect(
        find.text('En pausa: no uso ni aprendo tus palabras.'),
        findsOneWidget,
      );
      await t.tap(find.text('Reanudar'));
      await t.pumpAndSettle();
      expect(guardada(c).pausadas, isEmpty);
      expect(guardada(c).pausaTotal, isTrue, reason: 'la general no cambia');
    });
  }

  testWidgets('la frase de la semana se responde y no vuelve', (t) async {
    final c = await abrir(t, const LoQueSabeScreen());
    expect(find.textContaining('Noté que'), findsOneWidget);
    await t.tap(find.text('Sí, déjalo así'));
    await t.pumpAndSettle();
    expect(find.textContaining('Noté que'), findsNothing);
    expect(guardada(c).senales.single.gesto, Gesto.confirmado);
    expect(await c.read(avisosAprenderProvider.future), isEmpty);
  });

  testWidgets('como aviso de Hoy sale una, y al aceptarla se va', (t) async {
    final c = await abrir(t, const Scaffold());
    final sub = c.listen(avisosAprenderProvider, (_, _) {});
    addTearDown(sub.close);
    await t.pumpAndSettle();
    final l = await c.read(avisosAprenderProvider.future);
    expect(l, hasLength(1));
    await l.single.alAccionar!();
    await t.pumpAndSettle();
    expect(await c.read(avisosAprenderProvider.future), isEmpty);
  });

  testWidgets('Hoy la muestra entre lo importante, solo ahí y sin cortarse', (
    t,
  ) async {
    final c = await abrir(
      t,
      const Scaffold(
        body: SingleChildScrollView(
          padding: EdgeInsets.all(16),
          child: LoImportanteHoy(),
        ),
      ),
    );
    final l = [
      for (final a in await c.read(avisosHoyProvider.future))
        if (a.id.startsWith('aprender:')) a,
    ];
    expect(l, hasLength(1));
    expect(l.single.soloHoy, isTrue, reason: 'ni notificación ni widget');
    expect(l.single.ruta, 'aprender');
    expect(l.single.titulo, isNot(contains('Noté que')));
    expect(find.text(l.single.titulo), findsOneWidget);
    await t.tap(find.text('Déjalo así'));
    await t.pumpAndSettle();
    await t.pump(const Duration(seconds: 2)); // el "Hecho" que se va solo
    expect(guardada(c).senales.single.gesto, Gesto.confirmado);
  });

  testWidgets('olvidar todo limpia también lo del chat', (t) async {
    final c = await abrir(t, const LoQueSabeScreen());
    await t.scrollUntilVisible(find.text('Olvidar todo'), 300);
    await t.tap(find.text('Olvidar todo'));
    await t.pumpAndSettle();
    expect(guardada(c).olvidoTotal, isNull, reason: 'primero pregunta');
    await t.tap(find.text('Cancelar'));
    await t.pumpAndSettle();
    expect(guardada(c).olvidoTotal, isNull);

    await t.tap(find.text('Olvidar todo'));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(TextButton, 'Olvidar todo').last);
    await t.pumpAndSettle();
    expect(guardada(c).olvidoTotal, isNotNull);
    expect(habitos.olvidado, isTrue);
    expect(alias.olvidados.single.clave, 'gym');
    expect(c.read(todoLoSabidoProvider).where((s) => s.tema != null), isEmpty);
  });

  // Avisos: lo que respondiste a "¿Bajo este aviso?" y lo que va notando.
  final lunes = DateTime.utc(2027, 1, 4, 15);
  Memoria memoriaAvisos() => const Memoria()
      .corregir(temaAviso(kClaveAgua), kValorCallado, lunes)
      .corregir(
        temaAviso('nutricion-cena'),
        valorDeAjuste(const AjusteAprendido(minutos: 60)),
        lunes,
      )
      .corregir(temaAviso('metas'), kValorIgual, lunes);
  final cuentasAvisos = {
    kClaveAgua: CuentaAviso(
      veces: const [],
      hasta: lunes,
      titulo: 'Toma un vaso de agua',
      hora: 10 * 60,
    ),
    'nutricion-cena': CuentaAviso(
      veces: const [],
      hasta: lunes,
      titulo: 'La cena',
      hora: 20 * 60,
    ),
    'metas': CuentaAviso(
      veces: const [],
      hasta: lunes,
      titulo: 'Ahorrar para el viaje',
    ),
    'nutricion-desayuno': CuentaAviso(
      veces: [for (var i = 0; i < 3; i++) (cuando: lunes, atendido: false)],
      hasta: lunes,
      titulo: 'El desayuno',
    ),
  };

  for (final brillo in Brightness.values) {
    testWidgets('avisos en lo que sabe, ${brillo.name}', (t) async {
      await abrir(
        t,
        const LoQueSabeScreen(),
        brillo: brillo,
        memoria: memoriaAvisos(),
        movimientos: const [],
        tareas: const [],
        conChat: false,
        cuentasAvisos: cuentasAvisos,
      );
      expect(find.text('AVISOS'), findsOneWidget);
      expect(find.text('"Toma un vaso de agua" llega callado'), findsOneWidget);
      expect(find.text('"La cena" llega a las 9:00 pm'), findsOneWidget);
      expect(
        find.text('"Ahorrar para el viaje" suena aunque no lo toques'),
        findsOneWidget,
      );
      expect(find.textContaining('sonó 3 veces seguidas'), findsOneWidget);
      await _foto(t, 'sabe_avisos_${brillo.name}');
    });
  }

  testWidgets('avisos: se corrigen, se olvidan y se pausan', (t) async {
    final c = await abrir(
      t,
      const LoQueSabeScreen(),
      memoria: memoriaAvisos(),
      movimientos: const [],
      tareas: const [],
      conChat: false,
      cuentasAvisos: cuentasAvisos,
    );
    // Corregir: que el agua vuelva a sonar.
    final agua = find.ancestor(
      of: find.text('"Toma un vaso de agua" llega callado'),
      matching: find.byType(Row),
    );
    await t.tap(
      find.descendant(of: agua.first, matching: find.byTooltip('Corregir')),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('Que suene como siempre'));
    await t.pumpAndSettle();
    expect(guardada(c).fijado(temaAviso(kClaveAgua))!.valor, kValorIgual);
    expect(ajustesDeMemoria(guardada(c)).containsKey(kClaveAgua), isFalse);

    // Olvidar la cena: vuelve a la hora de siempre.
    final cena = find.ancestor(
      of: find.text('"La cena" llega a las 9:00 pm'),
      matching: find.byType(Row),
    );
    await t.tap(
      find.descendant(of: cena.first, matching: find.byTooltip('Olvidar')),
    );
    await t.pumpAndSettle();
    expect(guardada(c).fijado(temaAviso('nutricion-cena')), isNull);
    expect(find.text('"La cena" llega a las 9:00 pm'), findsNothing);

    // Pausar avisos: nada se aplica y la cuenta en curso no se muestra.
    await t.tap(find.text('Pausar'));
    await t.pumpAndSettle();
    expect(guardada(c).estaPausada(AreaAprender.avisos), isTrue);
    expect(find.textContaining('tus avisos suenan como siempre'), findsOne);
    expect(find.textContaining('sonó 3 veces seguidas'), findsNothing);
    final disco = Memoria.deTexto(
      (await SharedPreferences.getInstance()).getString(
        MemoriaAprenderNotifier.clavePrefs,
      ),
    );
    expect(disco.estaPausada(AreaAprender.avisos), isTrue);
    await t.tap(find.text('Reanudar'));
    await t.pumpAndSettle();
    expect(guardada(c).estaPausada(AreaAprender.avisos), isFalse);
  });

  testWidgets('sin nada aprendido lo dice claro', (t) async {
    await abrir(
      t,
      const LoQueSabeScreen(),
      movimientos: const [],
      tareas: const [],
      conChat: false,
    );
    expect(find.textContaining('Todavía no sé nada de ti'), findsOneWidget);
    expect(find.text('Olvidar todo'), findsNothing);
  });

  test('marcar varias seguidas no cuenta como la hora real', () {
    final fin = DateTime.utc(2026, 12, 20, 23);
    Tarea h(int seg) => Tarea(
      id: '$seg',
      titulo: 'Comprar algo',
      completada: true,
      completadaEn: fin.add(Duration(seconds: seg)),
      creadaEn: fin,
      actualizadaEn: fin,
    );
    expect(senalesTareas([h(0), h(20), h(50)]), isEmpty);
    expect(senalesTareas([h(0), h(20)]), hasLength(2));
  });
}
