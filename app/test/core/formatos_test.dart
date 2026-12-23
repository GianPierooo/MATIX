import 'package:flutter_test/flutter_test.dart';
import 'package:matix/core/formatos.dart';

void main() {
  test('miles: un solo formato (2,147 y 2,147.50)', () {
    expect(numeroMatix(2147), '2,147');
    expect(numeroMatix(2147.4), '2,147');
    expect(numeroMatix(2147.5, decimales: 2), '2,147.50');
    expect(numeroMatix(72.0, hastaDecimales: 1), '72');
    expect(numeroMatix(72.46, hastaDecimales: 1), '72.5');
    expect(numeroMatix(999), '999');
  });

  test('hora: 12 horas con a. m. / p. m.', () {
    expect(horaMatix(DateTime(2026, 12, 23, 23, 10)), '11:10 p. m.');
    expect(horaMatix(DateTime(2026, 12, 23, 9, 5)), '9:05 a. m.');
    expect(horaMatix(DateTime(2026, 12, 23, 12)), '12:00 p. m.');
    expect(horaMatix(DateTime(2026, 12, 23)), '12:00 a. m.');
    expect(horaCompactaMatix(DateTime(2026, 12, 23, 14, 30)), '14:30');
  });

  test('duración: horas y minutos, nunca 7,3 h', () {
    expect(duracionMatix(const Duration(hours: 7, minutes: 20)), '7 h 20 min');
    expect(duracionMatix(const Duration(hours: 8)), '8 h');
    expect(duracionMatix(const Duration(minutes: 45)), '45 min');
  });
}
