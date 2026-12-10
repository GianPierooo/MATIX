// Funciones puras del repo de tareas contra Supabase (Fase 1.2). La consulta
// real se prueba contra la base (ver docs/Plan_Sin_Servidor.md, Fase 1.2).
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/tareas/data/tareas_repository.dart';
import 'package:matix/features/tareas/domain/tarea.dart';

void main() {
  test('filaNuevaTarea manda solo lo que hay, fechas en UTC', () {
    final fila = filaNuevaTarea(
      titulo: 'Pagar la luz',
      nota: '',
      venceEn: DateTime.utc(2026, 7, 15, 14),
      prioridad: Prioridad.alta,
      repeticion: Repeticion.mensual,
    );
    expect(fila, {
      'titulo': 'Pagar la luz',
      'prioridad': 'alta',
      'vence_en': '2026-07-15T14:00:00.000Z',
      'repeticion': 'mensual',
    });
  });

  test('tareaDeRpc lee la fila de la respuesta de la RPC', () {
    final t = tareaDeRpc({
      'tarea': {
        'id': '00000000-0000-0000-0000-000000000001',
        'titulo': 'x',
        'prioridad': 'media',
        'completada': true,
        'completada_en': '2026-12-10T15:00:00.123+00:00',
        'nudges_silenciada': false,
        'creada_en': '2026-12-10T14:00:00+00:00',
        'actualizada_en': '2026-12-10T15:00:00+00:00',
        'veces_reprogramada': 0,
      },
      'ya_estaba_completada': false,
      'repetida': false,
    });
    expect(t.titulo, 'x');
    expect(t.completada, isTrue);
  });
}
