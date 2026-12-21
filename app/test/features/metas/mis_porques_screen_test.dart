// Datos inventados: nada de lo que Gian escribe en sus porqués va a tests.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/finanzas/domain/metas.dart';
import 'package:matix/features/finanzas/providers/movimientos_providers.dart';
import 'package:matix/features/metas/domain/meta.dart';
import 'package:matix/features/metas/domain/motivacion.dart';
import 'package:matix/features/metas/presentation/mis_porques_screen.dart';
import 'package:matix/features/metas/presentation/tarjeta_motivacion.dart';
import 'package:matix/features/metas/providers/metas_providers.dart';
import 'package:matix/features/metas/providers/porques_providers.dart';

Widget _app(List<Porque> l, Widget home) => ProviderScope(
  overrides: [
    porquesProvider.overrideWith((_) async => l),
    metasProvider.overrideWith((_) async => const <MetaCompleta>[]),
    metasCompraProvider.overrideWith((_) async => const <MetaCompra>[]),
    motivacionMananaProvider.overrideWith((_) async => false),
  ],
  child: MaterialApp(home: home),
);

void main() {
  testWidgets('sin porqués: invita a escribir el primero', (t) async {
    await t.pumpWidget(_app(const [], const MisPorquesScreen()));
    await t.pumpAndSettle();
    expect(find.text('Escribe por qué haces todo esto'), findsOneWidget);
    expect(find.text('Por qué quiero el dinero'), findsOneWidget);
    // La tarjeta del día sale del banco.
    final texto = t.widget<Text>(find.byKey(const Key('motivacion-texto')));
    expect(kBancoMotivacion, contains(texto.data));
  });

  testWidgets('agrupa por tipo y la motivación es suya', (t) async {
    const l = [
      Porque(id: 'a', texto: 'Uno de prueba'),
      Porque(id: 'b', texto: 'Dos de prueba', tipo: TipoPorque.noQuiero),
      Porque(id: 'c', texto: 'Tres de prueba', tipo: TipoPorque.frase),
    ];
    await t.pumpWidget(_app(l, const MisPorquesScreen()));
    await t.pumpAndSettle();
    expect(find.text('MIS PORQUÉS'), findsOneWidget);
    expect(find.text('LO QUE NO QUIERO VOLVER A VIVIR'), findsOneWidget);
    final texto = t.widget<Text>(find.byKey(const Key('motivacion-texto')));
    expect([
      'Uno de prueba',
      'Dos de prueba',
      'Tres de prueba',
    ], contains(texto.data));
  });

  testWidgets('en Hoy invita a escribir los suyos si no hay', (t) async {
    await t.pumpWidget(
      _app(const [], const Scaffold(body: TarjetaMotivacion())),
    );
    await t.pumpAndSettle();
    expect(find.text('Escribe los tuyos'), findsOneWidget);
    expect(find.text('Para hoy'), findsOneWidget);
  });
}
