import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/captura_camara/presentation/boton_camara.dart';

void main() {
  testWidgets('el botón de cámara se ve sin cerebro, con su tooltip', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(appBar: AppBar(actions: const [BotonCamara()])),
      ),
    );
    expect(find.byIcon(Icons.document_scanner_outlined), findsOneWidget);
    expect(find.byTooltip('Leer con la cámara'), findsOneWidget);
  });
}
