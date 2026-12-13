import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/tarea.dart';

/// Hooks de avisos de Tareas: el punto de enganche para quien programe los
/// avisos locales (sesión NOTIFICACIONES). Tareas NO programa notificaciones;
/// solo avisa qué cambió, después de que el cambio quedó guardado en la base.
///
/// - [alGuardar]: la tarea quedó pendiente con estos datos (creada, editada,
///   movida de día o a un hueco, reabierta, restaurada de la papelera o
///   sacada del archivo). Reprogramar sus avisos con `venceEn`, `recordarEn`
///   y `bloqueInicio`.
/// - [alQuitar]: la tarea ya no debe avisar (hecha, a la papelera, borrada
///   para siempre o archivada). Cancelar sus avisos.
///
/// Los errores de un hook nunca rompen el flujo de Tareas: el repositorio
/// los atrapa. Para engancharse, sobreescribir [avisosTareasProvider].
abstract class AvisosTareas {
  const AvisosTareas();
  Future<void> alGuardar(Tarea tarea);
  Future<void> alQuitar(String tareaId);
}

/// Por defecto no hace nada (los recordatorios llegan por push del servidor).
class AvisosTareasNulos extends AvisosTareas {
  const AvisosTareasNulos();
  @override
  Future<void> alGuardar(Tarea tarea) async {}
  @override
  Future<void> alQuitar(String tareaId) async {}
}

/// El hook activo. NOTIFICACIONES lo sobreescribe con su implementación.
final avisosTareasProvider = Provider<AvisosTareas>(
  (_) => const AvisosTareasNulos(),
);
