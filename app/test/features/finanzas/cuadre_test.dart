import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/finanzas/domain/catalogo_finanzas.dart';
import 'package:matix/features/finanzas/domain/cuadre.dart';
import 'package:matix/features/finanzas/domain/movimiento.dart';

String _soles(double v) => 'S/ ${v.toStringAsFixed(2)}';

void main() {
  const yape = Cuenta(id: 'y', nombre: 'Yape', tipo: TipoCuenta.billetera);
  const visa = Cuenta(id: 't', nombre: 'Visa', tipo: TipoCuenta.tarjeta);

  test('si hay menos de lo que dice Matix, faltan gastos', () {
    final q = cuadreDe(yape, enApp: 150, real: 112.5);
    expect(q.diferencia, -37.5);
    expect(q.tipoAnotar, TipoMovimiento.gasto);
    expect(q.monto, 37.5);
    expect(
      textoCuadre(q, _soles),
      'Tienes S/ 37.50 menos de lo que dice Matix: faltan gastos por anotar.',
    );
  });

  test('si hay más, falta un ingreso; si es igual, cuadra', () {
    final q = cuadreDe(yape, enApp: 100, real: 120);
    expect(q.tipoAnotar, TipoMovimiento.ingreso);
    final igual = cuadreDe(yape, enApp: 100.001, real: 100);
    expect(igual.cuadra, isTrue);
    expect(igual.tipoAnotar, isNull);
    expect(textoCuadre(igual, _soles), 'Cuadra. No falta anotar nada.');
  });

  test('en la tarjeta se escribe lo que debes', () {
    // Matix dice que debes 300 (saldo −300); de verdad debes 340.
    final mas = cuadreDe(visa, enApp: -300, real: 340);
    expect(mas.diferencia, -40);
    expect(mas.tipoAnotar, TipoMovimiento.gasto);
    expect(textoCuadre(mas, _soles), contains('faltan compras'));
    // Debes menos: falta un pago, que no se adivina.
    final menos = cuadreDe(visa, enApp: -300, real: 250);
    expect(menos.diferencia, 50);
    expect(menos.tipoAnotar, isNull);
    expect(textoCuadre(menos, _soles), contains('falta anotar un pago'));
  });
}
