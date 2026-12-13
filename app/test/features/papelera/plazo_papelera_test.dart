import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/papelera/domain/plazo_papelera.dart';

void main() {
  final ahora = DateTime(2026, 12, 11, 12);

  test('cuenta los días que le quedan', () {
    expect(diasParaBorrar(ahora.subtract(const Duration(days: 1)), ahora), 29);
    expect(diasParaBorrar(ahora.subtract(const Duration(days: 29)), ahora), 1);
    expect(diasParaBorrar(ahora.subtract(const Duration(days: 40)), ahora), 0);
    expect(diasParaBorrar(null, ahora), isNull);
  });

  test('solo vence a los 30 días y nunca sin fecha', () {
    expect(
      vencioEnPapelera(ahora.subtract(const Duration(days: 29)), ahora),
      isFalse,
    );
    expect(
      vencioEnPapelera(ahora.subtract(const Duration(days: 30)), ahora),
      isTrue,
    );
    expect(vencioEnPapelera(null, ahora), isFalse);
  });

  test('texto del plazo', () {
    expect(textoPlazo(12), 'Se borra en 12 días');
    expect(textoPlazo(1), 'Se borra mañana');
    expect(textoPlazo(0), 'Se borra hoy');
    expect(textoPlazo(null), 'En la papelera');
  });

  group('textoVaciar', () {
    test('sin filtro habla de todo', () {
      expect(textoVaciar(1), startsWith('Se borra 1 cosa para siempre'));
      expect(textoVaciar(9), startsWith('Se borran 9 cosas'));
      expect(textoVaciar(9), isNot(contains('Lo demás')));
    });
    test('con filtro dice cuántas de ese tipo y que lo demás se queda', () {
      final t = textoVaciar(2, tipo: 'tareas');
      expect(t, startsWith('Se borran 2 tareas para siempre'));
      expect(t, contains('Lo demás se queda en la papelera.'));
    });
  });}
