import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/captura_camara/domain/renglones.dart';

void main() {
  test('una tabla leída por columnas vuelve a quedar por filas', () {
    // Como la entrega ML Kit: primero la columna de fechas, luego la de
    // descripciones y al final la de montos.
    final fs = [
      const Fragmento('02/12', 10, 100, 40, 12),
      const Fragmento('03/12', 10, 120, 40, 12),
      const Fragmento('Compra', 80, 101, 60, 12),
      const Fragmento('Abono', 80, 121, 50, 12),
      const Fragmento('120.50', 300, 99, 50, 12),
      const Fragmento('2,000.00', 300, 119, 60, 12),
    ];
    expect(
      reconstruirTexto(fs),
      '02/12   Compra   120.50\n03/12   Abono   2,000.00',
    );
  });

  test('palabras pegadas van con un solo espacio', () {
    final fs = [
      const Fragmento('TOTAL', 10, 10, 40, 10),
      const Fragmento('S/', 53, 10, 12, 10),
      const Fragmento('9.70', 68, 10, 30, 10),
    ];
    expect(reconstruirTexto(fs), 'TOTAL S/ 9.70');
  });

  test('giro por la dirección de lectura', () {
    expect(giroDominante([(10.0, 1.0), (12.0, -1.0)]), 0);
    expect(giroDominante([(1.0, 30.0), (0.0, 20.0), (5.0, 1.0)]), 90);
    expect(giroDominante([(-20.0, 0.0)]), 180);
    expect(giroDominante([(0.0, -15.0)]), 270);
    expect(giroDominante(const []), 0);
  });

  test('una página girada 90° se endereza antes de agrupar', () {
    // Renglones verticales: el primero a la derecha (x=200), leído de arriba
    // abajo; el segundo a su izquierda (x=180).
    final fs = [
      const Fragmento('Hola', 200, 10, 12, 30),
      const Fragmento('mundo', 200, 45, 12, 40),
      const Fragmento('Chau', 180, 10, 12, 30),
    ];
    expect(reconstruirTexto(enderezar(fs, 90)), 'Hola mundo\nChau');
  });

  test('textoUsable descarta lo vacío y lo ilegible', () {
    expect(textoUsable(''), isFalse);
    expect(textoUsable('(cid:12)(cid:13)(cid:14)(cid:15)(cid:16)'), isFalse);
    expect(textoUsable('\uFFFD\uFFFD\uFFFD\uFFFD\uFFFD\uFFFD\uFFFD\uFFFD\uFFFD\uFFFD\uFFFD\uFFFD\uFFFD\uFFFD\uFFFD\uFFFD'), isFalse);
    expect(textoUsable('Estado de cuenta de diciembre 2026'), isTrue);
  });
}
