import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/screens/home_shell.dart';
import 'package:matix/theme/matix_spacing.dart';

void main() {
  testWidgets('el espacio final de las pestañas cubre la barra de abajo', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: const SizedBox.expand(),
          bottomNavigationBar: barraNavegacionParaPrueba(),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    final alto = tester
        .getSize(find.byWidget(tester.widget<Scaffold>(find.byType(Scaffold))
            .bottomNavigationBar!))
        .height;
    expect(MatixLayout.alturaBarraNav, greaterThanOrEqualTo(alto));
  });
}
