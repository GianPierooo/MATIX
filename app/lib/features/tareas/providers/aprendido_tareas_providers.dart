import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/aprender/aprender_providers.dart';
import '../../../core/aprender/motor.dart';
import '../../../core/aprender/sabido.dart';
import '../domain/aprendido_tareas.dart';
import '../domain/tarea.dart';
import 'tareas_providers.dart';

/// Se cuenta una vez por cambio en tus tareas, no en cada tecla.
final senalesTareasProvider = Provider<List<Senal>>(
  (ref) => senalesTareas(
    ref.watch(tareasProvider).valueOrNull ?? const <Tarea>[],
  ),
);

final sabidoTareasProvider = Provider<List<Sabido>>(
  (ref) => sabidoTareas(
    ref.watch(senalesTareasProvider),
    ref.watch(tareasProvider).valueOrNull ?? const <Tarea>[],
    memoria: ref.watch(memoriaAprenderProvider),
    ahora: DateTime.now(),
  ),
);
