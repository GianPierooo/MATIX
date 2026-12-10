import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/comandos/fechas_es.dart';
import '../../../../core/hub_refresh.dart';
import '../../../../core/undo_snackbar.dart';
import '../../../../theme/matix_colors.dart';
import '../../domain/mover_tareas.dart';
import '../../domain/ordenes_tareas.dart';
import '../../domain/tarea.dart';
import '../../providers/tareas_providers.dart';

/// Mueve la tarea a hoy o mañana y ofrece deshacer. Lo usan el gesto de
/// deslizar y el rollover de Inicio.
Future<void> moverTareaConDeshacer(
  BuildContext context,
  WidgetRef ref,
  Tarea t,
  DestinoRapido destino,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final ahora = DateTime.now();
  if (yaEstaPara(t, destino, ahora)) {
    messenger
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text('Ya estaba para ${destino.etiqueta.toLowerCase()}.'),
        ),
      );
    return;
  }
  final repo = ref.read(tareasRepositoryProvider);
  final cambios = cambiosMover(t, destino, ahora);
  try {
    await repo.actualizar(t.id, cambios);
  } catch (_) {
    messenger
      ..clearSnackBars()
      ..showSnackBar(
        const SnackBar(content: Text('No pude moverla. Revisa tu conexión.')),
      );
    return;
  }
  invalidarHub(ref);
  if (!context.mounted) return;
  final nueva = DateTime.parse(cambios['vence_en'] as String);
  mostrarSnackbarDeshacer(
    context,
    mensaje:
        '«${t.titulo}» para ${fraseFecha(ahoraLima(nueva), ahoraLima(ahora))}',
    onUndo: () async {
      await repo.actualizar(t.id, cambiosDeshacerMover(t));
      invalidarHub(ref);
    },
  );
}

/// Rollover de Inicio: pasa varias a hoy de una vez, con un solo deshacer.
Future<void> moverVariasAHoy(
  BuildContext context,
  WidgetRef ref,
  List<Tarea> tareas,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final ahora = DateTime.now();
  final repo = ref.read(tareasRepositoryProvider);
  final movidas = <Tarea>[];
  try {
    for (final t in tareas) {
      if (yaEstaPara(t, DestinoRapido.hoy, ahora)) continue;
      await repo.actualizar(t.id, cambiosMover(t, DestinoRapido.hoy, ahora));
      movidas.add(t);
    }
  } catch (_) {
    messenger
      ..clearSnackBars()
      ..showSnackBar(
        const SnackBar(
          content: Text('No pude moverlas todas. Revisa tu conexión.'),
        ),
      );
  }
  invalidarHub(ref);
  if (movidas.isEmpty || !context.mounted) return;
  mostrarSnackbarDeshacer(
    context,
    mensaje: movidas.length == 1
        ? 'Pasé 1 tarea a hoy'
        : 'Pasé ${movidas.length} tareas a hoy',
    onUndo: () async {
      for (final t in movidas) {
        await repo.actualizar(t.id, cambiosDeshacerMover(t));
      }
      invalidarHub(ref);
    },
  );
}

/// Envuelve una fila de tarea: deslizar a la derecha la pasa a HOY, a la
/// izquierda a MAÑANA. La fila no desaparece; se actualiza al refrescar.
class DeslizarTarea extends ConsumerWidget {
  const DeslizarTarea({super.key, required this.tarea, required this.child});

  final Tarea tarea;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (tarea.completada) return child;
    return Dismissible(
      key: ValueKey('deslizar-${tarea.id}'),
      dismissThresholds: const {
        DismissDirection.startToEnd: 0.3,
        DismissDirection.endToStart: 0.3,
      },
      confirmDismiss: (dir) async {
        await moverTareaConDeshacer(
          context,
          ref,
          tarea,
          dir == DismissDirection.startToEnd
              ? DestinoRapido.hoy
              : DestinoRapido.manana,
        );
        return false;
      },
      background: const _Fondo(
        texto: 'Hoy',
        icono: Icons.today_outlined,
        alineacion: Alignment.centerLeft,
      ),
      secondaryBackground: const _Fondo(
        texto: 'Mañana',
        icono: Icons.east_rounded,
        alineacion: Alignment.centerRight,
      ),
      child: child,
    );
  }
}

class _Fondo extends StatelessWidget {
  const _Fondo({
    required this.texto,
    required this.icono,
    required this.alineacion,
  });

  final String texto;
  final IconData icono;
  final Alignment alineacion;

  @override
  Widget build(BuildContext context) {
    final izquierda = alineacion == Alignment.centerLeft;
    final contenido = [
      Icon(icono, color: MatixColors.accent, size: 20),
      const SizedBox(width: 6),
      Text(
        texto,
        style: TextStyle(
          color: MatixColors.accent,
          fontWeight: FontWeight.w700,
        ),
      ),
    ];
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 3),
      padding: const EdgeInsets.symmetric(horizontal: 18),
      decoration: BoxDecoration(
        color: MatixColors.accent.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
      ),
      alignment: alineacion,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: izquierda ? contenido : contenido.reversed.toList(),
      ),
    );
  }
}
