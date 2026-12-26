import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/eventos/domain/evento.dart';

Evento _ev(DateTime ini, DateTime? fin, {bool todo = false}) => Evento(
      id: 'e',
      titulo: 'Viaje',
      iniciaEn: ini,
      terminaEn: fin,
      todoElDia: todo,
      creadoEn: ini,
      actualizadoEn: ini,
    );

/// Un instante a la hora [h] de Lima (UTC-5): los días se arman en hora de
/// Lima, en cualquier zona del teléfono.
DateTime _l(int d, [int h = 0]) => DateTime.utc(2026, 12, d, h + 5);

void main() {
  test('dia entero de varios dias sale en todos sus dias', () {
    final e = _ev(_l(20), _l(23), todo: true);
    expect(e.ocurreEn(DateTime(2026, 12, 19)), isFalse);
    for (var d = 20; d <= 23; d++) {
      expect(e.ocurreEn(DateTime(2026, 12, d)), isTrue, reason: 'dia $d');
    }
    expect(e.ocurreEn(DateTime(2026, 12, 24)), isFalse);
  });

  test('con hora que cruza la medianoche sale tambien el dia siguiente', () {
    final e = _ev(_l(20, 23), _l(21, 1));
    expect(e.ocurreEn(DateTime(2026, 12, 20)), isTrue);
    expect(e.ocurreEn(DateTime(2026, 12, 21)), isTrue);
    expect(e.ocurreEn(DateTime(2026, 12, 22)), isFalse);
  });

  test('el que termina justo a medianoche no toca el dia siguiente', () {
    final e = _ev(_l(20, 22), _l(21));
    expect(e.ocurreEn(DateTime(2026, 12, 21)), isFalse);
  });

  test('sin fin o de un solo dia: solo su dia', () {
    expect(_ev(_l(20, 9), null).ocurreEn(DateTime(2026, 12, 21)),
        isFalse);
    expect(
      _ev(_l(20), null, todo: true)
          .ocurreEn(DateTime(2026, 12, 20)),
      isTrue,
    );
  });
}
