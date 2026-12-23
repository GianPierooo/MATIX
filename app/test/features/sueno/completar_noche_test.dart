import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/sueno/domain/avisos_sueno.dart';
import 'package:matix/features/sueno/domain/completar_noche.dart';
import 'package:matix/features/sueno/domain/horario_sueno.dart';
import 'package:matix/features/sueno/domain/registro_sueno.dart';

DateTime lima(int y, int mo, int d, int h, [int mi = 0]) =>
    DateTime.utc(y, mo, d, h, mi).add(const Duration(hours: 5));

/// Solo la hora de levantarse (tocó "Ya estoy despierto" sin "Me voy a
/// dormir"), como las noches de Gian en producción.
NocheSueno soloDespierto(int dia, int hora, [int mi = 0]) => NocheSueno(
  noche: DateTime.utc(2026, 12, dia),
  despertado: lima(2026, 12, dia + 1, hora, mi),
);

void main() {
  final h = HorarioSueno({});

  group('estadoNoche separa horas y hora de acostarse', () {
    test('7 h 20 min acostándose 1 h 10 min tarde: dormiste bien', () {
      final n = NocheSueno(
        noche: DateTime.utc(2026, 12, 14),
        acostado: lima(2026, 12, 14, 23, 10),
        despertado: lima(2026, 12, 15, 6, 30),
      );
      expect(nocheCumplida(n, h), isFalse);
      expect(estadoNoche(n, h), 'dormiste bien, te acostaste 1 h 10 min tarde');
    });

    test('a su hora y 8 h: meta cumplida', () {
      final n = NocheSueno(
        noche: DateTime.utc(2026, 12, 14),
        acostado: lima(2026, 12, 14, 22),
        despertado: lima(2026, 12, 15, 6),
      );
      expect(estadoNoche(n, h), 'meta cumplida');
    });

    test('poco sueño y tarde: dice las dos cosas', () {
      final n = NocheSueno(
        noche: DateTime.utc(2026, 12, 14),
        acostado: lima(2026, 12, 15, 0, 30),
        despertado: lima(2026, 12, 15, 6),
      );
      expect(
        estadoNoche(n, h),
        'te faltó sueño, te acostaste 2 h 30 min tarde',
      );
    });

    test('poco sueño a su hora: solo eso', () {
      final n = NocheSueno(
        noche: DateTime.utc(2026, 12, 14),
        acostado: lima(2026, 12, 14, 22),
        despertado: lima(2026, 12, 15, 4),
      );
      expect(estadoNoche(n, h), 'te faltó sueño');
    });
  });

  group('noches sin hora de dormir', () {
    test('las que tienen levantarse y no dormir, la más nueva primero', () {
      final l = nochesSinHoraDeDormir([
        soloDespierto(14, 6),
        NocheSueno(
          noche: DateTime.utc(2026, 12, 15),
          acostado: lima(2026, 12, 15, 22),
          despertado: lima(2026, 12, 16, 6),
        ),
        soloDespierto(16, 6),
        NocheSueno(
          noche: DateTime.utc(2026, 12, 17),
          acostado: lima(2026, 12, 17, 22),
        ),
      ]);
      expect(l.map((n) => n.noche.day), [16, 14]);
    });

    test('las que dijo que no recuerda ya no se piden', () {
      final l = nochesSinHoraDeDormir(
        [soloDespierto(14, 6), soloDespierto(16, 6)],
        omitidas: {'2026-12-16'},
      );
      expect(l.single.noche.day, 14);
    });
  });

  group('opciones de un toque', () {
    test('su horario y lo de costumbre (madrugada va después de las 11)', () {
      NocheSueno con(int dia, int hora, int mi) => NocheSueno(
        noche: DateTime.utc(2026, 12, dia),
        acostado: hora < 12
            ? lima(2026, 12, dia + 1, hora, mi)
            : lima(2026, 12, dia, hora, mi),
        despertado: lima(2026, 12, dia + 1, 7),
      );
      final n = soloDespierto(14, 6, 5);
      final o = opcionesHoraDormir(
        noche: n,
        horario: h,
        noches: [n, con(10, 23, 30), con(11, 0, 30), con(12, 23, 50)],
        // A 5 min de su horario: no se repite.
        porTelefono: lima(2026, 12, 14, 22, 5),
      );
      expect(o.map((x) => x.origen), ['tu horario', 'lo de costumbre']);
      expect(o[0].en, lima(2026, 12, 14, 22));
      expect(o[1].en, lima(2026, 12, 14, 23, 50));
    });

    test('con pocas noches no hay costumbre; el teléfono sí entra', () {
      final n = soloDespierto(14, 7);
      final o = opcionesHoraDormir(
        noche: n,
        horario: h,
        noches: [n],
        porTelefono: lima(2026, 12, 15, 0, 40),
      );
      expect(o.map((x) => x.origen), ['tu horario', 'por tu teléfono']);
    });

    test('nada después de levantarse ni de hace más de 16 h', () {
      final n = soloDespierto(14, 6);
      expect(horaDormirValida(n, lima(2026, 12, 15, 5, 30)), isFalse);
      expect(horaDormirValida(n, lima(2026, 12, 14, 13)), isFalse);
      expect(horaDormirValida(n, lima(2026, 12, 14, 23)), isTrue);
      // Se levantó a las 10 pm (noche rara): su horario no cabe.
      final rara = NocheSueno(
        noche: DateTime.utc(2026, 12, 14),
        despertado: lima(2026, 12, 14, 22, 30),
      );
      expect(
        opcionesHoraDormir(noche: rara, horario: h, noches: [rara]),
        isEmpty,
      );
    });
  });

  group('hora de dormir por el teléfono sin hora de acostarse', () {
    test('el último uso antes del hueco más largo, +10 min', () {
      final t = estimarDormidoSinAcostarse(
        despertado: lima(2026, 12, 15, 6, 30),
        usos: [
          (inicio: lima(2026, 12, 14, 21), fin: lima(2026, 12, 14, 21, 30)),
          (
            inicio: lima(2026, 12, 14, 23, 40),
            fin: lima(2026, 12, 14, 23, 52),
          ),
        ],
      );
      expect(t, lima(2026, 12, 15, 0, 5));
    });

    test('sin un hueco de 3 h o sin usos: no adivina', () {
      expect(
        estimarDormidoSinAcostarse(
          despertado: lima(2026, 12, 15, 6),
          usos: const [],
        ),
        isNull,
      );
      expect(
        estimarDormidoSinAcostarse(
          despertado: lima(2026, 12, 15, 6),
          usos: [
            for (var i = 0; i < 8; i++)
              (
                inicio: lima(2026, 12, 14, 23).add(Duration(hours: i)),
                fin: lima(2026, 12, 14, 23, 10).add(Duration(hours: i)),
              ),
          ],
        ),
        isNull,
      );
    });
  });

  group('aviso de Hoy en la mañana', () {
    test('se levantó sin hora de dormir: pide completarla', () {
      final a = avisosSueno(
        horario: h,
        noches: [soloDespierto(14, 6, 5)],
        ahora: lima(2026, 12, 15, 7),
      );
      final c = a.where((x) => x.accion == AccionSueno.completarNoche);
      expect(c.single.id, 'sueno-completar-2026-12-14');
      expect(c.single.detalle, contains('6:05 am'));
      expect(c.single.textoAccion, 'Completar');
      // Ya confirmó que despertó: no vuelve "Ya estoy despierto".
      expect(a.any((x) => x.accion == AccionSueno.yaEstoyDespierto), isFalse);
    });

    test('ya completa o 14 h después: no aparece', () {
      final completa = NocheSueno(
        noche: DateTime.utc(2026, 12, 14),
        acostado: lima(2026, 12, 14, 22),
        despertado: lima(2026, 12, 15, 6),
      );
      bool pide(List<NocheSueno> l, DateTime ahora) => avisosSueno(
        horario: h,
        noches: l,
        ahora: ahora,
      ).any((x) => x.accion == AccionSueno.completarNoche);
      expect(pide([completa], lima(2026, 12, 15, 7)), isFalse);
      expect(pide([soloDespierto(14, 6)], lima(2026, 12, 15, 20, 30)), isFalse);
    });
  });
}
