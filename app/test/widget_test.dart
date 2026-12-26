import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:matix/core/notificaciones_service.dart';
import 'package:matix/features/aprender/presentation/lo_que_sabe_screen.dart';
import 'package:matix/main.dart';

Widget _appBajoScope() => const ProviderScope(child: MatixApp());

void main() {
  setUpAll(() async {
    await initializeDateFormatting('es', null);
  });

  testWidgets('La app arranca con la barra fija Hoy, Agenda, Matix, Vida, Más',
      (WidgetTester tester) async {
    await tester.pumpWidget(_appBajoScope());
    for (final l in ['Hoy', 'Agenda', 'Matix', 'Vida', 'Más']) {
      expect(find.text(l), findsWidgets, reason: l);
    }
  });

  testWidgets('Vida muestra sus 4 tarjetas y Cuerpo abre sus pestañas',
      (WidgetTester tester) async {
    await tester.pumpWidget(_appBajoScope());
    await tester.tap(find.text('Vida').last);
    await tester.pump();
    expect(find.text('Cuatro cosas, todo a un toque'), findsOneWidget);
    expect(find.text('Plata'), findsWidgets);
    expect(find.text('Cuerpo'), findsWidgets);
    expect(find.text('Proyectos'), findsNothing);
    await tester.tap(find.text('Cuerpo').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 800));
    for (final t in ['Entreno', 'Comida', 'Sueño']) {
      expect(find.text(t), findsWidgets, reason: t);
    }
  });

  testWidgets('Tocar Matix abre la hoja de anotar con sus chips',
      (WidgetTester tester) async {
    await tester.pumpWidget(_appBajoScope());
    await tester.tap(find.bySemanticsLabel(RegExp('Matix: anotar algo')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('¿Qué anotamos?'), findsOneWidget);
    for (final c in [
      'Tarea',
      'Evento',
      'Gasto',
      'Comida',
      'Agua',
      'Apunte',
      'Entreno',
      'Pregúntale a Matix',
    ]) {
      expect(find.text(c), findsWidgets, reason: c);
    }
    await tester.enterText(find.byType(TextField).last, 'idea: app de recetas');
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('App de recetas'), findsOneWidget);
  });

  testWidgets('Hoy a 320 px: el saludo va en una sola línea', (tester) async {
    tester.view.physicalSize = const Size(960, 2100);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_appBajoScope());
    await tester.pump();
    final saludo = find.textContaining(RegExp(r'^Buen(os|as) '));
    expect(saludo, findsOneWidget);
    // Una línea de 22 px (antes se partía: "Buena / s").
    expect(tester.getSize(saludo).height, lessThan(40));
    expect(tester.getRect(saludo).right, lessThanOrEqualTo(320));
    expect(tester.takeException(), isNull);
  });

  for (final ancho in [320.0, 375.0]) {
    testWidgets('Hoy a ${ancho.toInt()} px: la fecha y la hora se ven enteras',
        (tester) async {
      tester.view.physicalSize = Size(ancho * 3, 2100);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_appBajoScope());
      await tester.pump();
      final fecha = find.byKey(const ValueKey('hoy-fecha'));
      final hora = find.byKey(const ValueKey('hoy-hora'));
      expect(fecha, findsOneWidget);
      expect(hora, findsOneWidget);
      // La hora en 12 h ("1:28 pm"), en su propia línea, sin "…".
      final texto = tester.widget<Text>(hora).data!;
      expect(texto, matches(RegExp(r'^\d{1,2}:\d{2} (a|p)m$')));
      expect(tester.widget<Text>(fecha).data, isNot(contains('…')));
      expect(tester.getRect(fecha).right, lessThanOrEqualTo(ancho));
      expect(tester.getRect(hora).right, lessThanOrEqualTo(ancho));
      expect(tester.getRect(hora).top,
          greaterThanOrEqualTo(tester.getRect(fecha).bottom - 1));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Lo que Matix sabe de ti se abre desde un aviso de Hoy',
      (WidgetTester tester) async {
    await tester.pumpWidget(_appBajoScope());
    await tester.pump();
    ProviderScope.containerOf(tester.element(find.byType(MaterialApp)))
        .read(notificacionesServiceProvider)
        .abrirPayload('aprender');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 800));
    expect(find.byType(LoQueSabeScreen), findsOneWidget);
  });

  testWidgets('Lo que Matix sabe de ti tiene su fila en Más',
      (WidgetTester tester) async {
    await tester.pumpWidget(_appBajoScope());
    await tester.tap(find.text('Más').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 800));
    final fila = find.text('Lo que Matix sabe de ti');
    await Scrollable.ensureVisible(tester.element(fila), alignment: 0.5);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(fila);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 800));
    expect(find.byType(LoQueSabeScreen), findsOneWidget);
  });
}
