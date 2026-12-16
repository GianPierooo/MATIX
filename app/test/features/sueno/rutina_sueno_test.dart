import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/sueno/domain/rutina_sueno.dart';

void main() {
  final hoy = DateTime.utc(2026, 12, 16);
  final manana = DateTime.utc(2026, 12, 17);

  test('diaIso rellena con ceros', () {
    expect(diaIso(DateTime.utc(2026, 3, 5)), '2026-03-05');
  });

  test('ida y vuelta: la noche 0 es hoy y la 1 mañana', () {
    final g = escribirNochesRutina([hoy, manana]);
    expect(g, '2026-12-16,2026-12-17');
    expect(nochesRutinaDe(g, hoy), [0]);
    expect(nochesRutinaDe(g, manana), [1]);
  });

  test('una noche que no está en la rutina no cancela nada', () {
    final g = escribirNochesRutina([hoy, manana]);
    expect(nochesRutinaDe(g, DateTime.utc(2026, 12, 15)), isEmpty);
  });

  test('sin nada guardado devuelve null (rutina de una versión vieja)', () {
    expect(nochesRutinaDe(null, hoy), isNull);
    expect(nochesRutinaDe('', hoy), isNull);
  });
}
