import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/core/comandos/fechas_es.dart';
import 'package:matix/features/tareas/domain/tarea.dart';
import 'package:matix/features/tareas/providers/tareas_providers.dart';

/// Tests de la lógica pura de `tareasFiltradasProvider`: aplicar vista
/// + filtros sobre una lista cruda. No tocan red — se sobreescribe el
/// `tareasProvider` con datos dummy.

Tarea _tarea({
  required String id,
  DateTime? venceEn,
  bool completada = false,
  Prioridad prioridad = Prioridad.media,
  String? cursoId,
  String? categoriaId,
  String? proyectoId,
}) {
  final ahora = DateTime.now();
  return Tarea(
    id: id,
    titulo: 't_$id',
    venceEn: venceEn,
    prioridad: prioridad,
    completada: completada,
    cursoId: cursoId,
    categoriaId: categoriaId,
    proyectoId: proyectoId,
    creadaEn: ahora,
    actualizadaEn: ahora,
  );
}

ProviderContainer _contenedor(List<Tarea> tareas) {
  final c = ProviderContainer(
    overrides: [tareasProvider.overrideWith((_) async => tareas)],
  );
  return c;
}

void main() {
  group('tareasFiltradasProvider', () {
    // Mediodía de hoy en Lima, como instante real (sin depender de la zona
    // del equipo que corre el test).
    DateTime mediodiaLima(int masDias) {
      final h = ahoraLima();
      return limaAInstante(DateTime.utc(h.year, h.month, h.day + masDias, 12));
    }

    test('vista=hoy: lo de hoy y lo atrasado, sin hechas ni futuras', () async {
      final tareas = [
        _tarea(id: '1', venceEn: mediodiaLima(0)),
        _tarea(id: '2', venceEn: mediodiaLima(1)),
        _tarea(id: '3', venceEn: mediodiaLima(0), completada: true),
        _tarea(id: '4'), // sin fecha
        _tarea(id: '5', venceEn: mediodiaLima(-2)), // atrasada
      ];
      final c = _contenedor(tareas);
      addTearDown(c.dispose);
      await c.read(tareasProvider.future);
      c.read(vistaTareasProvider.notifier).set(VistaTareas.hoy);
      final out = c.read(tareasFiltradasProvider).value!;
      expect(out.map((t) => t.id).toSet(), {'1', '5'});
    });

    test('vista=próximo y algún día', () async {
      final tareas = [
        _tarea(id: 'hoy', venceEn: mediodiaLima(0)),
        _tarea(id: 'lunes', venceEn: mediodiaLima(3)),
        _tarea(id: 'sin'),
        _tarea(id: 'sin-hecha', completada: true),
      ];
      final c = _contenedor(tareas);
      addTearDown(c.dispose);
      await c.read(tareasProvider.future);
      c.read(vistaTareasProvider.notifier).set(VistaTareas.proximo);
      expect(c.read(tareasFiltradasProvider).value!.map((t) => t.id), [
        'lunes',
      ]);
      c.read(vistaTareasProvider.notifier).set(VistaTareas.algunDia);
      expect(c.read(tareasFiltradasProvider).value!.map((t) => t.id), ['sin']);
    });

    test('vista=todas excluye completadas', () async {
      final tareas = [
        _tarea(id: 'a'),
        _tarea(id: 'b', completada: true),
        _tarea(id: 'c'),
      ];
      final c = _contenedor(tareas);
      addTearDown(c.dispose);
      await c.read(tareasProvider.future);
      c.read(vistaTareasProvider.notifier).set(VistaTareas.todas);

      final out = c.read(tareasFiltradasProvider).value!;
      expect(out.map((t) => t.id).toSet(), {'a', 'c'});
    });

    test('vista=completadas deja solo las completadas', () async {
      final tareas = [
        _tarea(id: 'a'),
        _tarea(id: 'b', completada: true),
        _tarea(id: 'c', completada: true),
      ];
      final c = _contenedor(tareas);
      addTearDown(c.dispose);
      await c.read(tareasProvider.future);
      c.read(vistaTareasProvider.notifier).set(VistaTareas.completadas);

      final out = c.read(tareasFiltradasProvider).value!;
      expect(out.map((t) => t.id).toSet(), {'b', 'c'});
    });

    test('filtro por prioridad solo deja la prioridad indicada', () async {
      final tareas = [
        _tarea(id: 'a', prioridad: Prioridad.alta),
        _tarea(id: 'b', prioridad: Prioridad.media),
        _tarea(id: 'c', prioridad: Prioridad.baja),
      ];
      final c = _contenedor(tareas);
      addTearDown(c.dispose);
      await c.read(tareasProvider.future);
      c.read(vistaTareasProvider.notifier).set(VistaTareas.todas);
      c
          .read(filtrosTareasProvider.notifier)
          .set(const FiltrosTareas(prioridad: Prioridad.alta));

      final out = c.read(tareasFiltradasProvider).value!;
      expect(out.map((t) => t.id), ['a']);
    });

    test('filtro por proyecto solo deja las del proyecto pedido', () async {
      final tareas = [
        _tarea(id: 'a', proyectoId: 'matix'),
        _tarea(id: 'b', proyectoId: 'onexotic'),
        _tarea(id: 'c'),
      ];
      final c = _contenedor(tareas);
      addTearDown(c.dispose);
      await c.read(tareasProvider.future);
      c.read(vistaTareasProvider.notifier).set(VistaTareas.todas);
      c
          .read(filtrosTareasProvider.notifier)
          .set(const FiltrosTareas(proyectoId: 'matix'));

      final out = c.read(tareasFiltradasProvider).value!;
      expect(out.map((t) => t.id), ['a']);
    });

    test('vencidas aparecen primero', () async {
      final ahora = DateTime.now();
      final ayer = ahora.subtract(const Duration(days: 1));
      final manana = ahora.add(const Duration(days: 1));
      final tareas = [
        _tarea(id: 'futuro', venceEn: manana),
        _tarea(id: 'vencida', venceEn: ayer),
      ];
      final c = _contenedor(tareas);
      addTearDown(c.dispose);
      await c.read(tareasProvider.future);
      c.read(vistaTareasProvider.notifier).set(VistaTareas.todas);

      final out = c.read(tareasFiltradasProvider).value!;
      expect(out.first.id, 'vencida');
    });

    test('limpiar() borra todos los filtros', () {
      final c = _contenedor([]);
      addTearDown(c.dispose);
      c
          .read(filtrosTareasProvider.notifier)
          .set(const FiltrosTareas(prioridad: Prioridad.alta, venceEnDias: 3));
      expect(c.read(filtrosTareasProvider).activos, 2);

      c.read(filtrosTareasProvider.notifier).limpiar();
      expect(c.read(filtrosTareasProvider).vacio, isTrue);
    });
  });
}
