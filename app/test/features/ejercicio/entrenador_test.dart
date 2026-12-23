import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/ejercicio/domain/combos.dart';
import 'package:matix/features/ejercicio/domain/entrenador.dart';
import 'package:matix/features/ejercicio/domain/entreno_vivo.dart';
import 'package:matix/features/ejercicio/domain/rutina.dart';
import 'package:matix/features/ejercicio/domain/sesion.dart';

DateTime d(int y, int m, int day, [int h = 0]) => DateTime.utc(y, m, day, h);

// 14-dic-2026 es lunes.
final lunes = d(2026, 12, 14);

SerieRegistrada s(
  int reps, {
  int serie = 1,
  int? rir,
  String ej = 'Dominada',
  String? prog,
  double? kg,
}) => SerieRegistrada(
  ejercicio: ej,
  serie: serie,
  reps: reps,
  rir: rir,
  progresion: prog,
  lastreKg: kg,
);

void main() {
  const dom = EjercicioRutina(
    nombre: 'Dominada',
    series: 3,
    repsMin: 6,
    repsMax: 10,
  );

  group('meta de hoy (doble progresión)', () {
    test('primera vez: el mínimo del rango', () {
      final m = metaDeHoy(dom, const [], 1);
      expect(m.valor, 6);
      expect(m.texto, 'Hoy: 6 (primera vez)');
    });

    test('la vez pasada + 1 en esa misma serie', () {
      final m = metaDeHoy(dom, [s(8), s(7, serie: 2), s(6, serie: 3)], 2);
      expect(m.valor, 8);
      expect(m.antes, 7);
      expect(m.texto, 'Hoy: 8 (la vez pasada 7)');
    });

    test('no pasa el techo del rango', () {
      expect(metaDeHoy(dom, [s(10)], 1).valor, 10);
    });

    test('al fallo y bajo el mínimo: repite', () {
      expect(metaDeHoy(dom, [s(5, rir: 0)], 1).valor, 5);
    });

    test('isométricos: +5 s', () {
      const pl = EjercicioRutina(
        nombre: 'L-sit',
        tipo: TipoEjercicio.tiempo,
        segundos: 20,
      );
      final m = metaDeHoy(pl, const [
        SerieRegistrada(ejercicio: 'L-sit', segundos: 15),
      ], 1);
      expect(m.valor, 20);
      expect(m.texto, 'Hoy: 20 s (la vez pasada 15 s)');
    });
  });

  group('consejo para la próxima', () {
    test('todas al techo con progresión: subir de nivel', () {
      const e = EjercicioRutina(
        nombre: 'Flexión',
        series: 2,
        repsMin: 8,
        repsMax: 12,
        progresion: 'flexion',
      );
      expect(
        consejoProximaVez(e, [s(12), s(12, serie: 2)]),
        contains('siguiente nivel'),
      );
    });
    test('con lastre: +2.5 kg', () {
      const e = EjercicioRutina(
        nombre: 'Dominada',
        series: 2,
        repsMin: 3,
        repsMax: 5,
        lastre: true,
      );
      expect(consejoProximaVez(e, [s(5), s(5, serie: 2)]), contains('2.5 kg'));
    });
    test('te sobraban en todas', () {
      expect(
        consejoProximaVez(dom, [s(8, rir: 3), s(8, serie: 2, rir: 4)]),
        contains('2 más'),
      );
    });
    test('al fallo y corto', () {
      expect(
        consejoProximaVez(dom, [s(5, rir: 0), s(4, serie: 2, rir: 0)]),
        contains('baja un nivel'),
      );
    });
    test('normal: nada que decir', () {
      expect(consejoProximaVez(dom, [s(8, rir: 1)]), isNull);
    });
  });

  test('marcar esfuerzo cambia solo la última serie', () {
    final v = EntrenoVivo(
      titulo: 'T',
      ejercicios: const [dom],
      inicio: lunes,
    ).registrar(lunes, reps: 8).marcarEsfuerzo(0);
    expect(v.registros.single.rir, 0);
    expect(v.registros.single.reps, 8);
    expect(v.registros.single.toFila('x')['rir'], 0);
  });

  group('estancamiento y semana suave', () {
    Sesion ses(DateTime dia, int reps) => Sesion(dia: dia, series: [s(reps)]);

    test('3 sesiones sin superar lo mejor de antes', () {
      final xs = [
        ses(lunes, 8),
        ses(lunes.add(const Duration(days: 2)), 9),
        ses(lunes.add(const Duration(days: 4)), 9),
        ses(lunes.add(const Duration(days: 7)), 8),
        ses(lunes.add(const Duration(days: 9)), 9),
      ];
      expect(estancados(xs), ['Dominada']);
      expect(estancados(xs.sublist(0, 4)), isEmpty);
    });

    test('el lastre cuenta como mejora', () {
      final xs = [
        ses(lunes, 9),
        Sesion(dia: lunes.add(const Duration(days: 2)), series: [s(5, kg: 5)]),
        ses(lunes.add(const Duration(days: 4)), 9),
        ses(lunes.add(const Duration(days: 6)), 9),
      ];
      expect(estancados(xs), isEmpty);
    });

    test('6 semanas seguidas sugiere semana suave; si ya está, no', () {
      final dias = <DateTime>{};
      for (var w = 1; w <= 6; w++) {
        final l = lunes.subtract(Duration(days: 7 * w));
        dias
          ..add(l)
          ..add(l.add(const Duration(days: 2)));
      }
      final hoy = lunes.add(const Duration(days: 1, hours: 9));
      expect(semanasSeguidasEntrenando(dias, hoy), 6);
      expect(
        sugerirDescarga(dias: dias, sesiones: const [], hoyLima: hoy),
        isNotNull,
      );
      expect(
        sugerirDescarga(
          dias: dias,
          sesiones: const [],
          hoyLima: hoy,
          semanaSuave: lunes,
        ),
        isNull,
      );
      expect(enSemanaSuave(lunes, hoy), isTrue);
      expect(
        sugerirDescarga(
          dias: dias.skip(4).toSet(),
          sesiones: const [],
          hoyLima: hoy,
        ),
        isNull,
      );
    });

    test('versión suave y versión corta', () {
      final xs = [
        dom,
        dom.copyWith(nombre: 'B', series: 1),
        dom.copyWith(nombre: 'C'),
        dom.copyWith(nombre: 'D'),
      ];
      expect(versionSuave(xs).map((e) => e.series), [2, 1, 2, 2]);
      final c = versionCorta(xs);
      expect(c.length, 3);
      expect(c.map((e) => e.series), [2, 1, 2]);
      expect(c.first.descansoSeg, 60);
    });
  });

  group('listo para entrenar', () {
    test('según las horas dormidas', () {
      expect(
        listoParaEntrenar(const Duration(hours: 5, minutes: 30))!.disposicion,
        Disposicion.ligera,
      );
      expect(
        listoParaEntrenar(const Duration(hours: 6, minutes: 30))!.disposicion,
        Disposicion.normal,
      );
      expect(
        listoParaEntrenar(const Duration(hours: 7, minutes: 30))!.texto,
        contains('Dormiste 7 h 30 min.'),
      );
      expect(listoParaEntrenar(null), isNull);
    });

    test('toma la noche de anoche, no una vieja', () {
      final hoy = lunes.add(const Duration(hours: 8));
      final noches = [
        (
          noche: lunes.subtract(const Duration(days: 1)),
          dormido: const Duration(hours: 7) as Duration?,
        ),
        (
          noche: lunes.subtract(const Duration(days: 5)),
          dormido: const Duration(hours: 4) as Duration?,
        ),
      ];
      expect(suenoDeAnoche(noches, hoy), const Duration(hours: 7));
      expect(suenoDeAnoche(noches.sublist(1), hoy), isNull);
    });
  });

  test('series por músculo: principal 1, secundario 0,5, solo esta semana', () {
    final xs = [
      Sesion(
        dia: lunes,
        series: [
          s(8, prog: 'dominada'),
          s(8, serie: 2, prog: 'dominada'),
          s(10, ej: 'Sentadilla búlgara'),
        ],
      ),
      Sesion(
        dia: lunes.subtract(const Duration(days: 1)),
        series: [s(8, prog: 'dominada')],
      ),
    ];
    final m = seriesPorMusculo(xs, lunes.add(const Duration(days: 3)));
    expect(m[Musculo.espalda], 2);
    expect(m[Musculo.brazos], 1);
    expect(m[Musculo.piernas], 1);
    expect(m[Musculo.pecho], 0);
  });

  test('calentamiento y técnica', () {
    expect(
      calentamientoPara(Enfoque.tiron),
      contains('Dominadas escapulares: 8'),
    );
    expect(calentamientoPara(Enfoque.piernas).first, contains('tobillos'));
    expect(tecnicaDe('dominada'), contains('Escápulas'));
    expect(tecnicaDe(null), isNull);
  });

  group('combos de box', () {
    test('texto en pantalla, hablado y nombres', () {
      const c = Combo([1, 2, 'esquiva', 2]);
      expect(c.numeros, '1-2 esquiva-2');
      expect(c.hablado, 'uno, dos, esquiva, dos');
      expect(c.nombres, 'jab, cruzado, esquiva, cruzado');
      expect(c.golpesTotales, 3);
    });

    test('velocidad da combos cortos y potencia de 1 o 2 golpes', () {
      final rnd = Random(7);
      for (var i = 0; i < 40; i++) {
        expect(
          generarCombo(
            TipoRound.velocidad,
            NivelCombos.avanzado,
            rnd,
          ).golpesTotales,
          lessThanOrEqualTo(3),
        );
        expect(
          generarCombo(
            TipoRound.potencia,
            NivelCombos.intermedio,
            rnd,
          ).partes.length,
          lessThanOrEqualTo(2),
        );
      }
    });

    test('básico no trae defensas', () {
      final rnd = Random(1);
      for (var i = 0; i < 30; i++) {
        expect(
          generarCombo(
            TipoRound.tecnica,
            NivelCombos.basico,
            rnd,
          ).partes.whereType<String>(),
          isEmpty,
        );
      }
    });

    test('llamadas: desde el segundo 3, callan en los últimos 10', () {
      expect(segundosDeLlamada(TipoRound.tecnica, 60), [3, 11, 19, 27, 35, 43]);
      expect(segundosDeLlamada(TipoRound.libre, 180), isEmpty);
      expect(segundosDeLlamada(TipoRound.velocidad, 180).last, lessThan(170));
    });
  });
}
