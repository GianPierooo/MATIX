import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/finanzas/domain/gastos_anuales.dart';
import 'package:matix/features/finanzas/domain/metas.dart';
import 'package:matix/features/finanzas/domain/movimiento.dart';
import 'package:matix/features/finanzas/domain/planificacion.dart';

final _hoy = DateTime(2031, 3, 15);

Programado _p(
  String id,
  String nombre,
  double monto,
  DateTime fecha, {
  Frecuencia frecuencia = Frecuencia.anual,
  int cada = 1,
  TipoMovimiento tipo = TipoMovimiento.gasto,
}) => Programado(
  id: id,
  nombre: nombre,
  tipo: tipo,
  monto: monto,
  proximaFecha: fecha,
  diaAncla: fecha.day,
  frecuencia: frecuencia,
  cada: cada,
  cuentaId: 'bcp',
);

String _soles(double v) => 'S/ ${v.toStringAsFixed(2)}';

void main() {
  test('solo lo que llega de golpe: anual, cada 3+ meses o único lejano', () {
    final g = gastosAnuales(
      programados: [
        _p('soat', 'SOAT', 120, DateTime(2031, 11, 10)),
        _p('regalos', 'Regalos de diciembre', 600, DateTime(2031, 12, 20)),
        _p(
          'net',
          'Internet',
          99,
          DateTime(2031, 4, 1),
          frecuencia: Frecuencia.mensual,
        ),
        _p(
          'predial',
          'Predial',
          300,
          DateTime(2031, 6, 30),
          frecuencia: Frecuencia.mensual,
          cada: 3,
        ),
        _p(
          'viaje',
          'Pasajes',
          900,
          DateTime(2031, 8, 1),
          frecuencia: Frecuencia.unica,
        ),
        _p(
          'pronto',
          'Algo único',
          50,
          DateTime(2031, 4, 1),
          frecuencia: Frecuencia.unica,
        ),
        _p('lejos', 'Muy lejos', 50, DateTime(2032, 6, 1)),
        _p(
          'bono',
          'Gratificación',
          2000,
          DateTime(2031, 7, 15),
          tipo: TipoMovimiento.ingreso,
        ),
      ],
      metas: const [],
      hoy: _hoy,
    );
    expect(g.map((x) => x.programado.id), [
      'predial',
      'viaje',
      'soat',
      'regalos',
    ]);
    final soat = g.firstWhere((x) => x.programado.id == 'soat');
    expect(soat.meses, 8);
    expect(soat.cuota, 15);
    expect(
      textoGastoAnual(soat, _soles),
      'Aparta S/ 15.00 al mes durante 8 meses.',
    );
    expect(cuotaMensualTotal(g), 100 + 180 + 15 + 67);
  });

  test('si ya lo juntas con una meta, cuenta lo apartado', () {
    final meta = MetaCompra(
      id: 'm',
      nombre: 'soat',
      monto: 120,
      creadoEn: DateTime(2031, 1, 1),
      aportes: [
        AporteMeta(
          id: 'a',
          metaId: 'm',
          monto: 40,
          fecha: DateTime(2031, 2, 1),
        ),
      ],
    );
    final g = gastosAnuales(
      programados: [_p('soat', 'SOAT', 120, DateTime(2031, 11, 10))],
      metas: [meta],
      hoy: _hoy,
    ).single;
    expect(g.meta, isNotNull);
    expect(g.cuota, 10);
    expect(
      textoGastoAnual(g, _soles),
      'Llevas S/ 40.00 de S/ 120.00. Aparta S/ 10.00 al mes.',
    );
    final fila = filaMetaDeGasto(g);
    expect(fila['nombre'], 'SOAT');
    expect(fila['fecha_meta'], '2031-11-10');
    expect(fila['cuenta_id'], 'bcp');
  });
}
