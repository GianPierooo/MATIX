import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/sueno/domain/horario_sueno.dart';
import 'package:matix/features/sueno/domain/recuperar_sueno.dart';
import 'package:matix/features/sueno/domain/registro_sueno.dart';

DateTime lima(int y, int mo, int d, int h, [int mi = 0]) =>
    DateTime.utc(y, mo, d, h, mi).add(const Duration(hours: 5));

void main() {
  final h = HorarioSueno({});

  // Martes 22 de diciembre de 2026: anoche (lunes 21) se acostó a la 1:30 y
  // se levantó a las 6:01, como Gian. Ese día tiene Flambo de 9 a 1 y de
  // 2 a 6.
  final malaNoche = NocheSueno(
    noche: DateTime.utc(2026, 12, 21),
    acostado: lima(2026, 12, 22, 1, 30),
    despertado: lima(2026, 12, 22, 6, 1),
  );
  final flambo = <Intervalo>[
    (inicio: lima(2026, 12, 22, 9), fin: lima(2026, 12, 22, 13)),
    (inicio: lima(2026, 12, 22, 14), fin: lima(2026, 12, 22, 18)),
  ];
  NocheSueno buena(int dia) => NocheSueno(
    noche: DateTime.utc(2026, 12, dia),
    acostado: lima(2026, 12, dia, 22),
    despertado: lima(2026, 12, dia + 1, 6),
  );

  group('lo que faltó dormir', () {
    test('anoche 4 h 31 min: faltaron 2 h 29 min', () {
      final d = deudaSueno([malaNoche, buena(20)], lima(2026, 12, 22, 10));
      expect(d.dormidoAnoche, const Duration(hours: 4, minutes: 31));
      expect(d.faltaAnoche, const Duration(hours: 2, minutes: 29));
      expect(d.faltaSemana, const Duration(hours: 2, minutes: 29));
      expect(d.nochesConDato, 2);
    });

    test('sin hora de dormir no se inventa: queda por completar', () {
      final sin = NocheSueno(
        noche: DateTime.utc(2026, 12, 21),
        despertado: lima(2026, 12, 22, 6),
      );
      final d = deudaSueno([sin], lima(2026, 12, 22, 10));
      expect(d.faltaAnoche, Duration.zero);
      expect(d.dormidoAnoche, isNull);
      expect(d.nochesConDato, 0);
      expect(d.anocheSinHoraDeDormir, same(sin));
    });
  });

  group('siesta en un hueco libre', () {
    test('con Flambo: corta, entre la oficina y el deep work', () {
      final s = sugerenciaSueno(
        horario: h,
        noches: [malaNoche],
        ocupadoHoy: flambo,
        ahora: lima(2026, 12, 22, 10),
      );
      expect(s!.tipo, TipoSugerencia.siesta);
      expect(s.siesta!.inicio, lima(2026, 12, 22, 13, 10));
      expect(s.siesta!.fin, lima(2026, 12, 22, 13, 40));
      expect(s.detalle, contains('te faltaron 2 h 29 min'));
      expect(s.detalle, contains('corta de 20 min'));
      expect(s.detalle, contains('no reemplaza la noche'));
    });

    test('faltó mucho y el día está libre: la de 1 h 30 min', () {
      final s = sugerenciaSueno(
        horario: h,
        noches: [malaNoche],
        ocupadoHoy: const [],
        ahora: lima(2026, 12, 22, 10),
      );
      // Ofrece las dos y él elige.
      expect(s!.siesta!.inicio, lima(2026, 12, 22, 12));
      expect(s.siesta!.fin, lima(2026, 12, 22, 12, 30));
      expect(s.siestaLarga!.inicio, lima(2026, 12, 22, 12));
      expect(s.siestaLarga!.fin, lima(2026, 12, 22, 13, 40));
      expect(s.detalle, contains('Larga: 1 h 30 min'));
      expect(s.detalle, contains('acaba con tiempo antes de la noche'));
    });

    test('Flambo de 9 a 1 y tarde libre: la larga acaba tarde y lo dice', () {
      final s = sugerenciaSueno(
        horario: h,
        noches: [malaNoche],
        ocupadoHoy: [flambo.first],
        ahora: lima(2026, 12, 22, 10),
      );
      expect(s!.siestaLarga!.inicio, lima(2026, 12, 22, 13, 10));
      expect(s.siestaLarga!.fin, lima(2026, 12, 22, 14, 50));
      expect(s.detalle, contains('puede costarte dormirte a las 10 pm'));
    });

    test('con Flambo de tarde no entra la larga: solo la corta', () {
      final s = sugerenciaSueno(
        horario: h,
        noches: [malaNoche],
        ocupadoHoy: flambo,
        ahora: lima(2026, 12, 22, 10),
      );
      expect(s!.siestaLarga, isNull);
    });

    test('siesta hecha: total del día aparte de la noche', () {
      final siesta = (
        inicio: lima(2026, 12, 22, 13, 10),
        fin: lima(2026, 12, 22, 13, 40),
      );
      final s = sugerenciaSueno(
        horario: h,
        noches: [malaNoche],
        ocupadoHoy: flambo,
        ahora: lima(2026, 12, 22, 16),
        siestaHoy: siesta,
      );
      expect(s!.tipo, TipoSugerencia.siestaHecha);
      expect(
        s.detalle,
        contains('4 h 31 min de noche + 20 min de siesta = 4 h 51 min'),
      );
      expect(s.detalle, contains('acuéstate a las 9:30 pm'));
      // La noche no cambia.
      expect(malaNoche.dormido, const Duration(hours: 4, minutes: 31));
    });

    test('poco faltó: siempre corta aunque haya sitio', () {
      final regular = NocheSueno(
        noche: DateTime.utc(2026, 12, 21),
        acostado: lima(2026, 12, 21, 23),
        despertado: lima(2026, 12, 22, 5),
      );
      final s = sugerenciaSueno(
        horario: h,
        noches: [regular],
        ocupadoHoy: const [],
        ahora: lima(2026, 12, 22, 10),
      );
      expect(s!.siesta!.fin.difference(s.siesta!.inicio).inMinutes, 30);
    });

    test('nunca acaba después de las 3 pm ni empieza antes de ahora', () {
      final s = huecoParaSiesta(
        dormir: kSiestaCorta,
        ocupado: const [],
        horario: h,
        ahora: lima(2026, 12, 22, 14, 20),
      );
      expect(s!.inicio, lima(2026, 12, 22, 14, 30));
      expect(s.fin, lima(2026, 12, 22, 15));
      expect(
        huecoParaSiesta(
          dormir: kSiestaCorta,
          ocupado: const [],
          horario: h,
          ahora: lima(2026, 12, 22, 14, 21),
        ),
        isNull,
      );
    });

    test('con hora de dormir temprano, acaba 6 h antes', () {
      final temprano = HorarioSueno.igual(
        const DiaSueno(dormir: 20 * 60, despertar: 4 * 60),
      );
      expect(
        finMaximoSiesta(temprano, DateTime.utc(2026, 12, 22)),
        lima(2026, 12, 22, 14),
      );
    });
  });

  group('sin hueco: acostarse antes', () {
    test('a las 4 pm ya no hay siesta: 30 min antes, a las 9:30 pm', () {
      final s = sugerenciaSueno(
        horario: h,
        noches: [malaNoche],
        ocupadoHoy: flambo,
        ahora: lima(2026, 12, 22, 16),
      );
      expect(s!.tipo, TipoSugerencia.acostarseAntes);
      expect(s.detalle, contains('a las 9:30 pm, 30 min antes'));
    });

    test('pasos moderados: falta de 20 min adelanta 30 como máximo', () {
      expect(
        acostarseAntesHoy(
          horario: h,
          falta: const Duration(minutes: 10),
          ahora: lima(2026, 12, 22, 16),
        ),
        lima(2026, 12, 22, 21, 45),
      );
      expect(
        acostarseAntesHoy(
          horario: h,
          falta: const Duration(hours: 3),
          ahora: lima(2026, 12, 22, 16),
        ),
        lima(2026, 12, 22, 21, 30),
      );
      // Ya pasó la hora sugerida: no dice nada.
      expect(
        acostarseAntesHoy(
          horario: h,
          falta: const Duration(hours: 1),
          ahora: lima(2026, 12, 22, 21, 40),
        ),
        isNull,
      );
    });
  });

  group('se calla', () {
    test('si durmió bien', () {
      expect(
        sugerenciaSueno(
          horario: h,
          noches: [buena(21)],
          ocupadoHoy: const [],
          ahora: lima(2026, 12, 22, 10),
        ),
        isNull,
      );
    });

    test('si tocó Hoy no', () {
      expect(
        sugerenciaSueno(
          horario: h,
          noches: [malaNoche],
          ocupadoHoy: const [],
          ahora: lima(2026, 12, 22, 10),
          hoyNo: true,
        ),
        isNull,
      );
    });
  });

  test('anoche sin hora de dormir: pide completarla antes de sugerir', () {
    final sin = NocheSueno(
      noche: DateTime.utc(2026, 12, 21),
      despertado: lima(2026, 12, 22, 6, 1),
    );
    final s = sugerenciaSueno(
      horario: h,
      noches: [sin],
      ocupadoHoy: const [],
      ahora: lima(2026, 12, 22, 10),
    );
    expect(s!.tipo, TipoSugerencia.completarNoche);
    expect(s.noche, same(sin));
    expect(s.detalle, contains('6:01 am'));
  });

  test('ya agendó la siesta: la muestra y no propone otra', () {
    final siesta = (
      inicio: lima(2026, 12, 22, 13, 10),
      fin: lima(2026, 12, 22, 13, 40),
    );
    final s = sugerenciaSueno(
      horario: h,
      noches: [malaNoche],
      ocupadoHoy: flambo,
      ahora: lima(2026, 12, 22, 11),
      siestaHoy: siesta,
    );
    expect(s!.tipo, TipoSugerencia.siestaAgendada);
    expect(s.detalle, contains('De 1:10 pm a 1:40 pm'));
  });

  group('mañana sale temprano', () {
    final flamboManana = (
      titulo: 'FLAMBO — Oficina',
      inicio: lima(2026, 12, 23, 9),
    );

    test('alarma de las 6 am: alcanza, no avisa', () {
      final s = sugerenciaSueno(
        horario: h,
        noches: [buena(21)],
        ocupadoHoy: const [],
        ahora: lima(2026, 12, 22, 19),
        primeroManana: flamboManana,
      );
      expect(s, isNull);
    });

    test('alarma de las 8 am: avisa la noche anterior, antes que lo demás', () {
      final ocho = HorarioSueno.igual(
        const DiaSueno(dormir: 23 * 60 + 30, despertar: 8 * 60),
      );
      final s = sugerenciaSueno(
        horario: ocho,
        noches: [malaNoche],
        ocupadoHoy: const [],
        ahora: lima(2026, 12, 22, 19),
        primeroManana: flamboManana,
        hoyNo: true,
      );
      expect(s!.tipo, TipoSugerencia.salidaTemprano);
      expect(s.detalle, contains('FLAMBO — Oficina a las 9 am'));
      expect(s.detalle, contains('suena a las 8 am: no alcanza'));
      expect(s.detalle, contains('antes de las 7 am'));
      // En la mañana todavía no.
      expect(
        sugerenciaSueno(
          horario: ocho,
          noches: const [],
          ocupadoHoy: const [],
          ahora: lima(2026, 12, 22, 10),
          primeroManana: flamboManana,
        ),
        isNull,
      );
    });

    test('lo de la tarde no es salir temprano', () {
      final ocho = HorarioSueno.igual(
        const DiaSueno(dormir: 23 * 60, despertar: 8 * 60),
      );
      expect(
        sugerenciaSueno(
          horario: ocho,
          noches: const [],
          ocupadoHoy: const [],
          ahora: lima(2026, 12, 22, 19),
          primeroManana: (
            titulo: 'FLAMBO — Deep work',
            inicio: lima(2026, 12, 23, 14),
          ),
        ),
        isNull,
      );
    });
  });
}
