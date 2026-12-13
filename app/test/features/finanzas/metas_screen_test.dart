import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:matix/features/finanzas/data/metas_repository.dart';
import 'package:matix/features/finanzas/domain/catalogo_finanzas.dart';
import 'package:matix/features/finanzas/domain/deudas.dart';
import 'package:matix/features/finanzas/domain/metas.dart';
import 'package:matix/features/finanzas/domain/movimiento.dart';
import 'package:matix/features/finanzas/presentation/metas_screen.dart';
import 'package:matix/features/finanzas/providers/movimientos_providers.dart';

class _Repo extends Fake implements MetasRepository {
  _Repo(this.metas);
  final List<MetaCompra> metas;
  final aportes = <double>[];

  @override
  Future<List<MetaCompra>> listar() async => metas;

  @override
  Future<void> aportar(
    String metaId, {
    required double monto,
    required DateTime fecha,
    OrigenAporte origen = OrigenAporte.cuenta,
    String nota = '',
  }) async =>
      aportes.add(monto);
}

Widget _app(_Repo repo, {double saldo = 1000}) => ProviderScope(
      overrides: [
        metasRepoProvider.overrideWithValue(repo),
        cuentasFinProvider.overrideWith((_) async =>
            [Cuenta(id: 'bcp', nombre: 'BCP', saldoInicial: saldo)]),
        movimientosListProvider.overrideWith((_) async => const <Movimiento>[]),
        deudasProvider.overrideWith((_) async => const <Deuda>[]),
      ],
      child: const MaterialApp(home: MetasScreen()),
    );

MetaCompra _meta({List<double> aportes = const []}) => MetaCompra(
      id: 'm',
      nombre: 'Celular',
      monto: 1200,
      creadoEn: DateTime(2026, 12, 1),
      cuentaId: 'bcp',
      aportes: [
        for (final a in aportes)
          AporteMeta(id: 'a$a', metaId: 'm', monto: a, fecha: DateTime(2026, 12, 1)),
      ],
    );

void main() {
  setUpAll(() => initializeDateFormatting('es'));

  testWidgets('sin metas: la mascota invita a crear la primera', (t) async {
    await t.pumpWidget(_app(_Repo([])));
    await t.pumpAndSettle();
    expect(find.text('Crear mi primera meta'), findsOneWidget);
  });

  testWidgets('apartar desde la tarjeta guarda el aporte', (t) async {
    final repo = _Repo([_meta(aportes: [200])]);
    await t.pumpWidget(_app(repo));
    await t.pumpAndSettle();
    expect(find.text('Celular'), findsOneWidget);
    expect(find.text('16 %'), findsOneWidget);
    await t.tap(find.text('Apartar'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), '150');
    await t.tap(find.descendant(
        of: find.byType(AlertDialog), matching: find.text('Apartar')));
    await t.pumpAndSettle();
    expect(repo.aportes, [150]);
  });

  testWidgets('no deja apartar más de lo libre en la cuenta', (t) async {
    // Saldo 300, ya hay 200 apartados → libre 100.
    final repo = _Repo([_meta(aportes: [200])]);
    await t.pumpWidget(_app(repo, saldo: 300));
    await t.pumpAndSettle();
    await t.tap(find.text('Apartar'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), '150');
    await t.tap(find.descendant(
        of: find.byType(AlertDialog), matching: find.text('Apartar')));
    await t.pumpAndSettle();
    expect(repo.aportes, isEmpty);
    expect(find.text('En esa cuenta solo tienes S/ 100.00 libres.'), findsOneWidget);
  });

  testWidgets('el detalle tiene aportes rápidos y lista los últimos', (t) async {
    final repo = _Repo([_meta(aportes: [200])]);
    await t.pumpWidget(_app(repo));
    await t.pumpAndSettle();
    await t.tap(find.text('Celular'));
    await t.pumpAndSettle();
    expect(find.text('Llevas apartado'), findsOneWidget);
    expect(find.text('ÚLTIMOS APORTES'), findsOneWidget);
    expect(find.text('+ S/ 200.00'), findsOneWidget);
    await t.tap(find.byKey(const Key('meta-aporte-50')));
    await t.pumpAndSettle();
    expect(repo.aportes, [50]);
  });
}

