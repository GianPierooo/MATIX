import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/rituales/data/rituales_repository.dart';

/// Tests de la config de rituales (tabla `config_rituales` en Supabase): la
/// lectura de una fila y las columnas que se cambian. Sin red.
void main() {
  test('ritualDeFila lee la config', () {
    final b = ritualDeFila({
      'ritual': 'briefing',
      'activo': true,
      'hora': 8,
      'minuto': 0,
      'dia_semana': null,
    });
    expect(b.activo, isTrue);
    expect(b.hora, 8);
    expect(b.minuto, 0);
    expect(b.diaSemana, isNull);

    final r = ritualDeFila({
      'ritual': 'repaso',
      'activo': false,
      'hora': 20,
      'minuto': 30,
      'dia_semana': 7,
    });
    expect(r.activo, isFalse);
    expect(r.hora, 20);
    expect(r.minuto, 30);
    expect(r.diaSemana, 7);
  });

  test('ritualDeFila tolera columnas faltantes', () {
    final c = ritualDeFila({'ritual': 'cierre'});
    expect(c.activo, isTrue);
    expect(c.hora, 0);
    expect(c.diaSemana, isNull);
  });

  test('cambiosRitual manda dia_semana solo si viene', () {
    expect(cambiosRitual(activo: true, hora: 21, minuto: 15), {
      'activo': true,
      'hora': 21,
      'minuto': 15,
    });
    expect(
      cambiosRitual(activo: false, hora: 20, minuto: 0, diaSemana: 7),
      {'activo': false, 'hora': 20, 'minuto': 0, 'dia_semana': 7},
    );
  });
}
