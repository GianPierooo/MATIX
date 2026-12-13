import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/finanzas/data/movimientos_repository.dart';
import 'package:matix/features/finanzas/domain/catalogo_finanzas.dart';
import 'package:matix/features/finanzas/domain/movimiento.dart';
import 'package:matix/features/finanzas/domain/planificacion.dart';
import 'package:matix/features/finanzas/presentation/gasto_rapido_sheet.dart';
import 'package:matix/features/finanzas/providers/movimientos_providers.dart';

class _Repo extends Fake implements MovimientosRepository {
  final creados = <(TipoMovimiento, double, String?, String)>[];

  @override
  Future<Movimiento> crear({
    required TipoMovimiento tipo,
    required double monto,
    required String categoria,
    required DateTime fecha,
    String nota = '',
    String? categoriaId,
    String? cuentaId,
    String? cuentaDestinoId,
    List<String> etiquetas = const [],
  }) async {
    creados.add((tipo, monto, categoriaId, nota));
    return Movimiento(
      id: 'n',
      tipo: tipo,
      monto: monto,
      categoria: categoria,
      fecha: fecha,
      nota: nota,
      creadoEn: fecha,
      actualizadoEn: fecha,
      categoriaId: categoriaId,
    );
  }

  @override
  Future<List<Movimiento>> listar() async => const [];
}

const _g = TipoMovimiento.gasto;

void main() {
  test('montoDeTexto acepta coma y rechaza cero', () {
    expect(montoDeTexto('12,50'), 12.5);
    expect(montoDeTexto('0'), isNull);
    expect(montoDeTexto(''), isNull);
  });

  testWidgets('monto + categoría = gasto guardado con check', (t) async {
    final repo = _Repo();
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          movimientosRepoProvider.overrideWithValue(repo),
          categoriasFinProvider.overrideWith(
            (_) async => const [
              CategoriaFin(id: 'comida', nombre: 'Comida', tipo: _g),
              CategoriaFin(id: 'taxi', nombre: 'Taxi', tipo: _g),
            ],
          ),
          cuentasFinProvider.overrideWith((_) async => const <Cuenta>[]),
          presupuestosProvider.overrideWith((_) async => const <Presupuesto>[]),
          topeMesProvider.overrideWith((_) async => null),
        ],
        child: const MaterialApp(home: Scaffold(body: GastoRapidoSheet())),
      ),
    );
    await t.pumpAndSettle();

    // Sin monto no guarda: pide el monto.
    await t.tap(find.text('Taxi'));
    await t.pump();
    expect(find.text('Primero pon el monto.'), findsOneWidget);
    expect(repo.creados, isEmpty);

    await t.enterText(find.byKey(const Key('gasto-rapido-monto')), '15,5');
    await t.tap(find.text('Taxi'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));
    expect(repo.creados, [(_g, 15.5, 'taxi', '')]);
    expect(find.text('Anotado'), findsOneWidget);
    await t.pumpAndSettle(const Duration(seconds: 1));
  });
}
