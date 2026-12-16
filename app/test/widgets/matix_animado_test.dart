import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/widgets/matix_animado.dart';
import 'package:matix/widgets/matix_personaje.dart';

Widget _envolver(Widget hijo, {bool sinMovimiento = false}) => MaterialApp(
  home: MediaQuery(
    data: MediaQueryData(disableAnimations: sinMovimiento),
    child: Scaffold(body: Center(child: hijo)),
  ),
);

void main() {
  test('cada pose y cada animación tiene su archivo', () {
    for (final g in GestoMatix.values) {
      expect(File(g.asset).existsSync(), isTrue, reason: g.asset);
    }
    for (final e in EstadoMatix.values) {
      expect(File(e.asset).existsSync(), isTrue, reason: e.asset);
      expect(kEncuadresMatix[e], isNotNull, reason: '$e sin encuadre');
    }
  });

  testWidgets('con reducir movimiento queda la pose fija', (t) async {
    await t.pumpWidget(
      _envolver(
        const MatixAnimado(estado: EstadoMatix.celebra, size: 120),
        sinMovimiento: true,
      ),
    );
    await t.pump(const Duration(milliseconds: 500));
    final fija = t.widget<MatixPersonaje>(find.byType(MatixPersonaje));
    expect(fija.gesto, GestoMatix.celebra);
    // Solo el RawImage de la pose fija (Image.asset), ninguno de animación.
    expect(find.byType(RawImage), findsOneWidget);
  });

  testWidgets('chiquito no se anima: pose fija del mismo tamaño', (t) async {
    await t.pumpWidget(
      _envolver(const MatixAnimado(estado: EstadoMatix.piensa, size: 40)),
    );
    await t.pump(const Duration(milliseconds: 500));
    // Solo el RawImage de la pose fija (Image.asset), ninguno de animación.
    expect(find.byType(RawImage), findsOneWidget);
    expect(t.getSize(find.byType(MatixAnimado)), const Size(40, 40));
    expect(
      t.widget<MatixPersonaje>(find.byType(MatixPersonaje)).gesto,
      GestoMatix.piensa,
    );
  });

  testWidgets('entrada se ve primero en su pose fija y no deja timers', (
    t,
  ) async {
    await t.pumpWidget(
      _envolver(const MatixAnimado(estado: EstadoMatix.entrada, size: 132)),
    );
    expect(find.byType(MatixPersonaje), findsOneWidget);
    await t.pumpWidget(_envolver(const SizedBox()));
  });
}
