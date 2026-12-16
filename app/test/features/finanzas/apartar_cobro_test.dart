import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/finanzas/domain/apartar_cobro.dart';
import 'package:matix/features/finanzas/domain/metas.dart';
import 'package:matix/features/finanzas/domain/movimiento.dart';

final _hoy = DateTime(2031, 3, 15);

Movimiento _ing(
  String id,
  double monto,
  DateTime fecha, {
  String nota = 'Sueldo',
  String? programadoId,
}) => Movimiento(
  id: id,
  tipo: TipoMovimiento.ingreso,
  monto: monto,
  categoria: 'Sueldo',
  fecha: fecha,
  nota: nota,
  creadoEn: fecha,
  actualizadoEn: fecha,
  programadoId: programadoId,
);

MetaCompra _meta(
  String id,
  double monto, {
  DateTime? fecha,
  String? cuentaId,
  double apartado = 0,
}) => MetaCompra(
  id: id,
  nombre: 'Meta $id',
  monto: monto,
  creadoEn: DateTime(2031, 1, 1),
  fechaMeta: fecha,
  cuentaId: cuentaId,
  aportes: [
    if (apartado > 0)
      AporteMeta(
        id: 'a$id',
        metaId: id,
        monto: apartado,
        fecha: DateTime(2031, 2, 1),
      ),
  ],
);

String _soles(double v) => 'S/ ${v.toStringAsFixed(2)}';

void main() {
  test('el ingreso que cuenta: reciente y grande, o de un programado', () {
    expect(ingresoParaApartar([_ing('chico', 50, _hoy)], _hoy), isNull);
    expect(
      ingresoParaApartar([_ing('viejo', 3000, DateTime(2031, 3, 1))], _hoy),
      isNull,
    );
    expect(
      ingresoParaApartar([
        _ing('prog', 120, _hoy, programadoId: 'p'),
      ], _hoy)?.id,
      'prog',
    );
    expect(
      ingresoParaApartar([
        _ing('a', 400, _hoy),
        _ing('b', 2500, DateTime(2031, 3, 14)),
      ], _hoy)?.id,
      'b',
    );
  });

  test('con fecha aparta lo del mes; sin fecha, un 10 % repartido', () {
    final s = sugerirApartar(
      movimientos: [_ing('s', 2000, _hoy)],
      metas: [
        // Faltan 600 en ~3 meses (15 jun): 200 al mes.
        _meta('laptop', 600, fecha: DateTime(2031, 6, 13)),
        _meta('viaje', 5000),
      ],
      librePorCuenta: const {},
      hoy: _hoy,
    )!;
    expect(
      {for (final r in s.repartos) r.meta.id: r.monto},
      {'laptop': 200, 'viaje': 200},
    );
    expect(s.total, 400);
    expect(
      textoApartar(s, _soles),
      'Te entraron S/ 2000.00 de Sueldo. ¿Apartas S/ 400.00 para tus metas?',
    );
  });

  test('nunca más de la mitad del ingreso ni de lo libre de la cuenta', () {
    final s = sugerirApartar(
      movimientos: [_ing('s', 1000, _hoy)],
      metas: [
        _meta('urgente', 3000, fecha: DateTime(2031, 3, 30), cuentaId: 'bcp'),
      ],
      librePorCuenta: const {'bcp': 320.75},
      hoy: _hoy,
    )!;
    expect(s.repartos.single.monto, 320);
    final sinLibre = sugerirApartar(
      movimientos: [_ing('s', 1000, _hoy)],
      metas: [_meta('m', 3000, fecha: DateTime(2031, 3, 30), cuentaId: 'bcp')],
      librePorCuenta: const {'bcp': 0},
      hoy: _hoy,
    );
    expect(sinLibre, isNull);
    final tope = sugerirApartar(
      movimientos: [_ing('s', 1000, _hoy)],
      metas: [_meta('m', 3000, fecha: DateTime(2031, 3, 30))],
      librePorCuenta: const {},
      hoy: _hoy,
    )!;
    expect(tope.total, 500);
  });

  test('no sugiere si ya dijiste ahora no, ni para metas completas', () {
    final movs = [_ing('s', 2000, _hoy)];
    final metas = [_meta('m', 500)];
    final s = sugerirApartar(
      movimientos: movs,
      metas: metas,
      librePorCuenta: const {},
      hoy: _hoy,
    )!;
    expect(
      sugerirApartar(
        movimientos: movs,
        metas: metas,
        librePorCuenta: const {},
        hoy: _hoy,
        descartadas: {s.clave},
      ),
      isNull,
    );
    expect(
      sugerirApartar(
        movimientos: movs,
        metas: [_meta('lista', 500, apartado: 500)],
        librePorCuenta: const {},
        hoy: _hoy,
      ),
      isNull,
    );
  });
}
