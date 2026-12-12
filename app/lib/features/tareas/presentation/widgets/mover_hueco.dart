import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/comandos/fechas_es.dart';
import '../../../../core/hub_refresh.dart';
import '../../../../core/undo_snackbar.dart';
import '../../../../core/universidad_activa.dart';
import '../../../cursos/domain/sesion_clase.dart';
import '../../../eventos/providers/eventos_providers.dart';
import '../../../planificador/application/plan_dia_controller.dart';
import '../../../universidad/providers/universidad_providers.dart';
import '../../domain/mover_tareas.dart';
import '../../domain/ordenes_tareas.dart';
import '../../domain/siguiente_hueco.dart';
import '../../domain/tarea.dart';
import '../../providers/tareas_providers.dart';

/// Busca el siguiente hueco libre para [t] con lo que hay en la agenda:
/// eventos (también recurrentes), clases (si Universidad está activa),
/// otras tareas con hora y tu disponibilidad por día. Lanza si no pudo leer
/// la agenda (mejor no proponer que pisar algo que no se vio).
Future<HuecoLibre?> buscarHuecoPara(
  WidgetRef ref,
  Tarea t, {
  DateTime? ahora,
}) async {
  await ref.read(disponibilidadProvider.notifier).ready;
  final tareas = await ref.read(tareasProvider.future);
  final eventos = await ref.read(eventosProvider.future);
  final sesiones = ref.read(universidadActivaProvider)
      ? await ref.read(sesionesClaseProvider.future)
      : const <SesionClase>[];
  return siguienteHueco(
    ahora: ahora ?? DateTime.now(),
    disponibilidad: ref.read(disponibilidadProvider),
    eventos: eventos,
    sesiones: sesiones,
    tareas: tareas,
    excluirTareaId: t.id,
  );
}

/// "hoy a las 3:30 p. m." para el aviso.
String fraseHueco(HuecoLibre h, DateTime ahora) =>
    fraseFecha(h.inicio, ahoraLima(ahora));

const kSinHueco =
    'No encontré un hueco libre en los próximos 7 días. Elige el día a mano.';
const kSinAgenda = 'No pude revisar tu agenda. Revisa tu conexión.';

/// Mueve la tarea al siguiente hueco libre y ofrece deshacer. Devuelve
/// `true` si la movió. [alDeshacer] corre después de deshacer.
Future<bool> moverAlSiguienteHueco(
  BuildContext context,
  WidgetRef ref,
  Tarea t, {
  VoidCallback? alDeshacer,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  void avisar(String texto) => messenger
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(texto)));

  final ahora = DateTime.now();
  final HuecoLibre? hueco;
  try {
    hueco = await buscarHuecoPara(ref, t, ahora: ahora);
  } catch (_) {
    avisar(kSinAgenda);
    return false;
  }
  if (hueco == null) {
    avisar(kSinHueco);
    return false;
  }
  final repo = ref.read(tareasRepositoryProvider);
  try {
    await repo.actualizar(t.id, cambiosHueco(t, hueco));
  } catch (_) {
    avisar('No pude moverla. Revisa tu conexión.');
    return false;
  }
  invalidarHub(ref);
  if (!context.mounted) return true;
  mostrarSnackbarDeshacer(
    context,
    mensaje: '«${t.titulo}» para ${fraseHueco(hueco, ahora)}',
    onUndo: () async {
      await repo.actualizar(t.id, cambiosDeshacerMover(t));
      invalidarHub(ref);
      alDeshacer?.call();
    },
  );
  return true;
}
