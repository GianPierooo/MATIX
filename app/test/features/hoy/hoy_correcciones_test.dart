import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/hoy/domain/aviso_hoy.dart';

void main() {
  test('el evento de la tarjeta AHORA no se repite en Lo importante', () {
    const delEvento = AvisoHoy(
      id: 'agenda:ev1:2026-12-23T15:00:00.000Z',
      area: AreaAviso.agenda,
      prioridad: 1,
      titulo: 'Reunión',
    );
    const otro = AvisoHoy(
      id: 'agenda:ev2:2026-12-23T18:00:00.000Z',
      area: AreaAviso.agenda,
      prioridad: 1,
      titulo: 'Clase',
    );
    expect(esAvisoDelEvento(delEvento, 'ev1'), isTrue);
    expect(esAvisoDelEvento(otro, 'ev1'), isFalse);
    expect(esAvisoDelEvento(delEvento, null), isFalse);
    // "ev1" no debe tapar a "ev10".
    const parecido = AvisoHoy(
      id: 'agenda:ev10:2026-12-23T18:00:00.000Z',
      area: AreaAviso.agenda,
      prioridad: 1,
      titulo: 'Otra',
    );
    expect(esAvisoDelEvento(parecido, 'ev1'), isFalse);
  });
}
