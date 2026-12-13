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
  final refrescar = invalidadorHub(context);
  mostrarSnackbarDeshacer(
    context,
    mensaje: '«${t.titulo}» para ${fraseHueco(hueco, ahora)}',
    onUndo: () async {
      await repo.actualizar(t.id, cambiosDeshacerMover(t));
      refrescar();
      alDeshacer?.call();
    },
  );
  return true;
}

/// Atrasadas "con el planificador": coloca todas en huecos libres seguidos
/// (sin pisarse ni pisar la agenda), con un solo deshacer. Las que ya no
/// caben en 7 días se quedan como estaban y se avisa cuántas.
Future<void> moverVariasAlPlanificador(
  BuildContext context,
  WidgetRef ref,
  List<Tarea> aColocar,
) async {
  final messenger = ScaffoldMessenger.of(context);
  void avisar(String texto) => messenger
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(texto)));
  if (aColocar.isEmpty) return;

  final ahora = DateTime.now();
  final List<HuecoLibre?> huecos;
  try {
    await ref.read(disponibilidadProvider.notifier).ready;
    final tareas = await ref.read(tareasProvider.future);
    final eventos = await ref.read(eventosProvider.future);
    final sesiones = ref.read(universidadActivaProvider)
        ? await ref.read(sesionesClaseProvider.future)
        : const <SesionClase>[];
    huecos = huecosSeguidos(
      ahora: ahora,
      disponibilidad: ref.read(disponibilidadProvider),
      aColocar: aColocar,
      eventos: eventos,
      sesiones: sesiones,
      tareas: tareas,
    );
  } catch (_) {
    avisar(kSinAgenda);
    return;
  }

  final repo = ref.read(tareasRepositoryProvider);
  final movidas = <Tarea>[];
  var fallo = false;
  try {
    for (var i = 0; i < aColocar.length; i++) {
      final h = huecos[i];
      if (h == null) continue;
      await repo.actualizar(aColocar[i].id, cambiosHueco(aColocar[i], h));
      movidas.add(aColocar[i]);
    }
  } catch (_) {
    fallo = true;
  }
  invalidarHub(ref);
  if (movidas.isEmpty) {
    // Si falló la red, eso es lo que hay que decir (no "no hay hueco").
    avisar(fallo ? 'No pude moverlas. Revisa tu conexión.' : kSinHueco);
    return;
  }
  if (!context.mounted) return;
  final refrescar = invalidadorHub(context);
  final sobran = aColocar.length - movidas.length;
  final base = movidas.length == 1
      ? 'Acomodé 1 tarea en tu agenda'
      : 'Acomodé ${movidas.length} tareas en tu agenda';
  mostrarSnackbarDeshacer(
    context,
    mensaje: fallo
        ? '$base. Las demás no se movieron: revisa tu conexión.'
        : sobran == 0
        ? base
        : '$base. ${sobran == 1 ? '1 no cupo' : '$sobran no cupieron'} en 7 días.',
    onUndo: () async {
      for (final t in movidas) {
        await repo.actualizar(t.id, cambiosDeshacerMover(t));
      }
      refrescar();
    },
  );
}
