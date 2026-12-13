import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/proyectos/domain/orden_proyectos.dart';
import 'package:matix/features/proyectos/domain/proyecto.dart';

Proyecto _p(
  String id, {
  String estado = 'activo',
  int? prioridad,
  bool skill = false,
}) => Proyecto.fromJson({
  'id': id,
  'nombre': 'P $id',
  'estado': estado,
  'prioridad': prioridad,
  'ultima_actividad_en': '2026-12-01T10:00:00Z',
  'creado_en': '2026-12-01T10:00:00Z',
  'actualizado_en': '2026-12-01T10:00:00Z',
  'es_skill': skill,
});

void main() {
  test('activos en orden: con número primero, sin número después, sin skills',
      () {
    final todos = [
      _p('c'),
      _p('b', prioridad: 2),
      _p('s', skill: true, prioridad: 1),
      _p('a', prioridad: 1),
      _p('z', estado: 'aparcado', prioridad: 3),
    ];
    expect(activosEnOrden(todos).map((p) => p.id), ['a', 'b', 'c']);
  });

  test('mover al primer lugar corre a los demás', () {
    final activos = [_p('a', prioridad: 1), _p('b', prioridad: 2), _p('c')];
    expect(ordenConMovido(activos, 'c', 0), ['c', 'a', 'b']);
    expect(ordenConMovido(activos, 'a', 2), ['b', 'c', 'a']);
  });

  test('reactivar uno que no estaba lo inserta donde se pida', () {
    final activos = [_p('a', prioridad: 1), _p('b', prioridad: 2)];
    expect(ordenConMovido(activos, 'x', 0), ['x', 'a', 'b']);
    expect(ordenConMovido(activos, 'x', 9), ['a', 'b', 'x']);
  });

  test('choca al reactivar solo si otro activo tiene su número', () {
    final pausado = _p('x', estado: 'aparcado', prioridad: 1);
    expect(
      chocaAlReactivar(pausado, [pausado, _p('a', prioridad: 1)])?.id,
      'a',
    );
    expect(chocaAlReactivar(pausado, [pausado, _p('a', prioridad: 2)]), isNull);
    expect(
      chocaAlReactivar(_p('y', estado: 'aparcado'), [_p('a', prioridad: 1)]),
      isNull,
    );
  });
}
