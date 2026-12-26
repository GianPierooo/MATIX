import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/notificaciones/plan_avisos.dart' show proximoSabado;
import '../../tareas/domain/tarea.dart';
import '../../tareas/domain/vencidas_viejas.dart';
import '../../tareas/providers/tareas_providers.dart';

/// Qué eligió Gian para las pasadas que llevan días igual.
enum SalidaVencidas { sabado, sinFecha }

/// Lo que se le pregunta. Puro, para probarlo.
({String titulo, String cuerpo}) textoDialogoSalida(List<String> titulos) {
  final n = titulos.length;
  return (
    titulo: n == 1
        ? '¿Qué hago con ${titulos.single}?'
        : '¿Qué hago con estas $n tareas?',
    cuerpo:
        'Llevan días igual. Puedo pasarlas al sábado o quitarles la fecha '
        '(se quedan en Tareas, sin vencer). Nada cambia si no eliges.',
  );
}

/// Cambios para quitarle la fecha a una tarea (sigue en Tareas).
const cambiosSinFecha = <String, dynamic>{
  'vence_en': null,
  'recordar_en': null,
  'bloque_inicio': null,
  'bloque_fin': null,
};

/// Pregunta (siempre) y, si eliges, lo hace. Devuelve cuántas cambió, qué
/// elegiste y cómo deshacerlo; null si no eligió nada.
Future<(int, SalidaVencidas, Future<void> Function())?> salidaVencidas(
  BuildContext context,
  WidgetRef ref,
) async {
  final ahora = DateTime.now();
  final todas = await ref.read(tareasProvider.future);
  final pasadas = vencidasViejas(todas, ahora, dias: 0);
  if (pasadas.isEmpty || !context.mounted) return null;
  final t = textoDialogoSalida([for (final x in pasadas) x.titulo]);
  final eleccion = await showDialog<SalidaVencidas>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(t.titulo),
      content: Text(t.cuerpo),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Ahora no'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(ctx, SalidaVencidas.sinFecha),
          child: const Text('Quitarles la fecha'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, SalidaVencidas.sabado),
          child: const Text('Pasarlas al sábado'),
        ),
      ],
    ),
  );
  if (eleccion == null) return null;
  final repo = ref.read(tareasRepositoryProvider);
  final antes = <String, Map<String, dynamic>>{};
  final sabado = proximoSabado(ahora);
  for (final x in pasadas) {
    antes[x.id] = _estado(x);
    await repo.actualizar(
      x.id,
      eleccion == SalidaVencidas.sabado
          ? cambiosReprogramar(x, sabado, ahora)
          : cambiosSinFecha,
    );
  }
  Future<void> deshacer() async {
    for (final e in antes.entries) {
      await repo.actualizar(e.key, e.value);
    }
  }

  return (pasadas.length, eleccion, deshacer);
}

Map<String, dynamic> _estado(Tarea t) => {
  'vence_en': t.venceEn?.toUtc().toIso8601String(),
  'recordar_en': t.recordarEn?.toUtc().toIso8601String(),
  'bloque_inicio': t.bloqueInicio?.toUtc().toIso8601String(),
  'bloque_fin': t.bloqueFin?.toUtc().toIso8601String(),
};
