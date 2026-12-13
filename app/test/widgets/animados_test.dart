import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/widgets/animados.dart';

Widget _app(Widget hijo, {bool sinAnimar = false}) => MaterialApp(
  home: MediaQuery(
    data: MediaQueryData(disableAnimations: sinAnimar),
    child: Scaffold(body: Center(child: hijo)),
  ),
);

void main() {
  testWidgets('el contador termina en el valor final', (t) async {
    await t.pumpWidget(_app(const ContadorAnimado(valor: 0)));
    await t.pumpWidget(
      _app(ContadorAnimado(valor: 1250, formato: (v) => 'S/ ${v.round()}')),
    );
    await t.pump(const Duration(milliseconds: 100));
    expect(find.text('S/ 1250'), findsNothing);
    await t.pumpAndSettle();
    expect(find.text('S/ 1250'), findsOneWidget);
  });

  testWidgets('con reducir movimiento salta directo al final', (t) async {
    await t.pumpWidget(_app(const ContadorAnimado(valor: 0), sinAnimar: true));
    await t.pumpWidget(_app(const ContadorAnimado(valor: 9), sinAnimar: true));
    await t.pump();
    expect(find.text('9'), findsOneWidget);
  });

  testWidgets('anillo y barra se pintan con valores raros sin romper', (
    t,
  ) async {
    await t.pumpWidget(
      _app(
        const Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnilloAnimado(valor: 1.4, desborde: true, child: Text('140%')),
            AnilloAnimado(valor: double.nan),
            SizedBox(width: 200, child: BarraAnimada(valor: 3, alerta: true)),
            SizedBox(width: 200, child: BarraAnimada(valor: -1)),
          ],
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('140%'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('pulso quieto con reducir movimiento (no deja timers)', (
    t,
  ) async {
    await t.pumpWidget(
      _app(const Pulso(child: Text('Matix')), sinAnimar: true),
    );
    await t.pumpAndSettle();
    expect(find.text('Matix'), findsOneWidget);
  });

  testWidgets('la celebracion aparece y se va sola', (t) async {
    await t.pumpWidget(
      _app(
        Builder(
          builder: (c) => TextButton(
            onPressed: () => celebrar(c, texto: 'Meta cumplida'),
            child: const Text('fiesta'),
          ),
        ),
      ),
    );
    await t.tap(find.text('fiesta'));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('Meta cumplida'), findsOneWidget);
    await t.pump(const Duration(seconds: 2));
    expect(find.text('Meta cumplida'), findsNothing);
  });
}
