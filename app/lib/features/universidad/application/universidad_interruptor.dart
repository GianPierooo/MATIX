import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/notif_id.dart';
import '../../../core/notificaciones_service.dart';
import '../../../core/universidad_activa.dart';
import '../../../theme/matix_colors.dart';
import '../providers/universidad_providers.dart';

/// Enciende o apaga Universidad. Apagarla cancela los avisos locales de las
/// evaluaciones pendientes; encenderla los vuelve a programar. Los datos no
/// se tocan.
Future<void> cambiarUniversidad(WidgetRef ref, bool activa) async {
  await ref.read(universidadActivaProvider.notifier).cambiar(activa);
  try {
    final notif = ref.read(notificacionesServiceProvider);
    final evals = await ref.read(evaluacionesListProvider.future);
    final ahora = DateTime.now().toUtc();
    for (final ev in evals) {
      final nid = notifIdDe(ev.id);
      await notif.cancelar(nid);
      final r = ev.recordarEn;
      if (!activa || r == null || ev.tieneNota || r.isBefore(ahora)) continue;
      await notif.programar(
        id: nid,
        titulo: ev.titulo,
        cuerpo: '${ev.tipo.label} próxima',
        cuando: r.toLocal(),
      );
    }
  } catch (_) {
    // Los avisos son un extra: si fallan, el interruptor igual cambia.
  }
}

/// Interruptor de Más > Avanzado.
class UniversidadSwitchTile extends ConsumerWidget {
  const UniversidadSwitchTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activa = ref.watch(universidadActivaProvider);
    return SwitchListTile(
      value: activa,
      onChanged: (v) => cambiarUniversidad(ref, v),
      secondary: Icon(Icons.school_outlined, color: MatixColors.muted),
      title: const Text('Universidad'),
      subtitle: Text(
        activa
            ? 'Visible en Vida, Agenda y la búsqueda, con sus avisos.'
            : 'Oculta. Tus cursos, notas y apuntes siguen guardados.',
        style: TextStyle(fontSize: 12, color: MatixColors.muted),
      ),
    );
  }
}

/// Al abrir la app: si Universidad está apagada, cancela los avisos de
/// evaluaciones que quedaron programados de antes. Una vez por arranque.
Future<void> limpiarAvisosSiUniversidadApagada(WidgetRef ref) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(kUniversidadActiva) ?? false) return;
    final notif = ref.read(notificacionesServiceProvider);
    final evals = await ref.read(evaluacionesListProvider.future);
    for (final ev in evals) {
      await notif.cancelar(notifIdDe(ev.id));
    }
  } catch (_) {
    // Sin red o sin plugin: se intenta en el próximo arranque.
  }
}
