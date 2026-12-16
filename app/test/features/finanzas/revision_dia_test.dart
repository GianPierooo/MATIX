import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/finanzas/domain/captura_auto.dart';
import 'package:matix/features/finanzas/domain/movimiento.dart';
import 'package:matix/features/finanzas/domain/revision_dia.dart';

Captura _c(
  String id,
  EstadoCaptura estado,
  String utc, {
  double monto = 10,
  TipoMovimiento tipo = TipoMovimiento.gasto,
  String? movimientoId,
}) => Captura(
  id: id,
  via: 'notificacion',
  estado: estado,
  recibidoEn: DateTime.parse(utc),
  tipo: tipo,
  monto: monto,
  comercio: 'Tienda $id',
  movimientoId: movimientoId,
);

String _soles(double v) => 'S/ ${v.toStringAsFixed(2)}';

void main() {
  final hoy = DateTime(2026, 12, 16);

  test('separa lo pendiente de lo que hoy se anotó solo, en hora de Lima', () {
    final r = revisionDelDia(
      [
        _c('a', EstadoCaptura.porRevisar, '2026-12-10T15:00:00Z'),
        // 22:00 del 16 en Lima (03:00 UTC del 17): es de hoy.
        _c('b', EstadoCaptura.guardado, '2026-12-17T03:00:00Z', monto: 25.5),
        // 22:00 del 15 en Lima: ayer, no cuenta.
        _c('c', EstadoCaptura.guardado, '2026-12-16T03:00:00Z', monto: 99),
        _c(
          'd',
          EstadoCaptura.guardado,
          '2026-12-16T15:00:00Z',
          monto: 500,
          tipo: TipoMovimiento.ingreso,
        ),
        _c('e', EstadoCaptura.descartado, '2026-12-16T15:00:00Z'),
      ],
      const [],
      hoy,
    );
    expect(r.porRevisar.map((c) => c.id), ['a']);
    expect(r.guardadasHoy.map((c) => c.id), ['b', 'd']);
    expect(r.gastadoSoloHoy, 25.5);
    expect(r.pendientes, 1);
    expect(r.vacia, isFalse);
  });

  test('sin nada que mirar queda vacía', () {
    final r = revisionDelDia(
      [_c('c', EstadoCaptura.guardado, '2026-12-14T15:00:00Z')],
      const [],
      hoy,
    );
    expect(r.vacia, isTrue);
    expect(textoRevisionDelDia(r, _soles), 'Hoy no entró nada solo.');
  });

  test('cuenta lo guardado sin categoría', () {
    final mov = Movimiento(
      id: 'm1',
      tipo: TipoMovimiento.gasto,
      monto: 10,
      categoria: '',
      fecha: hoy,
      nota: '',
      creadoEn: hoy,
      actualizadoEn: hoy,
    );
    final r = revisionDelDia(
      [
        _c(
          'x',
          EstadoCaptura.guardado,
          '2026-12-12T15:00:00Z',
          movimientoId: 'm1',
        ),
      ],
      [mov],
      hoy,
    );
    expect(r.sinCategoria.map((c) => c.id), ['x']);
    expect(textoRevisionDelDia(r, _soles), '1 no tiene categoría.');
  });

  test('la frase junta lo anotado, lo pendiente y dice si todo cuadra', () {
    expect(
      textoRevisionDelDia(
        RevisionDelDia(
          guardadasHoy: [
            _c('b', EstadoCaptura.guardado, '2026-12-16T15:00:00Z'),
            _c('d', EstadoCaptura.guardado, '2026-12-16T15:00:00Z'),
          ],
          gastadoSoloHoy: 20,
        ),
        _soles,
      ),
      'Hoy se anotaron solos 2 movimientos, S/ 20.00 en gastos. '
      'Todo está en orden.',
    );
    expect(
      textoRevisionDelDia(
        RevisionDelDia(
          porRevisar: [
            _c('a', EstadoCaptura.porRevisar, '2026-12-16T15:00:00Z'),
            _c('z', EstadoCaptura.porRevisar, '2026-12-16T15:00:00Z'),
          ],
        ),
        _soles,
      ),
      '2 esperan que me digas si los guardo.',
    );
  });
}
