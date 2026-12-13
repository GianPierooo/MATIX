import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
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
      'Conversar con Matix',
    ]) {
      expect(find.text(c), findsWidgets, reason: c);
    }
    await tester.enterText(find.byType(TextField).last, 'idea: app de recetas');
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('app de recetas'), findsOneWidget);
  });
}
