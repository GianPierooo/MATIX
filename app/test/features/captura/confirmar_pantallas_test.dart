// La tarjeta "Sin guardar, revísalo" en la hoja de anotar y en el chat, en
// una pantalla chica, con teclado, texto grande y las dos apariencias.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:matix/features/aprender/presentation/lo_que_sabe_screen.dart';
import 'package:matix/features/asistente/entender/entender_providers.dart';
import 'package:matix/features/asistente/entender/por_confirmar.dart';
import 'package:matix/features/asistente/entender/tarjeta_confirmar.dart';
import 'package:matix/features/captura/presentation/captura_sheet.dart';
import 'package:matix/features/finanzas/domain/deudas.dart';
import 'package:matix/features/matix/presentation/matix_chat_screen.dart';
import 'package:matix/features/matix/providers/asistente_providers.dart';
import 'package:matix/features/matix/providers/matix_chat_providers.dart';
import 'package:matix/theme/matix_colors.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../asistente/confianza_test.dart' show historia;
import '../asistente/voz_chat.dart';
import 'captura_varias_test.dart' show MundoHoja;

/// Con CAPTURAS=carpeta deja un PNG de cada pantalla para mirarlas.
final _capturas = Platform.environment['CAPTURAS'];
final _borde = GlobalKey();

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
  await (FontLoader('MaterialIcons')
        ..addFont(f('MaterialIcons-Regular.otf')))
      .load();
  await (FontLoader('Roboto')
        ..addFont(f('Roboto-Regular.ttf'))
        ..addFont(f('Roboto-Bold.ttf')))
      .load();
}

Future<void> _pausa(WidgetTester t) async {
  for (var i = 0; i < 8; i++) {
    await t.pump(const Duration(milliseconds: 250));
  }
}

void _pantalla(WidgetTester t, {double teclado = 0}) {
  t.view.physicalSize = const Size(360, 640);
  t.view.devicePixelRatio = 1;
  t.view.viewInsets = FakeViewPadding(bottom: teclado);
  addTearDown(t.view.reset);
}


Widget _marco(
  Widget child, {
  double letra = 1,
  Brightness brillo = Brightness.light,
}) => RepaintBoundary(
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
    home: child,
  ),
);

class _Hoja {
  final m = MundoHoja(confirma: true);
  final tarjeta = ConfirmacionPendiente(almacen: MemAlmacen());

  Future<void> abrir(
    WidgetTester t, {
    double teclado = 0,
    double letra = 1,
    Brightness brillo = Brightness.light,
  }) async {
    SharedPreferences.setMockInitialValues({});
    await initializeDateFormatting('es');
    MatixColors.usar(brillo);
    _pantalla(t, teclado: teclado);
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          guardadorCosasProvider.overrideWithValue(m.guardador),
          datosAreasYaProvider.overrideWithValue(m.datos),
          leerDatosAreasProvider.overrideWithValue(() async => m.datos),
          porConfirmarProvider.overrideWith((_) => tarjeta),
        ],
        child: _marco(
          Scaffold(
            body: Builder(
              builder: (c) => TextButton(
                onPressed: () => abrirCaptura(c),
                child: const Text('abrir'),
              ),
            ),
          ),
          letra: letra,
          brillo: brillo,
        ),
      ),
    );
    await t.tap(find.text('abrir'));
    await _pausa(t);
  }
}

Future<void> _tocar(WidgetTester t, String s) async {
  final f = find.text(s).last;
  await t.ensureVisible(f);
  await t.pump();
  await t.tap(f);
  await _pausa(t);
}

