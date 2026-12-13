import 'package:flutter_test/flutter_test.dart';
import 'package:matix/core/notificaciones/plan_avisos.dart';
import 'package:matix/core/notificaciones/registro_avisos.dart';
import 'package:matix/features/avisos/domain/bandeja.dart';

// 10 dic 2026, 12:00 en Lima = 17:00 UTC.
final ahora = DateTime.utc(2026, 12, 10, 17);

SolicitudAviso _s(int id, DateTime cuando, {AccionesAviso a = AccionesAviso.ninguna, RepiteAviso r = RepiteAviso.ninguna}) =>
    SolicitudAviso(id: id, canal: CanalNotif.recordatorios, titulo: 'T$id', cuerpo: 'c', cuando: cuando, acciones: a, repite: r);

void main() {
  test('fusionar: lo que sonó se queda, lo futuro se reemplaza', () {
    final previos = [
      _s(1, ahora.subtract(const Duration(hours: 2))),
      _s(2, ahora.add(const Duration(hours: 2))),
      _s(3, ahora.subtract(const Duration(days: 5))),
    ];
    final l = fusionarEntregados(previos, [_s(4, ahora.add(const Duration(hours: 1)))], ahora);
    expect(l.map((s) => s.id), unorderedEquals([1, 4]));
    final suma = fusionarEntregados(previos, [_s(5, ahora)], ahora, reemplazarFuturo: false, soltarFuturos: {2});
    expect(suma.map((s) => s.id), unorderedEquals([1, 5]));
  });

  test('hoy y ayer, con su estado y su botón', () {
    final b = armarBandeja(
      entregados: [
        _s(1, ahora.subtract(const Duration(hours: 1)), a: AccionesAviso.tarea), // hoy, sigue en la barra
        _s(2, ahora.subtract(const Duration(hours: 2)), a: AccionesAviso.tarea), // hoy, hecho
        _s(3, ahora.subtract(const Duration(hours: 3))), // hoy, descartado
        _s(4, ahora.subtract(const Duration(hours: 20))), // ayer, abierto
        _s(5, ahora.add(const Duration(hours: 1))), // aún no suena
        _s(6, ahora.subtract(const Duration(days: 3))), // muy viejo
      ],
      bitacora: [
        (id: 2, accion: AccionNotif.hecho, en: ahora.subtract(const Duration(minutes: 90))),
        (id: 4, accion: 'abrir', en: ahora.subtract(const Duration(hours: 19))),
      ],
      activas: {1},
      ahora: ahora,
    );
    expect(b.hoy.map((i) => (i.aviso.id, i.estado)), [
      (1, EstadoBandeja.sinVer),
      (2, EstadoBandeja.hecho),
      (3, EstadoBandeja.descartado),
    ]);
    expect(b.ayer.map((i) => (i.aviso.id, i.estado)), [(4, EstadoBandeja.abierto)]);
    expect(b.hoy.first.boton, (AccionNotif.hecho, 'Listo, hecho'));
    expect(b.hoy[1].boton, isNull);
    expect(b.sinVer, 1);
  });

  test('un repetido cuenta cada vez que sonó; sin saber la barra es Avisado', () {
    // Diario a las 22:00 de Lima, programado para esta noche.
    final b = armarBandeja(
      entregados: [_s(7, DateTime.utc(2026, 12, 11, 3), r: RepiteAviso.diaria)],
      bitacora: const [],
      activas: null,
      ahora: ahora,
    );
    expect(b.hoy, isEmpty);
    expect(b.ayer.single.cuando, DateTime.utc(2026, 12, 10, 3));
    expect(b.ayer.single.estado, EstadoBandeja.avisado);
  });
}
