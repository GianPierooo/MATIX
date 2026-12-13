import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/core/movimiento.dart';
import 'package:matix/widgets/refresco_matix.dart';

void main() {
  testWidgets('jalar hacia abajo refresca y la mascota aparece', (t) async {
    var veces = 0;
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: RefrescoMatix(
            onRefresh: () async {
              veces++;
              await Future<void>.delayed(const Duration(milliseconds: 200));
            },
            child: ListView(
              children: [for (var i = 0; i < 30; i++) Text('fila $i')],
            ),
          ),
        ),
      ),
    );
    await t.fling(find.text('fila 0'), const Offset(0, 400), 1000);
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    await t.pump(const Duration(seconds: 1));
    expect(veces, 1);
    await t.pumpAndSettle();
  });

  testWidgets('la ruta desde una tarjeta abre y vuelve', (t) async {
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: Builder(
              builder: (c) => SizedBox(
                width: 120,
                height: 80,
                child: InkWell(
                  onTap: () => Navigator.of(c).push(
                    rutaDesdeTarjeta<void>(
                      c,
                      const Scaffold(body: Text('DETALLE')),
                    ),
                  ),
                  child: const Text('TARJETA'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('TARJETA'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 150));
    expect(find.text('DETALLE'), findsOneWidget);
    await t.pumpAndSettle();
    final nav = t.state<NavigatorState>(find.byType(Navigator));
    nav.pop();
    await t.pumpAndSettle();
    expect(find.text('DETALLE'), findsNothing);
  });
}
