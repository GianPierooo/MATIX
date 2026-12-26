// La rutina y el silencio de la noche siguen la meta del plan "dormir más
// temprano", no la hora guardada.
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/core/comandos/fechas_es.dart';
import 'package:matix/features/avisos/domain/sueno_meta.dart';
import 'package:matix/features/sueno/domain/ajuste_sueno.dart';
import 'package:matix/features/sueno/domain/horario_sueno.dart';

import 'semana_simulada.dart';

AjusteSueno _plan(DateTime meta) {
  final n = horarioSemana.nocheDe(diaN(0));
  return AjusteSueno(
    objetivo: n.inicio,
    despertar: n.fin,
    metaHoy: meta,
    tipica: meta.add(const Duration(minutes: 15)),
    avance: 0.3,
    anoche: LogroAnoche.cumplio,
  );
}

int _min(DateTime t) {
  final p = ahoraLima(t);
  return p.hour * 60 + p.minute;
}

void main() {
  final noche = horarioSemana.nocheDe(diaN(0));
  final meta = lima(diaN(0), 23, 30);

  test('la rutina sale según la meta (11:30 pm), no según las 10 pm', () {
    final avisos = rutinaNoche(
      nocheConMeta(noche, _plan(meta)),
      lima(diaN(0), 12),
    );
    expect(
      [for (final a in avisos) _min(a.cuando)],
      [22 * 60 + 30, 23 * 60 + 15],
    );
    expect(avisos.first.cuerpo, contains('11:30 pm'));
  });

  test('el silencio de esa noche empieza en la meta; las otras, igual', () {
    final franjas = franjasSemana();
    final con = franjasConMeta(franjas, _plan(meta));
    final i = franjas.indexWhere((f) => f.inicio == noche.inicio);
    expect(con[i].inicio, meta);
    expect(con[i].fin, noche.fin);
    for (var k = 0; k < franjas.length; k++) {
      if (k != i) expect(con[k], franjas[k]);
    }
  });

  test('sin plan, o ya en su hora, no cambia nada', () {
    expect(nocheConMeta(noche, null), same(noche));
    expect(nocheConMeta(noche, _plan(noche.inicio)), same(noche));
    final f = franjasSemana();
    expect(franjasConMeta(f, null), same(f));
  });
}
