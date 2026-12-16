import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/finanzas/domain/coincidencias_pago.dart';
import 'package:matix/features/finanzas/domain/movimiento.dart';
import 'package:matix/features/finanzas/domain/pagos.dart';
import 'package:matix/features/finanzas/domain/planificacion.dart';

final _hoy = DateTime(2031, 3, 12);

Programado _prog(
  String id,
  String nombre,
  double monto,
  DateTime fecha, {
  String? categoriaId,
}) => Programado(
  id: id,
  nombre: nombre,
  tipo: TipoMovimiento.gasto,
  monto: monto,
  proximaFecha: fecha,
  diaAncla: fecha.day,
  categoriaId: categoriaId,
);

Movimiento _mov(
  String id,
  double monto,
  DateTime fecha, {
  String nota = '',
  String categoria = 'Otros',
  String? categoriaId,
  String? programadoId,
  TipoMovimiento tipo = TipoMovimiento.gasto,
}) => Movimiento(
  id: id,
  tipo: tipo,
  monto: monto,
  categoria: categoria,
  fecha: fecha,
  nota: nota,
  creadoEn: fecha,
  actualizadoEn: fecha,
  categoriaId: categoriaId,
  programadoId: programadoId,
);

List<PagoPrevisto> _pagos(List<Programado> ps) => pagosPrevistos(
  programados: ps,
  deudas: const [],
  desde: DateTime(_hoy.year, _hoy.month, 1),
  hasta: DateTime(_hoy.year, _hoy.month + 2, 0),
  hoy: _hoy,
);

String _soles(double v) => 'S/ ${v.toStringAsFixed(2)}';

void main() {
  final luz = _prog(
    'luz',
    'Luz',
    80,
    DateTime(2031, 3, 15),
    categoriaId: 'serv',
  );
  final net = _prog('net', 'Internet hogar', 99.9, DateTime(2031, 3, 16));

  test('reconoce la luz por el nombre aunque el monto varíe', () {
    final r = coincidenciasPago(
      movimientos: [
        _mov('m1', 86.30, DateTime(2031, 3, 11), nota: 'PAGO LUZ DEL SUR'),
        _mov('m2', 15, DateTime(2031, 3, 11), nota: 'Bodega'),
      ],
      pagos: _pagos([luz, net]),
      hoy: _hoy,
    );
    expect(r, hasLength(1));
    expect(r.single.movimiento.id, 'm1');
    expect(r.single.pago.id, 'luz');
    expect(
      preguntaCoincidencia(r.single, _soles),
      '¿Tu gasto de S/ 86.30 en PAGO LUZ DEL SUR es tu pago de Luz?',
    );
  });

  test('por la categoría del pago, o por monto exacto en fecha cercana', () {
    final r = coincidenciasPago(
      movimientos: [
        _mov('cat', 78, DateTime(2031, 3, 10), categoriaId: 'serv'),
        _mov('exacto', 99.90, DateTime(2031, 3, 12), nota: 'X'),
      ],
      pagos: _pagos([luz, net]),
      hoy: _hoy,
    );
    expect(
      {for (final c in r) c.movimiento.id: c.pago.id},
      {'cat': 'luz', 'exacto': 'net'},
    );
  });

  test('no pregunta si el monto se aleja, ya tiene pago o lo descartaste', () {
    final movs = [
      _mov('lejos', 140, DateTime(2031, 3, 11), nota: 'luz'),
      _mov(
        'enlazado',
        80,
        DateTime(2031, 3, 11),
        nota: 'luz',
        programadoId: 'luz',
      ),
      _mov(
        'ingreso',
        80,
        DateTime(2031, 3, 11),
        nota: 'luz',
        tipo: TipoMovimiento.ingreso,
      ),
      _mov('viejo', 80, DateTime(2031, 2, 20), nota: 'luz'),
    ];
    expect(
      coincidenciasPago(movimientos: movs, pagos: _pagos([luz]), hoy: _hoy),
      isEmpty,
    );
    final una = coincidenciasPago(
      movimientos: [_mov('m1', 80, DateTime(2031, 3, 11), nota: 'luz')],
      pagos: _pagos([luz]),
      hoy: _hoy,
    ).single;
    expect(
      coincidenciasPago(
        movimientos: [_mov('m1', 80, DateTime(2031, 3, 11), nota: 'luz')],
        pagos: _pagos([luz]),
        hoy: _hoy,
        descartadas: {una.clave},
      ),
      isEmpty,
    );
  });

  test('un pago se lo lleva el gasto más claro; cada uno sale una vez', () {
    final r = coincidenciasPago(
      movimientos: [
        _mov('a', 70, DateTime(2031, 3, 5), categoriaId: 'serv'),
        _mov('b', 80, DateTime(2031, 3, 12), nota: 'Luz'),
      ],
      pagos: _pagos([luz]),
      hoy: _hoy,
    );
    expect(r.map((c) => c.movimiento.id), ['b']);
  });

  test('pagos lejanos en el futuro no se adivinan', () {
    final lejano = _prog('agua', 'Agua', 40, DateTime(2031, 4, 20));
    expect(
      coincidenciasPago(
        movimientos: [_mov('m', 40, DateTime(2031, 3, 12), nota: 'agua')],
        pagos: _pagos([lejano]),
        hoy: _hoy,
      ),
      isEmpty,
    );
  });
}
