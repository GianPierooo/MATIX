import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/widgets/animados.dart';
import 'package:matix/features/finanzas/domain/catalogo_finanzas.dart';
import 'package:matix/features/finanzas/domain/movimiento.dart';
import 'package:matix/features/finanzas/domain/planificacion.dart';
import 'package:matix/features/finanzas/presentation/captura_rapida_finanzas.dart'
    show hoyLima;
import 'package:matix/features/finanzas/presentation/resumen_tope_mes.dart';
import 'package:matix/features/finanzas/providers/movimientos_providers.dart';
import 'package:matix/theme/matix_colors.dart';

Movimiento _gasto(double monto) {
  final h = hoyLima();
  return Movimiento(
    id: 'm$monto',
    tipo: TipoMovimiento.gasto,
    monto: monto,
    categoria: 'Otros',
    fecha: h,
    creadoEn: h,
    actualizadoEn: h,
  );
}

Future<void> _montar(
  WidgetTester t, {
  required List<Movimiento> movs,
  Presupuesto? tope,
}) async {
  await t.pumpWidget(
    ProviderScope(
      overrides: [
        movimientosListProvider.overrideWith((_) async => movs),
        topeMesProvider.overrideWith((_) async => tope),
        categoriasFinProvider.overrideWith((_) async => const <CategoriaFin>[]),
      ],
      child: const MaterialApp(home: Scaffold(body: ResumenTopeMesCard())),
    ),
  );
  await t.pumpAndSettle();
}

void main() {
  test('el color de la barra cambia al 80 % y al pasarse', () {
    expect(colorDeFraccion(0.5), MatixColors.green);
    expect(colorDeFraccion(0.8), MatixColors.amber);
    expect(colorDeFraccion(0.99), MatixColors.amber);
    expect(colorDeFraccion(1.0), MatixColors.red);
  });

  testWidgets('sin tope invita a ponerse uno y muestra lo gastado', (t) async {
    await _montar(t, movs: [_gasto(120)]);
    expect(find.text('S/ 120.00'), findsOneWidget);
    expect(find.text('Ponte un tope'), findsOneWidget);
    expect(find.byType(BarraAnimada), findsNothing);
  });

  testWidgets('con tope muestra barra, porcentaje y lo que queda', (t) async {
    await _montar(
      t,
      movs: [_gasto(850)],
      tope: const Presupuesto(id: 't', categoriaId: kTopeGeneral, monto: 1000),
    );
    expect(find.text('de S/ 1,000.00'), findsOneWidget);
    expect(find.text('85 %'), findsOneWidget);
    final barra = t.widget<BarraAnimada>(find.byType(BarraAnimada));
    expect(barra.valor, closeTo(0.85, 0.001));
    expect(barra.color, MatixColors.amber);
    expect(barra.alerta, isFalse);
    expect(find.textContaining('Te quedan S/ 150.00'), findsOneWidget);
  });

  testWidgets('pasado el tope la barra va en rojo', (t) async {
    await _montar(
      t,
      movs: [_gasto(1200)],
      tope: const Presupuesto(id: 't', categoriaId: kTopeGeneral, monto: 1000),
    );
    final barra = t.widget<BarraAnimada>(find.byType(BarraAnimada));
    expect(barra.color, MatixColors.red);
    expect(barra.alerta, isTrue);
    expect(find.text('Te pasaste por S/ 200.00.'), findsOneWidget);
  });
}
