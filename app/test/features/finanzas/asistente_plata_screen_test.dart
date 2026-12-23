import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/finanzas/application/plata_prefs.dart';
import 'package:matix/features/finanzas/data/catalogo_finanzas_repository.dart';
import 'package:matix/features/finanzas/data/config_plata_repository.dart';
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

class _Config implements ConfigPlataRepository {
  ConfigPago? guardado;
  @override
  Future<ConfigPago?> leer() async => null;
  @override
  Future<void> guardar(ConfigPago c) async => guardado = c;
}

Widget _app(_Catalogo cat, _Plan plan, _Config cfg) => ProviderScope(
  overrides: [
    catalogoFinanzasRepoProvider.overrideWithValue(cat),
    planificacionRepoProvider.overrideWithValue(plan),
    configPlataRepoProvider.overrideWithValue(cfg),
    cuentasFinProvider.overrideWith((_) async => const <Cuenta>[]),
    movimientosListProvider.overrideWith((_) async => const <Movimiento>[]),
  ],
  child: const MaterialApp(home: AsistentePlataScreen()),
);

void main() {
  testWidgets('el día de pago sin monto se guarda en la base', (t) async {
    SharedPreferences.setMockInitialValues({});
    final cfg = _Config();
    final plan = _Plan();
    await t.pumpWidget(_app(_Catalogo(), plan, cfg));
    await t.pumpAndSettle();
    await t.tap(find.text('Saltar'));
    await t.pumpAndSettle();
    await t.tap(find.text('15'));
    await t.pump();
    await t.tap(find.text('Siguiente'));
    await t.pumpAndSettle();
    expect(cfg.guardado, (dia: 15, dia2: null, irregular: false));
    expect(plan.filas, isEmpty); // sin monto no crea el ingreso fijo
    expect(find.text('Paso 3 de 3'), findsOneWidget);
  });

  testWidgets('quincena e irregular se guardan en la base', (t) async {
    SharedPreferences.setMockInitialValues({});
    final cfg = _Config();
    await t.pumpWidget(_app(_Catalogo(), _Plan(), cfg));
    await t.pumpAndSettle();
    await t.tap(find.text('Saltar'));
    await t.pumpAndSettle();
    await t.tap(find.text('Irregular'));
    await t.pump();
    await t.tap(find.text('Siguiente'));
    await t.pumpAndSettle();
    expect(cfg.guardado, (dia: null, dia2: null, irregular: true));
  });

  testWidgets('un pago fijo sin monto no se descarta en silencio', (t) async {
    SharedPreferences.setMockInitialValues({});
    final plan = _Plan();
    await t.pumpWidget(_app(_Catalogo(), plan, _Config()));
    await t.pumpAndSettle();
    await t.tap(find.text('Saltar'));
    await t.pumpAndSettle();
    await t.tap(find.text('Saltar'));
    await t.pumpAndSettle();
    await t.tap(find.text('Internet'));
    await t.pump();
    await t.tap(find.text('Netflix'));
    await t.pump();
    await t.tap(find.text('Listo'));
    await t.pumpAndSettle();
    expect(
      find.text(
        'Falta el monto de Internet y Netflix. Ponlo o quítalo con la X '
        'para seguir.',
      ),
      findsOneWidget,
    );
    expect(plan.filas, isEmpty);
    expect(find.text('Paso 3 de 3'), findsOneWidget); // no se cerró
  });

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
    expect(find.text('Paso 1 de 3'), findsOneWidget);
    await t.tap(find.text('Yape'));
    await t.pump();
    await t.enterText(find.byKey(const Key('asistente-saldo-0')), '120.50');
    await t.tap(find.text('Siguiente'));
    await t.pumpAndSettle();
    expect(cat.guardadas, ['Yape 120.5']);
    expect(find.text('Paso 2 de 3'), findsOneWidget);
    await t.tap(find.text('Saltar'));
    await t.pumpAndSettle();
    expect(find.text('Paso 3 de 3'), findsOneWidget);
    expect(plan.filas, isEmpty);
  });
}
