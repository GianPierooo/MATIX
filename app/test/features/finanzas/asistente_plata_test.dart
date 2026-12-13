import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/finanzas/domain/analitica_finanzas.dart';
import 'package:matix/features/finanzas/domain/asistente_plata.dart';
import 'package:matix/features/finanzas/domain/catalogo_finanzas.dart';

void main() {
  final hoy = DateTime(2026, 12, 13, 10); // domingo 13

  test('próxima fecha del día de pago, con fin de mes corto', () {
    expect(proximaFechaDelDia(15, hoy), DateTime(2026, 12, 15));
    expect(proximaFechaDelDia(13, hoy), DateTime(2026, 12, 13));
    expect(proximaFechaDelDia(1, hoy), DateTime(2027, 1, 1));
    expect(proximaFechaDelDia(31, DateTime(2027, 2, 3)), DateTime(2027, 2, 28));
    expect(proximaFechaDelDia(30, DateTime(2027, 1, 31)), DateTime(2027, 2, 28));
  });

  test('texto del día de pago', () {
    expect(textoDiaPago(13, hoy), 'Te pagan hoy');
    expect(textoDiaPago(14, hoy), 'Te pagan mañana');
    expect(textoDiaPago(30, hoy), 'Te pagan en 17 días');
  });

  test('el asistente solo se ofrece sin cuentas y sin haberlo hecho', () {
    const c = Cuenta(id: 'a', nombre: 'Yape');
    const arch = Cuenta(id: 'b', nombre: 'Viejo', archivada: true);
    expect(ofrecerAsistente(cuentas: const [], hecho: false), isTrue);
    expect(ofrecerAsistente(cuentas: const [arch], hecho: false), isTrue);
    expect(ofrecerAsistente(cuentas: const [c], hecho: false), isFalse);
    expect(ofrecerAsistente(cuentas: const [], hecho: true), isFalse);
  });

  test('poner saldo ajusta el saldo inicial sin tocar los movimientos', () {
    // Empezó con 100 y ya gastó 30 (saldo 70); hoy tiene de verdad 250.
    const c = Cuenta(id: 'a', nombre: 'BCP', saldoInicial: 100);
    expect(saldoInicialPara(c, 70, 250), 280);
    // Sin saldo inicial y gastos (saldo -45.50): hoy tiene 0.10.
    const d = Cuenta(id: 'b', nombre: 'Yape');
    expect(saldoInicialPara(d, -45.5, 0.1), 45.6);
  });

  test('top de categorías junta el resto en «Lo demás»', () {
    final cats = [
      for (final (n, t) in [('A', 50.0), ('B', 40.0), ('C', 30.0), ('D', 2.5), ('E', 1.25)])
        CategoriaTotal(n, t),
    ];
    final top = topCategorias(cats, 3);
    expect([for (final c in top) '${c.categoria} ${c.total}'],
        ['A 50.0', 'B 40.0', 'C 30.0', 'Lo demás 3.75']);
    expect(topCategorias(cats, 5).length, 5);
  });
}
