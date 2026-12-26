import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/sueno/domain/horario_sueno.dart';
import 'package:matix/features/sueno/domain/registro_sueno.dart';

/// Instante real de una hora de pared de Lima (UTC-5).
DateTime lima(int y, int mo, int d, int h, [int mi = 0]) =>
    DateTime.utc(y, mo, d, h, mi).add(const Duration(hours: 5));

void main() {
  group('HorarioSueno.nocheDe', () {
    test('por defecto 22:00 a 6:00 cruza la medianoche y da 8 h', () {
      final h = HorarioSueno({});
      // 2026-12-14 es lunes.
      final n = h.nocheDe(DateTime.utc(2026, 12, 14));
      expect(n.inicio, lima(2026, 12, 14, 22));
      expect(n.fin, lima(2026, 12, 15, 6));
      expect(n.duracion, const Duration(hours: 8));
      expect(n.alarma, isTrue);
    });

    test('la hora de levantarse sale del día siguiente', () {
      final h = HorarioSueno({}).conDia(
        7, // domingo: me levanto 8:00
        const DiaSueno(dormir: 22 * 60, despertar: 8 * 60, alarma: false),
      );
      // Noche del sábado 19 al domingo 20.
      final sab = h.nocheDe(DateTime.utc(2026, 12, 19));
      expect(sab.fin, lima(2026, 12, 20, 8));
      expect(sab.alarma, isFalse);
      expect(sab.duracion, const Duration(hours: 10));
    });

    test('dormir de madrugada (0:30) empieza al día siguiente', () {
      final h = HorarioSueno.igual(
        const DiaSueno(dormir: 30, despertar: 7 * 60),
      );
      final n = h.nocheDe(DateTime.utc(2026, 12, 14));
      expect(n.inicio, lima(2026, 12, 15, 0, 30));
      expect(n.fin, lima(2026, 12, 15, 7));
      expect(n.duracion, const Duration(hours: 6, minutes: 30));
    });

    test('cruza fin de mes y de año', () {
      final h = HorarioSueno({});
      final n = h.nocheDe(DateTime.utc(2026, 12, 31));
      expect(n.inicio, lima(2026, 12, 31, 22));
      expect(n.fin, lima(2027, 1, 1, 6));
    });

    test('horario raro no da duración negativa', () {
      final h = HorarioSueno.igual(
        const DiaSueno(dormir: 5 * 60, despertar: 4 * 60),
      );
      expect(
        h.nocheDe(DateTime.utc(2026, 12, 14)).duracion.isNegative,
        isFalse,
      );
    });
  });

  group('enSueno y franjas', () {
    final h = HorarioSueno({});

    test('23:30 y 3:00 de Lima están en sueño; 6:00 y 21:59 no', () {
      expect(h.enSueno(lima(2026, 12, 14, 23, 30)), isTrue);
      expect(h.enSueno(lima(2026, 12, 15, 3)), isTrue);
      expect(h.enSueno(lima(2026, 12, 15, 6)), isFalse);
      expect(h.enSueno(lima(2026, 12, 14, 21, 59)), isFalse);
    });

    test('la madrugada pertenece a la noche de ayer', () {
      final f = h.franjaQueContiene(lima(2026, 12, 15, 2))!;
      expect(f.diaLima, DateTime.utc(2026, 12, 14));
    });

    test('no depende de la zona del teléfono: usa el instante real', () {
      // 3:00 am de Lima = 08:00 UTC.
      expect(h.enSueno(DateTime.utc(2026, 12, 15, 8)), isTrue);
    });
  });

  group('próximas alarmas y hora de dormir', () {
    test('de madrugada la próxima alarma es la de hoy a las 6', () {
      final h = HorarioSueno({});
      final a = h.proximasAlarmas(lima(2026, 12, 15, 2), n: 2);
      expect(a.first, lima(2026, 12, 15, 6));
      expect(a[1], lima(2026, 12, 16, 6));
    });

    test('salta las mañanas sin alarma', () {
      final h = HorarioSueno({}).conDia(
        2, // martes sin alarma
        const DiaSueno(dormir: 22 * 60, despertar: 6 * 60, alarma: false),
      );
      final a = h.proximasAlarmas(lima(2026, 12, 14, 12), n: 1);
      expect(a.first, lima(2026, 12, 16, 6));
    });

    test('pasadas las 22:00 la próxima hora de dormir es mañana', () {
      final h = HorarioSueno({});
      final n = h.proximaHoraDeDormir(lima(2026, 12, 14, 22, 5));
      expect(n.inicio, lima(2026, 12, 15, 22));
    });

    test('días con menos de 7 h', () {
      final h = HorarioSueno(
        {},
      ).conDia(3, const DiaSueno(dormir: 23 * 60 + 30, despertar: 6 * 60));
      // Miércoles a las 23:30 y jueves 6:00 → 6 h 30.
      expect(h.diasCortos(), [3]);
    });
  });

  group('rutina de la noche', () {
    test('avisos a -60 y -15; el de -15 lleva botón', () {
      final h = HorarioSueno({});
      final noche = h.nocheDe(DateTime.utc(2026, 12, 14));
      final r = rutinaNoche(noche, lima(2026, 12, 14, 12));
      expect(r.map((a) => a.cuando), [
        lima(2026, 12, 14, 21),
        lima(2026, 12, 14, 21, 45),
      ]);
      expect(r.last.conBoton, isTrue);
      expect(r.first.cuerpo, contains('10 pm'));
    });

    test('a las 21:30 solo queda el de -15', () {
      final h = HorarioSueno({});
      final noche = h.nocheDe(DateTime.utc(2026, 12, 14));
      expect(rutinaNoche(noche, lima(2026, 12, 14, 21, 30)).length, 1);
    });
  });

  group('registro, racha y consejo', () {
    final h = HorarioSueno({});

    NocheSueno n(int dia, int hAcostado, int mA, int hDesp, int mD) {
      final acostado = hAcostado >= 12
          ? lima(2026, 12, dia, hAcostado, mA)
          : lima(2026, 12, dia + 1, hAcostado, mA);
      return NocheSueno(
        noche: DateTime.utc(2026, 12, dia),
        acostado: acostado,
        despertado: lima(2026, 12, dia + 1, hDesp, mD),
      );
    }

    test('a qué noche pertenece cada botón', () {
      expect(
        nocheDeAcostarse(lima(2026, 12, 14, 22, 10)),
        DateTime.utc(2026, 12, 14),
      );
      expect(
        nocheDeAcostarse(lima(2026, 12, 15, 0, 40)),
        DateTime.utc(2026, 12, 14),
      );
      expect(
        nocheDeDespertar(lima(2026, 12, 15, 6, 2)),
        DateTime.utc(2026, 12, 14),
      );
    });

    test('cumplida: 7-8,5 h y acostado a tiempo', () {
      expect(nocheCumplida(n(14, 22, 0, 6, 0), h), isTrue);
      expect(nocheCumplida(n(14, 22, 20, 6, 0), h), isTrue);
      expect(nocheCumplida(n(14, 23, 0, 6, 30), h), isFalse); // tarde
      expect(nocheCumplida(n(14, 22, 0, 4, 30), h), isFalse); // 6,5 h
      expect(nocheCumplida(n(14, 21, 0, 7, 0), h), isFalse); // 10 h
    });

    test('racha cuenta hacia atrás y salta la noche aún sin cerrar', () {
      final noches = [
        n(10, 22, 0, 6, 0),
        n(11, 23, 30, 6, 0), // rompe
        n(12, 22, 0, 6, 0),
        n(13, 22, 0, 6, 0),
        // la del 14 todavía no se registra (son las 6:30 del 15)
      ];
      expect(racha(noches, h, lima(2026, 12, 15, 6, 30)), 2);
    });

    test('semana: 7 barras, la más vieja primero', () {
      final s = semana([n(14, 22, 0, 6, 0)], h, lima(2026, 12, 15, 9));
      expect(s.length, 7);
      expect(s.last.noche, DateTime.utc(2026, 12, 14));
      expect(s.last.horas, 8);
      expect(s.first.horas, isNull);
      expect(promedioHoras(s), 8);
    });

    test('consejo: le faltaron 20 min → adelantar 30 (redondeo a 15)', () {
      final c = consejoDeHoy(
        [n(14, 22, 0, 4, 40)], // 6 h 40
        h,
        lima(2026, 12, 15, 9),
      );
      expect(
        c,
        'Anoche dormiste 6 h 40 min, hoy intenta acostarte a las '
        '9:30 pm.',
      );
    });

    test('consejo cuando cumplió', () {
      final c = consejoDeHoy([n(14, 22, 0, 6, 0)], h, lima(2026, 12, 15, 9));
      expect(c, contains('Bien ahí'));
    });

    test('fila ida y vuelta', () {
      final x = n(14, 22, 0, 6, 0).copyWith(pospuso: 1);
      final y = NocheSueno.desdeFila(x.aFila());
      expect(y.noche, x.noche);
      expect(y.acostado, x.acostado);
      expect(y.despertado, x.despertado);
      expect(y.pospuso, 1);
    });
  });

  test('formatos', () {
    expect(horaAmPm(22 * 60), '10 pm');
    expect(horaAmPm(21 * 60 + 45), '9:45 pm');
    expect(horaAmPm(0), '12 am');
    expect(duracionTexto(const Duration(hours: 6, minutes: 40)), '6 h 40 min');
    expect(minutoDesdeHHMM('06:30:00'), 390);
    final h = HorarioSueno({});
    expect(HorarioSueno.desdeFilas(h.aFilas()).dias, h.dias);
  });
}
