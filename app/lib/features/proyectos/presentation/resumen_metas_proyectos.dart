import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../metas/domain/resumen_meta.dart';
import '../../tareas/domain/tarea.dart';
import '../../tareas/providers/tareas_providers.dart';
import '../domain/proyecto_como_meta.dart';
import '../providers/proyectos_providers.dart';
import 'detalle_proyecto_screen.dart';

/// Proyectos como metas para "Mis metas" (contrato de METAS en
/// `features/metas/providers/fuentes_metas.dart`): progreso por pasos del
/// plan, la acción siguiente y el detalle de proyecto al tocar. Si no
/// cargan los proyectos, lanza y "Mis metas" muestra un aviso chico.
final resumenMetasProyectosProvider = FutureProvider<List<ResumenMeta>>((
  ref,
) async {
  final proyectos = await ref.watch(proyectosListProvider.future);
  // La acción siguiente es opcional: si las tareas fallan, se omite.
  final tareas = await ref
      .watch(tareasProvider.future)
      .catchError((_) => const <Tarea>[]);
  return proyectosComoMetas(
    proyectos,
    siguientes: {for (final t in tareas) t.id: t.titulo},
    ahora: DateTime.now(),
    abrir: (p) =>
        (_) => DetalleProyectoScreen(proyectoId: p.id),
  );
});
