import 'package:flutter_test/flutter_test.dart';
import 'package:matix/core/notificaciones/plan_avisos.dart';
import 'package:matix/core/notificaciones/preferencias_notif.dart';
import 'package:matix/features/sueno/application/acciones_sueno.dart'
    show kNochesRutina, nochesDeRutina;
import 'package:matix/features/sueno/domain/horario_sueno.dart';

DateTime lima(int y, int mo, int d, int h, [int mi = 0]) =>
    DateTime.utc(y, mo, d, h, mi).add(const Duration(hours: 5));

/// Los avisos de la rutina como los registra `_programarRutina`.
List<SolicitudAviso> rutina(DateTime ahora) {
  final noches = nochesDeRutina(HorarioSueno({}), null, ahora);
  return [
    for (var k = 0; k < noches.length; k++)
      for (final a in rutinaNoche(noches[k], ahora))
        SolicitudAviso(
          id: 9000 + k * 2 + (a.conBoton ? 1 : 0),
          canal: CanalNotif.sueno,
          titulo: a.titulo,
          cuerpo: a.cuerpo,
          cuando: a.cuando,
        ),
  ];
}

SolicitudAviso otro(int id, DateTime cuando) => SolicitudAviso(
  id: id,
  canal: CanalNotif.recordatorios,
  titulo: 't$id',
  cuerpo: 'c',
  cuando: cuando,
);

void main() {
  // Silencio por la madrugada, para no tocar la rutina de las 9 y 10 pm.
  const prefs = PreferenciasNotif(
    silencioDesdeHora: 23,
    silencioDesdeMin: 30,
    silencioHastaHora: 7,
    silencioHastaMin: 0,
  );
  final ahora = lima(2026, 12, 22, 18);

  test('4 noches, 8 avisos', () {
    expect(kNochesRutina, 4);
    expect(rutina(ahora), hasLength(8));
  });

  test('en iPhone caben las 4 noches con un día normal de avisos', () {
    // 40 avisos más (recordatorios de tareas en los próximos días).
    final otros = [
      for (var i = 0; i < 40; i++)
        otro(i + 1, lima(2026, 12, 23 + i ~/ 8, 9 + i % 8)),
    ];
    final r = materializar(
      [...rutina(ahora), ...otros],
      prefs,
      ahora,
      tope: kTopeIos,
    );
    expect(r.length, lessThanOrEqualTo(kTopeIos));
    expect(r.where((s) => s.canal == CanalNotif.sueno), hasLength(8));
  });

  test('con el tope lleno, la rutina más cercana entra primero', () {
    final otros = [
      for (var i = 0; i < 120; i++)
        otro(i + 1, lima(2026, 12, 23, 8).add(Duration(minutes: 40 * i))),
    ];
    final r = materializar(
      [...rutina(ahora), ...otros],
      prefs,
      ahora,
      tope: kTopeIos,
    );
    expect(r.length, lessThanOrEqualTo(kTopeIos));
    final sueno = r.where((s) => s.canal == CanalNotif.sueno).toList();
    // La de esta noche nunca se pierde.
    expect(
      sueno.where((s) => s.cuando.isBefore(lima(2026, 12, 23, 0))),
      hasLength(2),
    );
  });
}
