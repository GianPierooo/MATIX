import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/finanzas/data/catalogo_finanzas_repository.dart';
import 'package:matix/features/finanzas/data/planificacion_repository.dart';
import 'package:matix/features/finanzas/domain/catalogo_finanzas.dart';
import 'package:matix/features/finanzas/domain/movimiento.dart';
import 'package:matix/features/finanzas/domain/planificacion.dart';
import 'package:matix/features/finanzas/presentation/asistente_plata.dart';
import 'package:matix/features/finanzas/providers/movimientos_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Catalogo extends Fake implements CatalogoFinanzasRepository {
  final guardadas = <String>[];

  @override
  Future<Cuenta> guardarCuenta({
    String? id,
    required String nombre,
    required TipoCuenta tipo,
    required double saldoInicial,
    DatosTarjeta? tarjeta,
    Moneda? moneda,
  }) async {
    guardadas.add('$nombre $saldoInicial');
    return Cuenta(
      id: 'n',
      nombre: nombre,
      tipo: tipo,
      saldoInicial: saldoInicial,
    );
  }
}

class _Plan extends Fake implements PlanificacionRepository {
  final filas = <Map<String, dynamic>>[];

  @override
  Future<Programado> guardarProgramado(
    Map<String, dynamic> fila, {
    String? id,
  }) async {
    filas.add(fila);
    throw UnimplementedError(); // no se usa el resultado
  }
}

void main() {
  testWidgets('paso 1 crea la cuenta con su saldo; los demás se saltan', (
    t,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final cat = _Catalogo();
    final plan = _Plan();
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          catalogoFinanzasRepoProvider.overrideWithValue(cat),
          planificacionRepoProvider.overrideWithValue(plan),
          cuentasFinProvider.overrideWith((_) async => const <Cuenta>[]),
          movimientosListProvider.overrideWith(
            (_) async => const <Movimiento>[],
          ),
        ],
        child: const MaterialApp(home: AsistentePlataScreen()),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('Paso 1 de 3 · Tus cuentas'), findsOneWidget);
    await t.tap(find.text('Yape'));
    await t.pump();
    await t.enterText(find.byKey(const Key('asistente-saldo-0')), '120.50');
    await t.tap(find.text('Siguiente'));
    await t.pumpAndSettle();
    expect(cat.guardadas, ['Yape 120.5']);
    expect(find.text('Paso 2 de 3 · Tu día de pago'), findsOneWidget);
    await t.tap(find.text('Saltar'));
    await t.pumpAndSettle();
    expect(find.text('Paso 3 de 3 · Tus pagos fijos'), findsOneWidget);
    expect(plan.filas, isEmpty);
  });
}
