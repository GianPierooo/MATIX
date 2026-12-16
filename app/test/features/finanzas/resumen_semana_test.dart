import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/finanzas/domain/movimiento.dart';
import 'package:matix/features/finanzas/domain/resumen_semana.dart';

var _n = 0;
Movimiento _g(
  double monto,
  DateTime fecha, {
  String categoria = 'Comida',
  String? prog,
  List<String> etiquetas = const [],
  TipoMovimiento tipo = TipoMovimiento.gasto,
}) {
  _n++;
  return Movimiento(
    id: 'm$_n',
    tipo: tipo,
    monto: monto,
    categoria: categoria,
    fecha: fecha,
    creadoEn: fecha,
    actualizadoEn: fecha,
    programadoId: prog,
    etiquetas: etiquetas,
  );
}

String _soles(double v) => 'S/ ${v.toStringAsFixed(2)}';

void main() {
  // Domingo 18 de mayo de 2031; la semana va del lunes 12 al domingo 18.
  final domingo = DateTime(2031, 5, 18);

  test('solo domingo y lunes, sobre la semana de lunes a domingo', () {
    expect(lunesDelResumen(domingo), DateTime(2031, 5, 12));
    expect(lunesDelResumen(DateTime(2031, 5, 19)), DateTime(2031, 5, 12));
    expect(lunesDelResumen(DateTime(2031, 5, 20)), isNull);
    expect(resumenSemana(const [], DateTime(2031, 5, 21)), isNull);
  });

  test('suma, compara con tu semana normal, hormiga y fin de semana', () {
    final movs = [
      // La semana: 3 hormiga (5+8+12), un almuerzo de 75 y 100 el sábado.
      _g(5, DateTime(2031, 5, 12)),
      _g(8, DateTime(2031, 5, 13)),
      _g(12, DateTime(2031, 5, 14)),
      _g(75, DateTime(2031, 5, 15)),
      _g(100, DateTime(2031, 5, 17)),
      // Un pago fijo chico no es hormiga; un cuadre ni un ingreso cuentan.
      _g(10, DateTime(2031, 5, 16), prog: 'p'),
      _g(50, DateTime(2031, 5, 16), etiquetas: const ['cuadre']),
      _g(900, DateTime(2031, 5, 16), tipo: TipoMovimiento.ingreso),
      // Semanas anteriores: 150 y 250 (promedio 200).
      _g(150, DateTime(2031, 5, 6)),
      _g(250, DateTime(2031, 4, 29)),
    ];
    final r = resumenSemana(movs, domingo)!;
    expect(r.gastado, 210);
    expect(r.promedio, 200);
    expect(r.nHormiga, 3);
    expect(r.hormiga, 25);
    expect(r.finde, 100);
    expect(r.clave, 'resumen:2031-05-12');
    final l = lineasResumen(r, _soles);
    expect(l[0], 'Gastaste S/ 210.00, parecido a tu semana normal.');
    expect(
      l[1],
      'Gastos hormiga: 3 gastitos de menos de S/ 15.00 que suman S/ 25.00.',
    );
    expect(l[2], 'El fin de semana se fue el 48 % (S/ 100.00).');
  });

  test('la categoría que se disparó contra el mismo tramo del mes pasado', () {
    final movs = [
      _g(300, DateTime(2031, 5, 10), categoria: 'Salidas'),
      _g(100, DateTime(2031, 4, 10), categoria: 'Salidas'),
      // Después del día 18 del mes pasado no cuenta.
      _g(500, DateTime(2031, 4, 25), categoria: 'Salidas'),
      _g(130, DateTime(2031, 5, 3), categoria: 'Ropa'),
      _g(60, DateTime(2031, 5, 3), categoria: 'Comida'),
      _g(50, DateTime(2031, 4, 3), categoria: 'Comida'),
    ];
    final d = categoriasDisparadas(movs, domingo);
    expect(d.map((x) => x.categoria), ['Salidas', 'Ropa']);
    final r = resumenSemana([...movs, _g(20, DateTime(2031, 5, 13))], domingo)!;
    final l = lineasResumen(r, _soles);
    expect(
      l,
      contains(
        'Se disparó Salidas: S/ 300.00 este mes contra S/ 100.00 a esta '
        'altura del mes pasado.',
      ),
    );
  });
}
