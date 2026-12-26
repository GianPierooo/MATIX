import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/captura_camara/domain/estado_cuenta.dart';
import 'package:matix/features/finanzas/domain/moneda.dart';
import 'package:matix/features/finanzas/domain/movimiento.dart';

/// Estados de cuenta INVENTADOS (bancos, montos y nombres de ejemplo).
void main() {
  final hoy = DateTime(2026, 12, 20);

  test('banco con saldo: el signo sale del cambio de saldo', () {
    const texto = '''
BANCO EJEMPLO   ESTADO DE CUENTA
Cuenta de ahorros soles
SALDO ANTERIOR   1,500.00
FECHA   DESCRIPCION   MONTO   SALDO
02/12   COMPRA TIENDA UNO   120.50   1,379.50
03/12   ABONO SUELDO DICIEMBRE   2,000.00   3,379.50
05/12   RETIRO CAJERO   300.00   3,079.50
08/12   PAGO SERVICIO LUZ   85.90   2,993.60
''';
    final ms = movimientosDeTexto(texto, hoy);
    expect(ms, hasLength(4));
    expect(ms[0].descripcion, 'COMPRA TIENDA UNO');
    expect(ms[0].monto, 120.50);
    expect(ms[0].esIngreso, isFalse);
    expect(ms[1].esIngreso, isTrue);
    expect(ms[1].monto, 2000);
    expect(ms[2].esIngreso, isFalse);
    expect(ms[3].fecha, DateTime(2026, 12, 8));
    expect(pareceEstadoDeCuenta(texto, hoy), isTrue);
  });

  test('montos con coma decimal y signo menos', () {
    const texto = '''
Movimientos
10.11.2026  Supermercado Ejemplo  -1.234,50
11.11.2026  Devolucion compra  45,00
12.11.2026  Cafe  -12,00
''';
    final ms = movimientosDeTexto(texto, hoy);
    expect(ms, hasLength(3));
    expect(ms[0].monto, 1234.50);
    expect(ms[0].esIngreso, isFalse);
    expect(ms[1].esIngreso, isTrue);
    expect(ms[1].fecha, DateTime(2026, 11, 11));
  });

  test('tarjeta en dolares con mes en letras y dos fechas', () {
    const texto = '''
TARJETA EJEMPLO - DETALLE DE CONSUMOS
Moneda: US\$ dólares
15 NOV  16 NOV  TIENDA ONLINE EJEMPLO   US\$ 49.99
20 NOV  21 NOV  SU PAGO GRACIAS   100.00 CR
22 NOV  22 NOV  APP DE MUSICA   9.99
''';
    final ms = movimientosDeTexto(texto, hoy);
    expect(ms, hasLength(3));
    expect(ms[0].descripcion, 'TIENDA ONLINE EJEMPLO');
    expect(ms.every((m) => m.moneda == Moneda.usd), isTrue);
    expect(ms[1].esIngreso, isTrue);
    expect(ms[2].esIngreso, isFalse);
  });

  test('fecha sin año que caería en el futuro va al año anterior', () {
    final ms = movimientosDeTexto('28/12 Compra 10.00\n', DateTime(2026, 1, 5));
    expect(ms.single.fecha, DateTime(2025, 12, 28));
  });

  test('ignora renglones sin fecha al inicio o sin céntimos', () {
    const texto = '''
Total de cargos 500.00
Cuota 3 de 12
05/12 Referencia 123456
06/12 Compra 18.90
''';
    final ms = movimientosDeTexto(texto, hoy);
    expect(ms, hasLength(1));
    expect(pareceEstadoDeCuenta(texto, hoy), isFalse);
  });

  test('una boleta no parece estado de cuenta', () {
    const boleta = '''
TIENDA EJEMPLO SAC
RUC 20123456789
BOLETA B001-123
Fecha: 05/12/2026
1 Arroz 5.50
1 Leche 4.20
TOTAL S/ 9.70
''';
    expect(pareceEstadoDeCuenta(boleta, hoy), isFalse);
  });

  test('marca lo ya registrado: mismo monto y tipo a dos días o menos', () {
    final leidos = [
      MovimientoLeido(fecha: DateTime(2026, 12, 2), descripcion: 'A', monto: 120.5, esIngreso: false),
      MovimientoLeido(fecha: DateTime(2026, 12, 2), descripcion: 'B', monto: 120.5, esIngreso: false),
      MovimientoLeido(fecha: DateTime(2026, 12, 9), descripcion: 'C', monto: 50, esIngreso: false),
    ];
    final existentes = [
      Movimiento(
        id: '1',
        tipo: TipoMovimiento.gasto,
        monto: 120.5,
        categoria: 'Otros',
        fecha: DateTime(2026, 12, 3),
        nota: '',
        creadoEn: DateTime(2026, 12, 3),
        actualizadoEn: DateTime(2026, 12, 3),
      ),
    ];
    final r = marcarRegistrados(leidos, existentes);
    expect(r[0].yaRegistrado, isTrue);
    expect(r[1].yaRegistrado, isFalse, reason: 'cada existente empareja una vez');
    expect(r[2].yaRegistrado, isFalse);
  });
}
