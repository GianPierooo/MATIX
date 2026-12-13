import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/nutricion/domain/peso.dart';
import 'package:matix/features/nutricion/domain/registro.dart';
import 'package:matix/features/nutricion/presentation/peso_screen.dart';

void main() {
  // Lunes 14 dic 2026.
  final lunes = DateTime.utc(2026, 12, 14);
  RegistroPeso p(DateTime f) => RegistroPeso(fecha: f, kg: 70);

  group('toca pesarse', () {
    test('sin pesos: sí', () => expect(tocaPesarse(const [], lunes), isTrue));
    test('lunes sin pesarte hoy: sí', () {
      expect(
        tocaPesarse([p(lunes.subtract(const Duration(days: 2)))], lunes),
        isTrue,
      );
    });
    test('ya te pesaste hoy: no', () {
      expect(tocaPesarse([p(lunes)], lunes), isFalse);
    });
    test('miércoles, pesado hace 2 días: no; hace 7: sí', () {
      final mie = lunes.add(const Duration(days: 2));
      expect(tocaPesarse([p(lunes)], mie), isFalse);
      expect(
        tocaPesarse([p(mie.subtract(const Duration(days: 7)))], mie),
        isTrue,
      );
    });
  });

  group('proyección', () {
    test('sin meta invita a ponerla', () {
      expect(
        textoProyeccion(tendencia: 80, pesoMeta: null, ritmo: -0.5, hoy: lunes),
        contains('Pon tu peso meta'),
      );
    });
    test('a tu ritmo actual llegas', () {
      expect(
        textoProyeccion(tendencia: 80, pesoMeta: 78, ritmo: -0.5, hoy: lunes),
        'Meta 78,0 kg · a tu ritmo actual llegas hacia el 11 ene 2027.',
      );
    });
    test('al revés: lo dice sin drama', () {
      expect(
        textoProyeccion(tendencia: 80, pesoMeta: 78, ritmo: 0.3, hoy: lunes),
        contains('todavía no te acercas'),
      );
    });
  });
}
