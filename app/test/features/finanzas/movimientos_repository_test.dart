import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/finanzas/data/movimientos_repository.dart';
import 'package:matix/features/finanzas/domain/movimiento.dart';

/// La fila que el repo de movimientos manda a Supabase.
void main() {
  test('filaMovimiento manda la fecha como dia local', () {
    final fila = filaMovimiento(
      tipo: TipoMovimiento.gasto,
      monto: 15,
      categoria: 'Comida',
      fecha: DateTime(2026, 12, 10, 23, 59),
      nota: 'almuerzo',
    );
    expect(fila, {
      'tipo': 'gasto',
      'monto': 15.0,
      'categoria': 'Comida',
      'fecha': '2026-12-10',
      'nota': 'almuerzo',
    });
  });
}
