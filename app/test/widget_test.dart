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

  testWidgets('Vida muestra las áreas y Proyectos abre su pantalla',
      (WidgetTester tester) async {
    await tester.pumpWidget(_appBajoScope());
    await tester.tap(find.text('Vida').last);
    await tester.pump();
    expect(find.text('Cómo vas en cada área'), findsOneWidget);
    expect(find.text('Finanzas'), findsWidgets);
    expect(find.text('Nutrición'), findsWidgets);
    await tester.tap(find.text('Proyectos').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byIcon(Icons.add), findsWidgets);
  });
}
