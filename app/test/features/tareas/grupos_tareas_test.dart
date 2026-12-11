import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/tareas/domain/grupos_tareas.dart';
import 'package:matix/features/tareas/domain/tarea.dart';

Tarea _t(String id, DateTime? vence, {bool hecha = false}) => Tarea(
  id: id,
  titulo: id,
  venceEn: vence,
  completada: hecha,
  creadaEn: DateTime.utc(2026),
  actualizadaEn: DateTime.utc(2026),
);

void main() {
  // 11 dic 2026, 10:00 en Lima (15:00 UTC).
  final ahora = DateTime.utc(2026, 12, 11, 15);

  test('agrupa por día de Lima y deja las viejas para Limpiar', () {
    final g = agruparTareas([
      _t('sin', null),
      _t('vieja', DateTime.utc(2026, 9, 1, 15)),
      _t('ayer', DateTime.utc(2026, 12, 10, 15)),
      // 11 dic 23:30 en Lima = 12 dic 04:30 UTC: sigue siendo hoy.
      _t('noche', DateTime.utc(2026, 12, 12, 4, 30)),
      _t('hoy', DateTime.utc(2026, 12, 11, 20)),
      _t('viernes', DateTime.utc(2026, 12, 18, 15)),
      _t('enero', DateTime.utc(2027, 1, 5, 15)),
      _t('hecha', DateTime.utc(2026, 12, 11, 20), hecha: true),
    ], ahora);
    expect(g.map((e) => e.titulo).toList(), [
      'ATRASADAS',
      'HOY',
      'ESTA SEMANA',
      'MÁS ADELANTE',
      'SIN FECHA',
    ]);
    expect(g[0].tareas.map((t) => t.id), ['ayer']);
    expect(g[1].tareas.map((t) => t.id), ['hoy', 'noche']);
    expect(g[2].tareas.map((t) => t.id), ['viernes']);
    expect(g[3].tareas.map((t) => t.id), ['enero']);
    expect(g[4].tareas.map((t) => t.id), ['sin']);
  });

  test('sin pendientes no hay grupos', () {
    expect(agruparTareas([], ahora), isEmpty);
  });
}
