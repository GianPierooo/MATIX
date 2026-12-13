import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/hoy/domain/aviso_hoy.dart';
import 'package:matix/features/tareas/data/tareas_repository.dart';
import 'package:matix/features/tareas/domain/tarea.dart';
import 'package:matix/features/tareas/providers/avisos_hoy_tareas.dart';

Tarea _t(String id, DateTime? vence) => Tarea(
  id: id,
  titulo: 'T$id',
  venceEn: vence,
  creadaEn: DateTime.utc(2026, 12, 1),
  actualizadaEn: DateTime.utc(2026, 12, 1),
);

class _Repo extends Fake implements TareasRepository {
  final cambios = <String, Map<String, dynamic>>{};
  @override
  Future<Tarea> actualizar(String id, Map<String, dynamic> c) async {
    cambios[id] = c;
    return _t(id, null);
  }
}

void main() {
  // Domingo 13-dic-2026, 10:00 en Lima.
  final ahora = DateTime.utc(2026, 12, 13, 15);

  test('sin atrasadas no hay avisos', () {
    expect(
      avisosHoyTareas(
        [_t('1', DateTime.utc(2026, 12, 14))],
        ahora,
        mover: () async {},
      ),
      isEmpty,
    );
  });

  test('un aviso estable de prioridad alta con Mover a hoy', () async {
    var movido = false;
    final l = avisosHoyTareas(
      [_t('1', DateTime.utc(2026, 12, 11, 20)), _t('2', null)],
      ahora,
      mover: () async => movido = true,
    );
    expect(l, hasLength(1));
    final a = l.single;
    expect(a.id, 'tareas:atrasadas');
    expect(a.area, AreaAviso.tareas);
    expect(a.prioridad, PrioridadAviso.alta);
    expect(a.accion, 'Mover a hoy');
    expect(a.ruta, 'vencidas');
    expect(a.titulo, '1 tarea atrasada');
    await a.alAccionar!();
    expect(movido, isTrue);
  });

  test('mover pasa a hoy en Lima solo las atrasadas', () async {
    final repo = _Repo();
    final n = await moverAtrasadasAHoy(repo, [
      _t('1', DateTime.utc(2026, 12, 11, 20)),
      _t('2', DateTime.utc(2026, 12, 20)),
    ], ahora);
    expect(n, 1);
    expect(repo.cambios.keys, ['1']);
    final v = DateTime.parse(repo.cambios['1']!['vence_en'] as String);
    // 15:00 de Lima del 13-dic (conserva su hora).
    expect(v, DateTime.utc(2026, 12, 13, 20));
  });
}
