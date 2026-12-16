import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/sueno/domain/estimar_dormido.dart';
import 'package:matix/features/sueno/domain/registro_sueno.dart';

void main() {
  // 22:40 de Lima = 03:40 UTC.
  final acostado = DateTime.utc(2026, 12, 17, 3, 40);
  final despertado = DateTime.utc(2026, 12, 17, 11, 0);
  UsoTelefono uso(int h, int m, int h2, int m2) => (
    inicio: DateTime.utc(2026, 12, 17, h, m),
    fin: DateTime.utc(2026, 12, 17, h2, m2),
  );

  test('siguió con el teléfono: se durmió 10 min después de soltarlo', () {
    final r = estimarDormido(
      acostado: acostado,
      despertado: despertado,
      usos: [uso(3, 35, 3, 50), uso(3, 55, 4, 12)],
    );
    // Soltó 4:12, +10 = 4:22, redondeado a 4:20.
    expect(r, DateTime.utc(2026, 12, 17, 4, 20));
    expect(soltoElTelefono(r!), DateTime.utc(2026, 12, 17, 4, 10));
  });

  test('el vistazo de madrugada tras un hueco largo no cuenta', () {
    final r = estimarDormido(
      acostado: acostado,
      despertado: despertado,
      usos: [uso(3, 40, 4, 5), uso(7, 0, 7, 3)],
    );
    expect(r, DateTime.utc(2026, 12, 17, 4, 15));
  });

  test('sin usar el teléfono después de acostarse no propone nada', () {
    expect(
      estimarDormido(
        acostado: acostado,
        despertado: despertado,
        usos: [uso(3, 0, 3, 30)],
      ),
      isNull,
    );
  });

  test('un ratito (menos de 15 min en total) no vale la pena preguntar', () {
    expect(
      estimarDormido(
        acostado: acostado,
        despertado: despertado,
        usos: [uso(3, 40, 3, 42)],
      ),
      isNull,
    );
  });

  test('con el teléfono hasta la mañana no adivina', () {
    expect(
      estimarDormido(
        acostado: acostado,
        despertado: despertado,
        usos: [uso(3, 40, 10, 30)],
      ),
      isNull,
    );
  });

  test('una hora a mano cae en la noche o en la madrugada siguiente', () {
    final noche = DateTime.utc(2026, 12, 16);
    // 11:20 pm de Lima del 16 = 04:20 UTC del 17.
    expect(
      instanteDeNoche(noche, 23 * 60 + 20),
      DateTime.utc(2026, 12, 17, 4, 20),
    );
    // 12:30 am de Lima del 17 = 05:30 UTC del 17.
    expect(instanteDeNoche(noche, 30), DateTime.utc(2026, 12, 17, 5, 30));
  });

  group('NocheSueno.dormido', () {
    final base = NocheSueno(
      noche: DateTime.utc(2026, 12, 16),
      acostado: acostado,
      despertado: despertado,
    );

    test('sin confirmar cuentan las horas en cama', () {
      final n = base.copyWith(dormidoEn: DateTime.utc(2026, 12, 17, 4, 20));
      expect(n.dormidoPorConfirmar, isTrue);
      expect(n.dormido, const Duration(hours: 7, minutes: 20));
    });

    test('confirmada cuenta desde que se durmió', () {
      final n = base.copyWith(
        dormidoEn: DateTime.utc(2026, 12, 17, 4, 20),
        dormidoConfirmado: true,
      );
      expect(n.dormido, const Duration(hours: 6, minutes: 40));
      expect(n.enCama, const Duration(hours: 7, minutes: 20));
    });

    test('una hora fuera de la noche no se usa', () {
      final n = base.copyWith(
        dormidoEn: DateTime.utc(2026, 12, 17, 2, 0),
        dormidoConfirmado: true,
      );
      expect(n.dormido, const Duration(hours: 7, minutes: 20));
    });

    test('volver a acostarse borra la hora estimada', () {
      final n = base
          .copyWith(dormidoEn: DateTime.utc(2026, 12, 17, 4, 20))
          .copyWith(
            acostado: DateTime.utc(2026, 12, 17, 4, 30),
            borrarDormido: true,
          );
      expect(n.dormidoEn, isNull);
      expect(n.dormidoConfirmado, isFalse);
    });

    test('ida y vuelta por la fila', () {
      final n = base.copyWith(
        dormidoEn: DateTime.utc(2026, 12, 17, 4, 20),
        dormidoConfirmado: true,
      );
      final f = n.aFila();
      expect(f['dormido_confirmado'], isTrue);
      final otra = NocheSueno.desdeFila({...f, 'id': 'x'});
      expect(otra.dormidoEn, n.dormidoEn);
      expect(otra.dormidoConfirmado, isTrue);
    });
  });
}
