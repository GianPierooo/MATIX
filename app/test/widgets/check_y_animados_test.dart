import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/widgets/animados.dart';
import 'package:matix/widgets/check_matix.dart';

Widget _app(Widget w, {bool quieto = false}) => MaterialApp(
  home: MediaQuery(
    data: MediaQueryData(disableAnimations: quieto),
    child: Scaffold(body: Center(child: w)),
  ),
);

void main() {
  testWidgets('CheckMatix cambia al tocar y tiene toque de 44 px', (t) async {
    bool? valor;
    await t.pumpWidget(
      _app(CheckMatix(marcado: false, onChanged: (v) => valor = v)),
    );
    expect(t.getSize(find.byType(CheckMatix)), const Size(44, 44));
    await t.tap(find.byType(CheckMatix));
    expect(valor, isTrue);
  });

  testWidgets('el contador cuenta desde 0 la primera vez', (t) async {
    await t.pumpWidget(_app(const ContadorAnimado(valor: 100)));
    expect(find.text('0'), findsOneWidget);
    await t.pumpAndSettle();
    expect(find.text('100'), findsOneWidget);
  });

  testWidgets('con reducir movimiento se pinta directo', (t) async {
    await t.pumpWidget(_app(const ContadorAnimado(valor: 100), quieto: true));
    expect(find.text('100'), findsOneWidget);
  });
}
