import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/finanzas/domain/avisos_cargos.dart';
import 'package:matix/features/finanzas/domain/movimiento.dart';
import 'package:matix/features/finanzas/domain/planificacion.dart';

final _hoy = DateTime(2031, 5, 20);
var _n = 0;

Movimiento _g(double monto, DateTime fecha, String nota, {String? prog}) {
  _n++;
  return Movimiento(
    id: 'm$_n',
    tipo: TipoMovimiento.gasto,
    monto: monto,
    categoria: 'Suscripciones',
    fecha: fecha,
    nota: nota,
    creadoEn: fecha,
    actualizadoEn: fecha,
    categoriaId: 'subs',
    cuentaId: 'visa',
    programadoId: prog,
  );
}

String _soles(double v) => 'S/ ${v.toStringAsFixed(2)}';

List<AvisoCargo> _avisos(
  List<Movimiento> movs, {
  List<Programado> progs = const [],
}) => avisosCargos(movimientos: movs, programados: progs, hoy: _hoy);

void main() {
  test('la clave del comercio ignora mayúsculas, números y relleno', () {
    expect(claveComercio(_g(1, _hoy, 'PAGO NETFLIX.COM 12345')), 'netflix');
    expect(
      claveComercio(_g(1, _hoy, 'Compra en Spotify Premium PE')),
      'spotify premium',
    );
    expect(claveComercio(_g(1, _hoy, '')), '');
  });

  test('suscripción nueva: cobra cada mes y no está en tus pagos', () {
    final movs = [
      _g(44.9, DateTime(2031, 4, 18), 'NETFLIX.COM'),
      _g(44.9, DateTime(2031, 5, 18), 'NETFLIX.COM'),
      _g(12, DateTime(2031, 5, 18), 'Bodega'),
    ];
    final a = _avisos(movs).single;
    expect(a.tipo, TipoAvisoCargo.suscripcionNueva);
    expect(tituloAvisoCargo(a), 'Parece una suscripción nueva: NETFLIX.COM');
    expect(a.proximaFecha, DateTime(2031, 6, 18));
    final fila = filaDeSuscripcion(a);
    expect(fila['monto'], 44.9);
    expect(fila['frecuencia'], 'mensual');
    expect(fila['categoria_id'], 'subs');
    // Si ya está en tus pagos, no avisa.
    final prog = Programado(
      id: 'p',
      nombre: 'Netflix',
      tipo: TipoMovimiento.gasto,
      monto: 44.9,
      proximaFecha: DateTime(2031, 6, 18),
      diaAncla: 18,
    );
    expect(_avisos(movs, progs: [prog]), isEmpty);
    // Y si lo descartaste, tampoco.
    expect(
      avisosCargos(
        movimientos: movs,
        programados: const [],
        hoy: _hoy,
        descartadas: {a.clave},
      ),
      isEmpty,
    );
  });

  test('subió de precio: siempre igual y ahora más caro', () {
    final movs = [
      _g(29.9, DateTime(2031, 2, 15), 'Spotify', prog: 'p'),
      _g(29.9, DateTime(2031, 3, 15), 'Spotify', prog: 'p'),
      _g(29.9, DateTime(2031, 4, 15), 'Spotify', prog: 'p'),
      _g(34.9, DateTime(2031, 5, 15), 'Spotify', prog: 'p'),
    ];
    final a = _avisos(movs).single;
    expect(a.tipo, TipoAvisoCargo.subePrecio);
    expect(a.antes, 29.9);
    expect(
      detalleAvisoCargo(a, _soles),
      'Antes pagabas S/ 29.90 y ahora S/ 34.90.',
    );
  });

  test('un recibo que varía cada mes no es subida de precio', () {
    final movs = [
      _g(80, DateTime(2031, 2, 15), 'Luz del Sur', prog: 'p'),
      _g(92, DateTime(2031, 3, 15), 'Luz del Sur', prog: 'p'),
      _g(85, DateTime(2031, 4, 15), 'Luz del Sur', prog: 'p'),
      _g(99, DateTime(2031, 5, 15), 'Luz del Sur', prog: 'p'),
    ];
    expect(_avisos(movs), isEmpty);
  });

  test('cobro duplicado en algo mensual o grande, no en el café', () {
    final dup = _avisos([
      _g(29.9, DateTime(2031, 4, 15), 'Spotify', prog: 'p'),
      _g(29.9, DateTime(2031, 5, 15), 'Spotify', prog: 'p'),
      _g(29.9, DateTime(2031, 5, 16), 'Spotify', prog: 'p'),
    ]);
    expect(dup.map((a) => a.tipo), [TipoAvisoCargo.duplicado]);
    expect(tituloAvisoCargo(dup.first), '¿Te cobraron dos veces en Spotify?');

    final grande = _avisos([
      _g(250, DateTime(2031, 5, 19), 'Tienda Ejemplo'),
      _g(250, DateTime(2031, 5, 19), 'TIENDA EJEMPLO'),
    ]);
    expect(grande.single.tipo, TipoAvisoCargo.duplicado);

    expect(
      _avisos([
        _g(8, DateTime(2031, 5, 19), 'Cafeteria'),
        _g(8, DateTime(2031, 5, 19), 'Cafeteria'),
      ]),
      isEmpty,
    );
  });

  test('el aviso de Hoy lleva su acción', () {
    final a = _avisos([
      _g(44.9, DateTime(2031, 4, 18), 'Netflix'),
      _g(44.9, DateTime(2031, 5, 18), 'Netflix'),
    ]).single;
    final h = avisoHoyDeCargo(a, soles: _soles);
    expect(h.id, a.clave);
    expect(h.accion, 'Agregar a pagos');
    expect(h.detalle, 'S/ 44.90 al mes');
  });
}
