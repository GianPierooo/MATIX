import 'package:flutter_test/flutter_test.dart';
import 'package:matix/core/comandos/fechas_es.dart';

void main() {
  test('nombres de mes y día para otros lectores', () {
    expect(numeroDeMes('diciembre'), 12);
    expect(numeroDeMes('setiembre'), 9);
    expect(numeroDeMes('lunes'), isNull);
    expect(numeroDeDia('lunes'), DateTime.monday);
    expect(numeroDeDia('domingo'), DateTime.sunday);
    expect(numeroDeDia('miercoles'), DateTime.wednesday);
    expect(nombresDeMes, contains('enero'));
    expect(nombresDeDia.length, 7);
  });
}