void main() {
  setUpAll(_fuentes);
  tearDown(() => MatixColors.usar(Brightness.light));

  group('hoja de anotar', () {
    testWidgets('con teclado: primero se ve la tarjeta, después se guarda', (
      t,
    ) async {
      final h = _Hoja();
      await h.abrir(t, teclado: 260);
      await h.m.escribir(t, 'le debo 50 a Luis para el viernes');
      expect(t.takeException(), isNull);
      await _foto(t, 'hoja_teclado');
      expect(find.text('Guardar'), findsNothing);
      final b = find.widgetWithText(FilledButton, 'Revisar');
      expect(t.getRect(b).bottom, lessThanOrEqualTo(640 - 260));
      await t.tap(b);
      t.view.viewInsets = FakeViewPadding.zero;
      await _pausa(t);
      expect(h.m.deudas.lista, isEmpty);
      expect(find.text('Tú le debes a Luis').hitTestable(), findsOneWidget);
      expect(find.text('S/ 50.00').hitTestable(), findsOneWidget);
      await _foto(t, 'hoja');
      await _tocar(t, 'Guardar');
      final d = h.m.deudas.lista.single;
      expect(d.direccion, DireccionDeuda.debo);
      expect(d.monto, 50);
      expect(d.vence, isNotNull);
      expect(h.tarjeta.actual, isNull);
      await t.pump(const Duration(seconds: 8));
    });

    testWidgets('Corregir cambia persona, sentido, monto y día', (t) async {
      final h = _Hoja();
      await h.abrir(t);
      await h.m.escribir(t, 'le debo 50 a Luis para el viernes');
      await _tocar(t, 'Corregir');
      await _foto(t, 'corregir');
      await _tocar(t, 'Me deben');
      await t.enterText(find.widgetWithText(TextField, 'Luis'), 'Ana');
      await t.enterText(find.widgetWithText(TextField, '50'), '1,500');
      await _pausa(t);
      await _tocar(t, 'Sin día');
      await _tocar(t, 'Listo');
      expect(h.m.deudas.lista, isEmpty);
      expect(find.text('Ana te debe'), findsOneWidget);
      expect(find.text('S/ 1,500.00'), findsOneWidget);
      expect(find.text('Sin día para pagar'), findsOneWidget);
      await _tocar(t, 'Guardar');
      if (h.m.deudas.lista.isEmpty) await _tocar(t, 'Guardar');
      final d = h.m.deudas.lista.single;
      expect(d.direccion, DireccionDeuda.meDeben);
      expect(d.persona, 'Ana');
      expect(d.monto, 1500);
      expect(d.vence, isNull);
      await t.pump(const Duration(seconds: 8));
    });

    testWidgets('entre varios: pregunta cómo se reparte y luego guarda', (
      t,
    ) async {
      final h = _Hoja();
      await h.abrir(t);
      await h.m.escribir(t, 'Luis y Ana me deben 100');
      expect(find.text('Luis y Ana te deben'), findsOneWidget);
      await _foto(t, 'compartida_hoja');
      await _tocar(t, 'S/ 50.00 cada uno');
      expect(find.text('Luis te debe'), findsOneWidget);
      expect(find.text('Ana te debe'), findsOneWidget);
      expect(h.m.deudas.lista, isEmpty);
      await _foto(t, 'compartida_hoja_repartida');
      for (var i = 0; i < 2 && h.m.deudas.lista.isEmpty; i++) {
        final b = find.textContaining(RegExp(r'^Guardar')).last;
        await t.ensureVisible(b);
        await t.pump();
        await t.tap(b);
        await _pausa(t);
      }
      expect([for (final d in h.m.deudas.lista) d.monto], [50, 50]);
      expect(t.takeException(), isNull);
      await t.pump(const Duration(seconds: 8));
    });

    testWidgets('Cancelar no guarda ni deja nada esperando', (t) async {
      final h = _Hoja();
      await h.abrir(t);
      await h.m.escribir(t, 'mañana pago 80 de internet');
      await _tocar(t, 'Cancelar');
      expect(find.byType(CapturaSheet), findsNothing);
      expect(h.m.plan.nuevos, isEmpty);
      expect(h.tarjeta.actual, isNull);
    });

    testWidgets('cerrarla sin guardar la deja en Matix y lo dice', (t) async {
      final h = _Hoja();
      await h.abrir(t);
      await h.m.escribir(t, 'mañana pago 80 de internet');
      Navigator.of(t.element(find.byType(CapturaSheet))).pop();
      await _pausa(t);
      expect(h.m.plan.nuevos, isEmpty);
      expect(h.tarjeta.actual!.cosas, hasLength(1));
      expect(find.textContaining('No lo guardé'), findsOneWidget);
      await t.tap(find.text('Descartar'));
      await _pausa(t);
      expect(h.tarjeta.actual, isNull);
      await t.pump(const Duration(seconds: 8));
    });

    testWidgets('un gasto ya hecho no pide la tarjeta', (t) async {
      final h = _Hoja();
      await h.abrir(t);
      await h.m.escribir(t, 'gasté 15 en taxi');
      expect(find.byType(CajaConfirmar), findsNothing);
      await _tocar(t, 'Guardar gasto');
      expect(h.m.movs.lista, hasLength(1));
      await t.pump(const Duration(seconds: 8));
    });

    for (final brillo in Brightness.values) {
      testWidgets('tres cosas, texto grande, ${brillo.name}', (t) async {
        final h = _Hoja();
        await h.abrir(t, letra: 1.8, brillo: brillo);
        await h.m.escribir(
          t,
          'mañana pago 80 de internet, le presté 20 a Ana y '
          'quiero juntar 1500 para una bici hasta marzo',
        );
        expect(t.takeException(), isNull);
        expect(find.byType(FilaConfirmar), findsNWidgets(3));
        await _foto(t, 'hoja_grande_${brillo.name}');
        // No cabe entera: el primer Guardar la muestra hasta abajo.
        await t.tap(find.text('Guardar'));
        await _pausa(t);
        expect(h.m.plan.nuevos, isEmpty);
        expect(h.m.deudas.lista, isEmpty);
        await _foto(t, 'hoja_grande_abajo_${brillo.name}');
        await t.tap(find.text('Guardar'));
        await _pausa(t);
        expect(t.takeException(), isNull);
        expect(h.m.plan.nuevos, hasLength(1));
        expect(h.m.deudas.lista, hasLength(1));
        expect(h.m.metasCompra.filas, hasLength(1));
        await t.pump(const Duration(seconds: 8));
      });

      testWidgets('una historia: lista para marcar, ${brillo.name}', (t) async {
        final h = _Hoja();
        await h.abrir(t, letra: 1.8, brillo: brillo);
        await h.m.escribir(t, historia);
        expect(t.takeException(), isNull);
        expect(find.text('Lo que dijiste'), findsOneWidget);
        expect(find.textContaining('Esto no lo entendí'), findsOneWidget);
        expect(find.byType(Checkbox), findsWidgets);
        await _foto(t, 'relato_hoja_${brillo.name}');
        // El gasto se desmarca: no se guarda.
        final gasto = find.descendant(
          of: find.ancestor(
            of: find.text('S/ 35.00'),
            matching: find.byType(FilaConfirmar),
          ),
          matching: find.byType(Checkbox),
        );
        expect(t.widget<Checkbox>(gasto).value, isTrue);
        await t.ensureVisible(gasto);
        await t.pump();
        await t.tap(gasto);
        await _pausa(t);
        expect(t.widget<Checkbox>(gasto).value, isFalse);
        await _foto(t, 'relato_hoja_desmarcada_${brillo.name}');
        for (var i = 0; i < 3 && find.byType(CapturaSheet).evaluate().isNotEmpty; i++) {
          final b = find.textContaining(RegExp(r'^Guardar')).last;
          await t.ensureVisible(b);
          await t.pump();
          await t.tap(b);
          await _pausa(t);
        }
        expect(t.takeException(), isNull);
        expect(h.m.movs.lista, isEmpty);
        expect((await h.m.tareas.listar()).single.titulo, contains('gasfitero'));
        await t.pump(const Duration(seconds: 8));
      });
    }
  });

  group('chat', () {
    late MundoVoz m;

    Future<void> abrir(
      WidgetTester t, {
      double teclado = 0,
      double letra = 1,
      Brightness brillo = Brightness.light,
    }) async {
      SharedPreferences.setMockInitialValues({});
      await initializeDateFormatting('es');
      MatixColors.usar(brillo);
      _pantalla(t, teclado: teclado);
      await t.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            asistenteLocalProvider.overrideWithValue(true),
            matixChatRepositoryProvider.overrideWithValue(m.chat),
            porConfirmarProvider.overrideWith((_) => m.tarjeta),
            datosAreasYaProvider.overrideWithValue(MundoHoja().datos),
          ],
          child: _marco(const MatixChatScreen(), letra: letra, brillo: brillo),
        ),
      );
      await _pausa(t);
    }

    Future<void> decir(WidgetTester t, String s) async {
      final c = ProviderScope.containerOf(
        t.element(find.byType(MatixChatScreen)),
      );
      c.read(chatMatixProvider.notifier).enviar(s).ignore();
      await _pausa(t);
    }

    MundoVoz mundo(MemAlmacen a) => MundoVoz(
      conversa: true,
      confirma: true,
      conFijos: false,
      almacen: a,
    );
    late MemAlmacen telefono;
    setUp(() => m = mundo(telefono = MemAlmacen()));

    testWidgets('se ve, sobrevive a cerrar la pantalla y Guardar guarda', (
      t,
    ) async {
      await abrir(t);
      await decir(t, 'le debo 50 a Luis para el viernes');
      expect(find.text('Tú le debes a Luis'), findsOneWidget);
      expect(find.text('S/ 50.00'), findsOneWidget);
      await _foto(t, 'chat');
      // Se cierra la app y se vuelve a abrir: la conversación es nueva, la
      // tarjeta no.
      await t.pumpWidget(const SizedBox());
      m = mundo(telefono);
      await m.tarjeta.cargar();
      await abrir(t);
      expect(find.text('Tú le debes a Luis'), findsOneWidget);
      await _foto(t, 'chat_reabierto');
      await t.ensureVisible(find.text('Guardar'));
      await t.pump();
      await t.tap(find.text('Guardar'));
      await _pausa(t);
      expect(m.deudas.lista.single.monto, 50);
      expect(find.byType(CajaConfirmar), findsNothing);
      await t.pump(const Duration(seconds: 8));
    });

    for (final (frase, boton, montos, foto) in const [
      ('Luis y Ana me deben 100', 'S/ 50.00 cada uno', [50, 50], 'varios'),
      ('entre Ana y yo le debemos 200 a Luis', 'Me tocan S/ 100.00', [100], 'entre'),
      ('pagué 90 de la cena, somos tres', 'Nadie me debe', <int>[], 'cuenta'),
    ]) {
      testWidgets('entre varios, de un toque: $frase', (t) async {
        for (final letra in [1.8, 1.0]) {
          m = mundo(telefono = MemAlmacen());
          await abrir(t, letra: letra);
          await decir(t, frase);
          expect(t.takeException(), isNull);
          await t.ensureVisible(find.text('Guardar'));
          await _pausa(t);
          await _foto(t, 'compartida_chat_${foto}_$letra');
          // Guardar sin elegir no guarda ni inventa.
          await t.tap(find.text('Guardar'));
          await _pausa(t);
          expect(m.deudas.lista, isEmpty);
          expect(m.movs.lista, isEmpty);
          await _tocar(t, boton);
          expect(find.text(boton), findsNothing);
          await _foto(t, 'compartida_chat_${foto}_${letra}_lista');
          await t.ensureVisible(find.text('Guardar'));
          await t.pump();
          await t.tap(find.text('Guardar'));
          await _pausa(t);
          expect([for (final d in m.deudas.lista) d.monto], montos);
          expect(m.movs.lista, hasLength(foto == 'cuenta' ? 1 : 0));
          expect(t.takeException(), isNull);
          await t.pump(const Duration(seconds: 8));
          await t.pumpWidget(const SizedBox());
        }
      });
    }

    testWidgets('un relato con dos cosas por trozo y plata entre varios', (
      t,
    ) async {
      await abrir(t);
      await decir(
        t,
        'ayer pagué 80 de luz y mañana llamo al gasfitero porque el caño '
        'gotea, además gasté 20 en taxi y 15 en almuerzo, y el viernes llevar '
        'los papeles a la notaría, Luis y Ana me deben 100 del regalo',
      );
      expect(t.takeException(), isNull);
      // Alta, para ver la lista entera.
      t.view.physicalSize = const Size(360, 1500);
      await _pausa(t);
      await _foto(t, 'relato_dos_arriba');
      await t.ensureVisible(find.text('Guardar'));
      await _pausa(t);
      expect(find.byType(FilaConfirmar), findsNWidgets(6));
      await t.pump(const Duration(seconds: 8));
    });

    testWidgets('al salir la tarjeta se cierra el teclado', (t) async {
      await abrir(t);
      await t.enterText(find.byType(TextField), 'le debo 50 a Luis');
      expect(t.testTextInput.isVisible, isTrue);
      await t.testTextInput.receiveAction(TextInputAction.send);
      if (m.tarjeta.actual == null) {
        await t.tap(find.byIcon(Icons.send_rounded));
      }
      await _pausa(t);
      expect(find.text('Tú le debes a Luis').hitTestable(), findsOneWidget);
      expect(t.testTextInput.isVisible, isFalse);
      await t.pump(const Duration(seconds: 8));
    });

    for (final brillo in Brightness.values) {
      testWidgets('una historia en el chat, ${brillo.name}', (t) async {
        await abrir(t, letra: 1.8, brillo: brillo);
        await decir(t, historia);
        expect(t.takeException(), isNull);
        expect(find.text('Lo que dijiste'), findsOneWidget);
        await _foto(t, 'relato_chat_${brillo.name}');
        await t.ensureVisible(find.text('Guardar'));
        await t.pump();
        await _foto(t, 'relato_chat_abajo_${brillo.name}');
        await t.tap(find.text('Guardar'));
        await _pausa(t);
        expect(t.takeException(), isNull);
        expect(m.movs.lista.single.monto, 35);
        expect(m.apuntes.single, startsWith('Por revisar: '));
        await t.pump(const Duration(seconds: 8));
      });

      testWidgets('teclado y texto grande, ${brillo.name}', (t) async {
        await abrir(t, teclado: 260, letra: 1.8, brillo: brillo);
        await decir(t, 'mañana pago 80 de internet y Ana me debe 30');
        expect(t.takeException(), isNull);
        expect(find.byType(FilaConfirmar), findsNWidgets(2));
        await t.ensureVisible(find.text('Cancelar'));
        await t.pump();
        await _foto(t, 'chat_grande_${brillo.name}');
        await t.tap(find.text('Cancelar'));
        await _pausa(t);
        expect(m.tarjeta.actual, isNull);
        expect(m.plan.nuevos, isEmpty);
        expect(t.takeException(), isNull);
        await t.pump(const Duration(seconds: 8));
      });
    }
  });

  testWidgets('el interruptor viene prendido y se recuerda', (t) async {
    SharedPreferences.setMockInitialValues({});
    await t.pumpWidget(
      ProviderScope(
        child: const MaterialApp(home: LoQueSabeScreen()),
      ),
    );
    await _pausa(t);
    final f = find.widgetWithText(
      SwitchListTile,
      'Confirmar pagos y deudas antes de guardar',
    );
    expect(t.widget<SwitchListTile>(f).value, isTrue);
    await t.tap(f);
    await _pausa(t);
    expect(t.widget<SwitchListTile>(f).value, isFalse);
    expect(
      (await SharedPreferences.getInstance()).getBool('matix_confirmar_pagos'),
      isFalse,
    );
  });
}
