import 'package:flutter_test/flutter_test.dart';
import 'package:matix/widgets/captura_linea.dart';

void main() {
  // Viernes 11 de diciembre de 2026, 17:50 en Lima (hora de pared).
  final ahora = DateTime.utc(2026, 12, 11, 17, 50);

  test('etiqueta del día: Hoy, Mañana o día corto', () {
    expect(etiquetaDia(DateTime.utc(2026, 12, 11, 20), ahora), 'Hoy');
    expect(etiquetaDia(DateTime.utc(2026, 12, 12, 9), ahora), 'Mañana');
    expect(etiquetaDia(DateTime.utc(2026, 12, 14, 10), ahora), 'lun 14');
  });

  test('sin hora es fin del día o medianoche', () {
    expect(tieneHora(DateTime.utc(2026, 12, 11, 23, 59)), isFalse);
    expect(tieneHora(DateTime.utc(2026, 12, 11)), isFalse);
    expect(tieneHora(DateTime.utc(2026, 12, 11, 17)), isTrue);
    expect(etiquetaHora(DateTime.utc(2026, 12, 11, 17, 5)), '17:05');
  });
}
