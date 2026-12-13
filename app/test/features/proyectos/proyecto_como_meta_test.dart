import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/metas/domain/resumen_meta.dart';
import 'package:matix/features/proyectos/domain/proyecto.dart';
import 'package:matix/features/proyectos/domain/proyecto_como_meta.dart';

final _ahora = DateTime.now().toUtc();

Proyecto _p(
  String id, {
  String estado = 'activo',
  int avance = 40,
  bool skill = false,
  String? fechaMeta,
  int diasQuieto = 0,
  String? siguiente,
}) {
  final act = _ahora.subtract(Duration(days: diasQuieto)).toIso8601String();
  return Proyecto.fromJson({
    'id': id,
    'nombre': 'P $id',
    'estado': estado,
    'avance': avance,
    'es_skill': skill,
    'fecha_meta': fechaMeta,
    'tarea_siguiente_id': siguiente,
    'ultima_actividad_en': act,
    'creado_en': act,
    'actualizado_en': act,
  });
}

String _fecha(int dias) {
  final d = _ahora.subtract(const Duration(hours: 5)).add(Duration(days: dias));
  return '${d.year}-${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';
}

void main() {
  test('solo proyectos de trabajo no terminados, con progreso y siguiente', () {
    final r = proyectosComoMetas(
      [
        _p('a', siguiente: 't1'),
        _p('s', skill: true),
        _p('t', estado: 'terminado'),
        _p('z', estado: 'aparcado'),
      ],
      siguientes: {'t1': 'Escribir el capítulo 2'},
      ahora: _ahora,
    );
    expect(r.map((m) => m.id), ['a', 'z']);
    expect(r.first.area, AreaMeta.proyectos);
    expect(r.first.progreso, closeTo(0.4, 1e-9));
    expect(r.first.siguientePaso, 'Escribir el capítulo 2');
    expect(r.last.estado, EstadoAvanceMeta.pausada);
  });

  test('estado según fecha meta y actividad', () {
    EstadoAvanceMeta e(Proyecto p) => estadoComoMeta(p, _ahora);
    expect(e(_p('a')), EstadoAvanceMeta.sinRitmo);
    expect(e(_p('a', fechaMeta: _fecha(10))), EstadoAvanceMeta.enCamino);
    expect(e(_p('a', fechaMeta: _fecha(-1))), EstadoAvanceMeta.enRiesgo);
    expect(
      e(_p('a', fechaMeta: _fecha(10), diasQuieto: 20)),
      EstadoAvanceMeta.enRiesgo,
    );
    expect(e(_p('a', diasQuieto: 20)), EstadoAvanceMeta.atrasada);
    expect(e(_p('a', avance: 100)), EstadoAvanceMeta.cumplida);
  });

  test('detalle en una línea', () {
    expect(
      detalleComoMeta(_p('a', fechaMeta: _fecha(3)), _ahora),
      '40 % del plan · faltan 3 días',
    );
    expect(detalleComoMeta(_p('a'), _ahora), '40 % del plan');
    expect(detalleComoMeta(_p('a', estado: 'aparcado'), _ahora), 'En pausa');
  });
}