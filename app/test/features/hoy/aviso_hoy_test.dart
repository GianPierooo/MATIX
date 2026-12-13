import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/hoy/domain/aviso_hoy.dart';

AvisoHoy _a(String id, int p, {bool descartable = true}) => AvisoHoy(
  id: id,
  area: AreaAviso.tareas,
  prioridad: p,
  titulo: id,
  descartable: descartable,
);

void main() {
  test('ordena por prioridad y quita descartados y repetidos', () {
    final r = ordenarAvisos(
      [_a('b', 40), _a('a', 90), _a('c', 60), _a('a', 10), _a('x', 99)],
      descartados: {'x'},
    );
    expect(r.map((e) => e.id), ['a', 'c', 'b']);
  });

  test('un aviso no descartable sigue aunque se haya descartado', () {
    final r = ordenarAvisos([
      _a('alarma', 90, descartable: false),
    ], descartados: {'alarma'});
    expect(r, hasLength(1));
  });
}
