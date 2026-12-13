import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:matix/features/captura/presentation/captura_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _abrir(WidgetTester t) async {
  SharedPreferences.setMockInitialValues({});
  await initializeDateFormatting('es');
  await t.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (c) => CapturaSheet(messenger: ScaffoldMessenger.of(c)),
          ),
        ),
      ),
    ),
  );
  await t.pump();
}

void main() {
  testWidgets('vacía: muestra ejemplos que se tocan', (t) async {
    await _abrir(t);
    expect(find.text('PRUEBA CON'), findsOneWidget);
    await t.ensureVisible(find.text('Pagar la luz mañana 5pm'));
    await t.tap(find.text('Pagar la luz mañana 5pm'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    expect(find.text('PRUEBA CON'), findsNothing);
    expect(find.text('Mañana'), findsOneWidget);
  });

  testWidgets('tarea con hora: etiquetas de día, hora y aviso', (t) async {
    await _abrir(t);
    await t.enterText(find.byType(TextField), 'Pagar luz mañana 5pm');
    await t.pump();
    expect(find.text('Mañana'), findsOneWidget);
    expect(find.text('17:00'), findsOneWidget);
    expect(find.text('Aviso 15 min antes'), findsOneWidget);
    await t.tap(find.text('Aviso 15 min antes'));
    await t.pump();
    expect(find.text('Sin aviso'), findsOneWidget);
  });

  testWidgets('tarea sin fecha: ofrece ponerle día', (t) async {
    await _abrir(t);
    await t.enterText(find.byType(TextField), 'Comprar pan');
    await t.pump();
    expect(find.text('Ponle día'), findsOneWidget);
  });
}
