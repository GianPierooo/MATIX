import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/sueno/application/acciones_sueno.dart'
    show nochesDeRutina;
import 'package:matix/features/sueno/domain/ajuste_sueno.dart';
import 'package:matix/features/sueno/domain/horario_sueno.dart';

DateTime lima(int y, int mo, int d, int h, [int mi = 0]) =>
    DateTime.utc(y, mo, d, h, mi).add(const Duration(hours: 5));

/// Plan de la noche del 22: objetivo 10 pm (el horario por defecto).
AjusteSueno plan(DateTime meta) => AjusteSueno(
  objetivo: lima(2026, 12, 22, 22),
  despertar: lima(2026, 12, 23, 6),
  metaHoy: meta,
  tipica: meta,
  avance: 0.5,
  anoche: LogroAnoche.sinDato,
);

void main() {
  final h = HorarioSueno({});

  test('sin plan: las 4 próximas noches a las 10 pm', () {
    final n = nochesDeRutina(h, null, lima(2026, 12, 22, 18));
    expect(n.map((e) => e.inicio), [
      lima(2026, 12, 22, 22),
      lima(2026, 12, 23, 22),
      lima(2026, 12, 24, 22),
      lima(2026, 12, 25, 22),
    ]);
    final r = rutinaNoche(n.first, lima(2026, 12, 22, 18));
    expect(r.map((a) => a.cuando), [
      lima(2026, 12, 22, 22).subtract(kAvisoUnaHora),
      lima(2026, 12, 22, 22).subtract(kAvisoACama),
    ]);
  });

  test('con plan: esa noche según la meta; las siguientes, la guardada', () {
    final ahora = lima(2026, 12, 22, 18);
    final n = nochesDeRutina(h, plan(lima(2026, 12, 22, 23, 30)), ahora);
    expect(n.map((e) => e.inicio), [
      lima(2026, 12, 22, 23, 30),
      lima(2026, 12, 23, 22),
      lima(2026, 12, 24, 22),
      lima(2026, 12, 25, 22),
    ]);
    // Cada noche con sus dos avisos, todos distintos y en orden.
    final avisos = [for (final x in n) ...rutinaNoche(x, ahora)];
    expect(avisos, hasLength(8));
    for (var i = 1; i < avisos.length; i++) {
      expect(avisos[i].cuando.isAfter(avisos[i - 1].cuando), isTrue);
    }
    final r = rutinaNoche(n.first, ahora);
    expect(r.map((a) => a.cuando), [
      lima(2026, 12, 22, 22, 30),
      lima(2026, 12, 22, 23, 15),
    ]);
    expect(r.first.cuerpo, contains('11:30 pm'));
  });

  test('pasadas las 10 pm pero antes de la meta, esa noche sigue', () {
    final ahora = lima(2026, 12, 22, 22, 50);
    final n = nochesDeRutina(h, plan(lima(2026, 12, 22, 23, 30)), ahora);
    expect(n.first.inicio, lima(2026, 12, 22, 23, 30));
    expect(n[1].inicio, lima(2026, 12, 23, 22));
    // Solo queda "Hora de ir a la cama".
    expect(
      rutinaNoche(n.first, ahora).single.cuando,
      lima(2026, 12, 22, 23, 15),
    );
  });

  test('meta cruzando medianoche (12:30 am)', () {
    final meta = lima(2026, 12, 23, 0, 30);
    final antes = nochesDeRutina(h, plan(meta), lima(2026, 12, 22, 20));
    expect(antes.first.inicio, meta);
    expect(antes.first.diaLima, DateTime.utc(2026, 12, 22));
    expect(
      rutinaNoche(antes.first, lima(2026, 12, 22, 20)).map((a) => a.cuando),
      [lima(2026, 12, 22, 23, 30), lima(2026, 12, 23, 0, 15)],
    );
    // Ya pasada la medianoche, antes de la meta: sigue siendo esa noche.
    final despues = nochesDeRutina(h, plan(meta), lima(2026, 12, 23, 0, 5));
    expect(despues.first.inicio, meta);
    expect(despues[1].inicio, lima(2026, 12, 23, 22));
    // Pasada la meta: ya toca la noche siguiente, sin plan.
    final tarde = nochesDeRutina(h, plan(meta), lima(2026, 12, 23, 0, 40));
    expect(tarde.first.inicio, lima(2026, 12, 23, 22));
  });

  test('una meta que no es más tarde que la hora guardada no cambia nada', () {
    final n = nochesDeRutina(
      h,
      plan(lima(2026, 12, 22, 22)),
      lima(2026, 12, 22, 18),
    );
    expect(n.first.inicio, lima(2026, 12, 22, 22));
  });
}
