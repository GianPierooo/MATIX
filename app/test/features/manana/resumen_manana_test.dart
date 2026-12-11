import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/manana/domain/resumen_manana.dart';

void main() {
  test('párrafo con eventos, tareas, lo importante y un pago', () {
    expect(
      parrafoManana(
        eventos: 2,
        tareas: 1,
        importante: 'la llamada a las 16:00',
        pago: 'la luz vence mañana',
      ),
      'Hoy tienes 2 eventos y 1 tarea. Lo más importante: la llamada a las '
      '16:00. Y no olvides: la luz vence mañana.',
    );
  });

  test('día libre', () {
    expect(
      parrafoManana(eventos: 0, tareas: 0),
      'Hoy tienes el día libre en la agenda.',
    );
  });

  test('cerradasAyer cuenta en hora de Lima', () {
    final hoy = DateTime(2026, 12, 11);
    final c = [
      DateTime.utc(2026, 12, 10, 15), // 10-dic 10:00 Lima
      DateTime.utc(2026, 12, 11, 3), // 10-dic 22:00 Lima
      DateTime.utc(2026, 12, 11, 15), // hoy
      null,
    ];
    expect(cerradasAyer(c, hoy), 2);
  });
}
