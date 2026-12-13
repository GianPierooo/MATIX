import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/comandos/fechas_es.dart';
import '../../hoy/domain/aviso_hoy.dart';
import '../data/tareas_repository.dart';
import '../domain/aviso_atrasadas.dart';
import '../domain/tarea.dart';
import '../domain/vencidas_viejas.dart';
import 'tareas_providers.dart';

/// Avisos de Tareas para "Lo importante hoy" (Revision_Apartados §1):
/// las atrasadas, con "Mover a hoy" en un toque. Un solo aviso con todas,
/// para no llenar la franja.
final avisosHoyTareasProvider = FutureProvider<List<AvisoHoy>>((ref) async {
  final todas = await ref.watch(tareasProvider.future);
  final repo = ref.read(tareasRepositoryProvider);
  return avisosHoyTareas(
    todas,
    DateTime.now(),
    mover: () async {
      // Relee por si cambiaron desde que se pintó el aviso.
      await moverAtrasadasAHoy(repo, await repo.listar(), DateTime.now());
      ref.invalidate(tareasProvider);
    },
  );
});

/// El aviso de atrasadas (o ninguno). [mover] corre al tocar "Mover a hoy".
List<AvisoHoy> avisosHoyTareas(
  List<Tarea> todas,
  DateTime ahora, {
  required Future<void> Function() mover,
}) {
  final t = textoAvisoAtrasadas(todas, ahora);
  if (t == null) return const [];
  return [
    AvisoHoy(
      // Estable en el día: descartarlo lo calla hasta mañana.
      id: 'tareas:atrasadas',
      area: AreaAviso.tareas,
      prioridad: PrioridadAviso.alta,
      titulo: t.titulo,
      detalle: t.detalle,
      accion: 'Mover a hoy',
      ruta: 'vencidas',
      alAccionar: mover,
    ),
  ];
}

/// Pasa a hoy (Lima) las atrasadas, conservando su hora o 23:59 si ya
/// pasó. Devuelve cuántas movió.
Future<int> moverAtrasadasAHoy(
  TareasRepository repo,
  List<Tarea> todas,
  DateTime ahora,
) async {
  final atrasadas = vencidasViejas(todas, ahora, dias: 0);
  final h = ahoraLima(ahora);
  final dia = DateTime.utc(h.year, h.month, h.day);
  for (final t in atrasadas) {
    await repo.actualizar(t.id, cambiosReprogramar(t, dia, ahora));
  }
  return atrasadas.length;
}
