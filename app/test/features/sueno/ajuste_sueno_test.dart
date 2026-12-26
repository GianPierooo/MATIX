import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/sueno/domain/ajuste_sueno.dart';
import 'package:matix/features/sueno/domain/horario_sueno.dart';
import 'package:matix/features/sueno/domain/recuperar_sueno.dart';
import 'package:matix/features/sueno/domain/registro_sueno.dart';

DateTime lima(int y, int mo, int d, int h, [int mi = 0]) =>
    DateTime.utc(y, mo, d, h, mi).add(const Duration(hours: 5));

/// Noche del [dia] de diciembre acostándose a [h]:[mi] (de madrugada si es
/// antes del mediodía) y levantándose a las 6.
NocheSueno noche(int dia, int h, [int mi = 0]) => NocheSueno(
  noche: DateTime.utc(2026, 12, dia),
  acostado: h < 12
      ? lima(2026, 12, dia + 1, h, mi)
      : lima(2026, 12, dia, h, mi),
  despertado: lima(2026, 12, dia + 1, 6),
);

void main() {
  final h = HorarioSueno({}); // 10 pm a 6 am

  test('como Gian: se acuesta a la 1:30, meta de hoy la 1 am (paso de 30)', () {
    final a = ajusteSueno(
      horario: h,
      noches: [
        noche(17, 1, 30),
        noche(18, 1),
        noche(19, 1, 45),
        noche(20, 0, 50),
        noche(21, 1, 30),
      ],
      ahora: lima(2026, 12, 22, 10),
    )!;
    expect(a.tipica, lima(2026, 12, 23, 1, 30));
    expect(a.metaHoy, lima(2026, 12, 23, 1));
    expect(a.objetivo, lima(2026, 12, 22, 22));
    expect(a.despertar, lima(2026, 12, 23, 6));
    expect(a.enMeta, isFalse);
    // Anoche (1:30) no llegó a su meta de entonces (1 am): no se castiga.
    expect(a.anoche, LogroAnoche.noCumplio);
    final t = textoAjuste(a);
    expect(t, contains('Anoche no salió; no pasa nada'));
    expect(t, contains('Meta de esta noche: 1 am'));
    expect(t, contains('te acuestas a la 1:30 am'));
    expect(t, contains('Te faltan 3 h 30 min'));
  });

  test('cerca del objetivo el paso es de 15 min', () {
    final a = ajusteSueno(
      horario: h,
      noches: [noche(19, 23), noche(20, 23), noche(21, 23)],
      ahora: lima(2026, 12, 22, 10),
    )!;
    expect(a.metaHoy, lima(2026, 12, 22, 22, 45));
    expect(a.anoche, LogroAnoche.noCumplio);
  });

  test('una noche mala no tira abajo lo avanzado', () {
    final a = ajusteSueno(
      horario: h,
      noches: [
        noche(17, 23),
        noche(18, 23),
        noche(19, 23),
        noche(20, 23),
        noche(21, 3), // se le pasó
      ],
      ahora: lima(2026, 12, 22, 10),
    )!;
    expect(a.tipica, lima(2026, 12, 22, 23));
    expect(a.metaHoy, lima(2026, 12, 22, 22, 45));
  });

  test('cumplió la meta de anoche', () {
    final a = ajusteSueno(
      horario: h,
      noches: [noche(18, 23), noche(19, 23), noche(20, 23), noche(21, 22, 40)],
      ahora: lima(2026, 12, 22, 10),
    )!;
    expect(a.anoche, LogroAnoche.cumplio);
    expect(textoAjuste(a), startsWith('Anoche lo lograste.'));
  });

  test('nunca antes del objetivo; cerca, ya está en su hora', () {
    final a = ajusteSueno(
      horario: h,
      noches: [noche(20, 22, 10), noche(21, 22, 5)],
      ahora: lima(2026, 12, 22, 10),
    )!;
    expect(a.enMeta, isTrue);
    expect(a.metaHoy, a.objetivo);
    expect(a.avance, 1.0);
  });

  test('avance: desde lo más tarde de hace una semana', () {
    final a = ajusteSueno(
      horario: h,
      noches: [
        // Hace más de una semana: a las 2 am.
        for (var d = 8; d <= 12; d++) noche(d, 2),
        // Esta semana: a las 12 am.
        for (var d = 17; d <= 21; d++) noche(d, 0),
      ],
      ahora: lima(2026, 12, 22, 10),
    )!;
    // De 2 am a 10 pm son 4 h; ya bajó 2 h.
    expect(a.avance, closeTo(0.5, 0.001));
  });

  test('sin noches con hora de dormir no hay plan', () {
    expect(
      ajusteSueno(
        horario: h,
        noches: [noche(21, 1)],
        ahora: lima(2026, 12, 22, 10),
      ),
      isNull,
    );
  });

  test('con plan, "acuéstate antes" usa la meta de esta noche', () {
    final mala = NocheSueno(
      noche: DateTime.utc(2026, 12, 21),
      acostado: lima(2026, 12, 22, 1, 30),
      despertado: lima(2026, 12, 22, 6, 1),
    );
    final s = sugerenciaSueno(
      horario: h,
      noches: [mala],
      ocupadoHoy: [
        (inicio: lima(2026, 12, 22, 9), fin: lima(2026, 12, 22, 18)),
      ],
      ahora: lima(2026, 12, 22, 16),
      metaPlan: lima(2026, 12, 23, 1),
    );
    expect(s!.tipo, TipoSugerencia.acostarseAntes);
    expect(s.detalle, contains('acuéstate a la 1 am, la meta de tu plan'));
  });
}
