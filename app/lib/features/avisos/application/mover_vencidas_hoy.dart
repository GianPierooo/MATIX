import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/comandos/fechas_es.dart';
import '../../tareas/domain/tarea.dart';
import '../../tareas/domain/vencidas_viejas.dart';
import '../../tareas/providers/tareas_providers.dart';

/// Botón "Mover a hoy" del aviso de atrasadas: pasa a hoy (hora de Lima)
/// todo lo que quedó sin hacer, conservando la hora de cada una (o 23:59 si
/// esa hora ya pasó). Devuelve cuántas movió y cómo deshacerlo.
Future<(int, Future<void> Function())> moverVencidasAHoy(WidgetRef ref) async {
  final repo = ref.read(tareasRepositoryProvider);
  final ahora = DateTime.now();
  final todas = await ref.read(tareasProvider.future);
  final atrasadas = vencidasViejas(todas, ahora, dias: 0);
  final hoy = ahoraLima(ahora);
  final dia = DateTime.utc(hoy.year, hoy.month, hoy.day);
  final antes = <String, Map<String, dynamic>>{};
  for (final t in atrasadas) {
    antes[t.id] = _estado(t);
    await repo.actualizar(t.id, cambiosReprogramar(t, dia, ahora));
  }
  Future<void> deshacer() async {
    for (final e in antes.entries) {
      await repo.actualizar(e.key, e.value);
    }
  }

  return (atrasadas.length, deshacer);
}

Map<String, dynamic> _estado(Tarea t) => {
  'vence_en': t.venceEn?.toUtc().toIso8601String(),
  'recordar_en': t.recordarEn?.toUtc().toIso8601String(),
  'bloque_inicio': t.bloqueInicio?.toUtc().toIso8601String(),
  'bloque_fin': t.bloqueFin?.toUtc().toIso8601String(),
};
