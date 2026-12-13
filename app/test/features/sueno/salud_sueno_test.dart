import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/sueno/domain/registro_sueno.dart';
import 'package:matix/features/sueno/domain/salud_sueno.dart';

/// Instante UTC de una hora de pared en Lima (UTC-5).
DateTime lima(int a, int m, int d, int h, [int min = 0]) =>
    DateTime.utc(a, m, d, h + 5, min);

void main() {
  final n12 = DateTime.utc(2026, 12, 12);
  final n11 = DateTime.utc(2026, 12, 11);

  group('nochesDeSalud', () {
    test('una sesión de 22:30 a 6:10 es la noche del día en que empezó', () {
      final r = nochesDeSalud([
        SesionSalud(lima(2026, 12, 12, 22, 30), lima(2026, 12, 13, 6, 10)),
      ]);
      expect(r.keys, [n12]);
    });

    test('si empezó de madrugada cuenta como la noche de ayer', () {
      final r = nochesDeSalud([
        SesionSalud(lima(2026, 12, 13, 1, 15), lima(2026, 12, 13, 7)),
      ]);
      expect(r.keys, [n12]);
    });

    test('junta dos tramos de la misma noche', () {
      final r = nochesDeSalud([
        SesionSalud(lima(2026, 12, 12, 22), lima(2026, 12, 13, 2)),
        SesionSalud(lima(2026, 12, 13, 2, 30), lima(2026, 12, 13, 6)),
      ]);
      expect(r[n12]!.inicio, lima(2026, 12, 12, 22));
      expect(r[n12]!.fin, lima(2026, 12, 13, 6));
    });

    test('descarta siestas y datos raros', () {
      final r = nochesDeSalud([
        SesionSalud(lima(2026, 12, 12, 15), lima(2026, 12, 12, 16)),
        SesionSalud(lima(2026, 12, 10, 20), lima(2026, 12, 11, 18)),
        SesionSalud(lima(2026, 12, 9, 23), lima(2026, 12, 9, 22)),
      ]);
      expect(r, isEmpty);
    });
  });

  group('importarDeSalud', () {
    final s12 = SesionSalud(lima(2026, 12, 12, 22, 30), lima(2026, 12, 13, 6));

    test('crea la noche si no hay registro', () {
      final r = importarDeSalud([s12], const []);
      expect(r, hasLength(1));
      expect(r.single.noche, n12);
      expect(r.single.fuente, FuenteSueno.salud);
      expect(r.single.dormido, const Duration(hours: 7, minutes: 30));
    });

    test('los toques completos mandan', () {
      final boton = NocheSueno(
        noche: n12,
        acostado: lima(2026, 12, 12, 22),
        despertado: lima(2026, 12, 13, 6),
      );
      expect(importarDeSalud([s12], [boton]), isEmpty);
    });

    test('completa lo que falta en una noche de botón', () {
      final soloDesperto = NocheSueno(
        noche: n12,
        despertado: lima(2026, 12, 13, 5, 50),
      );
      final r = importarDeSalud([s12], [soloDesperto]).single;
      expect(r.acostado, lima(2026, 12, 12, 22, 30));
      expect(r.despertado, lima(2026, 12, 13, 5, 50));
      expect(r.fuente, FuenteSueno.boton);
    });

    test('no toca una noche corregida a mano', () {
      final manual = NocheSueno(noche: n12, fuente: FuenteSueno.manual);
      expect(importarDeSalud([s12], [manual]), isEmpty);
    });

    test('actualiza una noche de Salud solo si cambió', () {
      final igual = NocheSueno(
        id: 'x',
        noche: n12,
        acostado: s12.inicio,
        despertado: s12.fin,
        fuente: FuenteSueno.salud,
      );
      expect(importarDeSalud([s12], [igual]), isEmpty);
      final vieja = NocheSueno(
        id: 'x',
        noche: n12,
        acostado: lima(2026, 12, 12, 23),
        despertado: lima(2026, 12, 13, 5),
        fuente: FuenteSueno.salud,
      );
      final r = importarDeSalud([s12], [vieja]).single;
      expect(r.id, 'x');
      expect(r.acostado, s12.inicio);
    });

    test('cada noche va a su día', () {
      final r = importarDeSalud([
        s12,
        SesionSalud(lima(2026, 12, 11, 22), lima(2026, 12, 12, 6)),
      ], const []);
      expect(r.map((n) => n.noche).toSet(), {n11, n12});
    });
  });
}
