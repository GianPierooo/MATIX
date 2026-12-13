import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/sueno/application/acciones_sueno.dart'
    show franjasSilencio;
import 'package:matix/features/sueno/domain/avisos_sueno.dart';
import 'package:matix/features/sueno/domain/horario_sueno.dart';
import 'package:matix/features/sueno/domain/registro_sueno.dart';

DateTime lima(int y, int mo, int d, int h, [int mi = 0]) =>
    DateTime.utc(y, mo, d, h, mi).add(const Duration(hours: 5));

void main() {
  final h = HorarioSueno({});

  group('avisos para Hoy', () {
    test('a las 20:59 todavía nada; a las 21:00 "Hora de dormir"', () {
      expect(
        avisosSueno(horario: h, noches: [], ahora: lima(2026, 12, 14, 20, 59)),
        isEmpty,
      );
      final a = avisosSueno(
        horario: h,
        noches: [],
        ahora: lima(2026, 12, 14, 21),
      );
      expect(a.single.accion, AccionSueno.meVoyADormir);
      expect(a.single.detalle, contains('10 pm'));
    });

    test('pasada la medianoche sigue (noche de ayer) y con más prioridad', () {
      final a = avisosSueno(
        horario: h,
        noches: [],
        ahora: lima(2026, 12, 15, 0, 30),
      );
      expect(a.single.id, 'sueno-dormir-2026-12-14');
      expect(a.single.prioridad, greaterThan(60));
    });

    test('si ya tocó "Me voy a dormir" no aparece', () {
      final a = avisosSueno(
        horario: h,
        noches: [
          NocheSueno(
            noche: DateTime.utc(2026, 12, 14),
            acostado: lima(2026, 12, 14, 21, 50),
          ),
        ],
        ahora: lima(2026, 12, 14, 22, 10),
      );
      expect(a, isEmpty);
    });

    test('de mañana tras la alarma: "Ya estoy despierto" hasta 3 h', () {
      final a = avisosSueno(
        horario: h,
        noches: [],
        ahora: lima(2026, 12, 15, 6, 10),
      );
      expect(a.single.accion, AccionSueno.yaEstoyDespierto);
      expect(
        avisosSueno(horario: h, noches: [], ahora: lima(2026, 12, 15, 9, 1)),
        isEmpty,
      );
    });

    test('sin alarma esa mañana no pide confirmar', () {
      final sinAlarma = h.conDia(
        2,
        const DiaSueno(dormir: 22 * 60, despertar: 6 * 60, alarma: false),
      );
      expect(
        avisosSueno(
          horario: sinAlarma,
          noches: [],
          ahora: lima(2026, 12, 15, 6, 10),
        ),
        isEmpty,
      );
    });
  });

  test('franjas de silencio: 8 noches desde la que está en curso', () {
    final f = franjasSilencio(h, lima(2026, 12, 15, 2));
    expect(f.length, 8);
    expect(f.first.inicio, lima(2026, 12, 14, 22));
    expect(f.first.fin, lima(2026, 12, 15, 6));
    expect(f[1].inicio, lima(2026, 12, 15, 22));
  });

  group('meta semanal', () {
    NocheSueno buena(int dia) => NocheSueno(
      noche: DateTime.utc(2026, 12, dia),
      acostado: lima(2026, 12, dia, 22),
      despertado: lima(2026, 12, dia + 1, 6),
    );

    test('miércoles a las 9 am con lun y mar cumplidas', () {
      // Semana del lunes 14: terminaron las noches del 14 y 15.
      final p = progresoMetaSueno(
        [buena(14), buena(15)],
        h,
        lima(2026, 12, 16, 9),
      );
      expect(p.transcurridas, 2);
      expect(p.cumplidas, 2);
      expect(p.racha, 2);
      expect(p.atrasada, isFalse);
      expect(p.enRiesgo, isFalse);
    });

    test('en riesgo cuando ya no llega a 5 de 7', () {
      // Domingo 20 a las 9: terminaron 6 noches, solo 1 cumplida.
      final p = progresoMetaSueno([buena(14)], h, lima(2026, 12, 20, 9));
      expect(p.transcurridas, 6);
      expect(p.enRiesgo, isTrue);
    });

    test('título con el horario de hoy', () {
      expect(
        tituloMetaSueno(h, lima(2026, 12, 14, 12)),
        'Dormir 7-8 h, de 10 pm a 6 am',
      );
    });

    test('lunes de la semana', () {
      expect(lunesDe(DateTime.utc(2026, 12, 20)), DateTime.utc(2026, 12, 14));
    });
  });
}
