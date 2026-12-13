import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/metas/domain/proyectos_como_metas.dart';
import 'package:matix/features/metas/domain/resumen_meta.dart';
import 'package:matix/features/proyectos/domain/proyecto.dart';

Proyecto p({
  EstadoProyecto estado = EstadoProyecto.activo,
  int? avance,
  int diasQuieto = 0,
  DateTime? fechaMeta,
  String? linea,
}) {
  final ahora = DateTime(2026, 12, 13);
  return Proyecto(
    id: 'p',
    nombre: 'Matix',
    estado: estado,
    lineaMeta: linea,
    ultimaActividadEn: ahora.subtract(Duration(days: diasQuieto)),
    creadoEn: ahora,
    actualizadoEn: ahora,
    avance: avance,
    fechaMeta: fechaMeta,
  );
}

void main() {
  final ahora = DateTime(2026, 12, 13);

  test('activo con avance y línea de meta', () {
    final r = resumenDeProyecto(
      p(avance: 40, linea: 'Publicar la 2.0'),
      ahora: ahora,
      siguienteTarea: 'Probar en el iPhone',
    );
    expect(r.area, AreaMeta.proyectos);
    expect(r.progreso, closeTo(0.4, 1e-9));
    expect(r.estado, EstadoAvanceMeta.sinRitmo);
    expect(r.detalle, 'Avance 40 % · Meta: Publicar la 2.0');
    expect(r.siguientePaso, 'Probar en el iPhone');
  });

  test('quieto 2 semanas: atrasado; con fecha meta, en riesgo', () {
    expect(
      resumenDeProyecto(p(diasQuieto: 20), ahora: ahora).estado,
      EstadoAvanceMeta.atrasada,
    );
    final r = resumenDeProyecto(
      p(diasQuieto: 20, fechaMeta: DateTime(2027)),
      ahora: ahora,
    );
    expect(r.estado, EstadoAvanceMeta.enRiesgo);
    expect(r.detalle, 'Lleva 20 días sin movimiento.');
  });

  test('aparcado es pausa y terminado es cumplida', () {
    expect(
      resumenDeProyecto(
        p(estado: EstadoProyecto.aparcado),
        ahora: ahora,
      ).estado,
      EstadoAvanceMeta.pausada,
    );
    final t = resumenDeProyecto(
      p(estado: EstadoProyecto.terminado, avance: 80),
      ahora: ahora,
      siguienteTarea: 'x',
    );
    expect(t.estado, EstadoAvanceMeta.cumplida);
    expect(t.progreso, 1);
    expect(t.siguientePaso, isNull);
  });

  test('filtros de Mis metas', () {
    expect(FiltroMetas.cuerpo.incluye(AreaMeta.sueno), isTrue);
    expect(FiltroMetas.vida.incluye(AreaMeta.proyectos), isTrue);
    expect(FiltroMetas.plata.incluye(AreaMeta.general), isFalse);
    expect(FiltroMetas.todas.incluye(AreaMeta.ejercicio), isTrue);
  });
}
