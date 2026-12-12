import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/finanzas/domain/planificacion.dart';
import 'package:matix/features/finanzas/presentation/tu_mes_screen.dart';

AvancePresupuesto _a(
  String cat,
  double tope,
  double gastado, {
  bool semanal = false,
}) => AvancePresupuesto(
  presupuesto: Presupuesto(
    id: cat,
    categoriaId: cat,
    monto: tope,
    semanal: semanal,
  ),
  gastado: gastado,
  diasRestantes: 10,
  diasTotales: 31,
  diaActual: 21,
);

void main() {
  test('avisa el tope más pasado con el gasto del mes pasado', () {
    final aviso = avisoTopePasado(
      avances: [
        _a('comida', 800, 620),
        _a('delivery', 200, 240),
        _a('taxi', 100, 110),
      ],
      nombre: (id) => id == 'delivery' ? 'Delivery' : id,
      gastadoMesPasado: (p) => p.categoriaId == 'delivery' ? 210 : 0,
    );
    expect(aviso, contains('Delivery ya pasó su tope'));
    expect(aviso, contains('El mes pasado gastaste'));
  });

  test('sin topes pasados (ni semanales) no avisa', () {
    expect(
      avisoTopePasado(
        avances: [_a('comida', 800, 620), _a('salidas', 50, 90, semanal: true)],
        nombre: (id) => id,
        gastadoMesPasado: (_) => 0,
      ),
      isNull,
    );
  });
}
