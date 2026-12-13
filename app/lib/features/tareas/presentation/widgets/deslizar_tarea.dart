import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/comandos/fechas_es.dart';
import '../../../../core/hub_refresh.dart';
import '../../../../core/movimiento.dart';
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
  final refrescar = invalidadorHub(context);
  mostrarSnackbarDeshacer(
    context,
    mensaje:
        '«${t.titulo}» para ${fraseFecha(ahoraLima(nueva), ahoraLima(ahora))}',
    onUndo: () async {
      await repo.actualizar(t.id, cambiosDeshacerMover(t));
      refrescar();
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
  final refrescar = invalidadorHub(context);
  mostrarSnackbarDeshacer(
    context,
    mensaje: movidas.length == 1
        ? 'Pasé 1 tarea a hoy'
        : 'Pasé ${movidas.length} tareas a hoy',
    onUndo: () async {
      for (final t in movidas) {
        await repo.actualizar(t.id, cambiosDeshacerMover(t));
      }
      refrescar();
    },
  );
}

/// Completa la tarea y ofrece deshacer (el gesto a la derecha).
Future<void> completarConDeshacer(
  BuildContext context,
  WidgetRef ref,
  Tarea t,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final repo = ref.read(tareasRepositoryProvider);
  try {
    await repo.marcarCompletada(t.id, completada: true);
  } catch (_) {
    messenger
      ..clearSnackBars()
      ..showSnackBar(
        const SnackBar(content: Text('No pude marcarla. Revisa tu conexión.')),
      );
    return;
  }
  invalidarHub(ref);
  if (!context.mounted) return;
  final refrescar = invalidadorHub(context);
  mostrarSnackbarDeshacer(
    context,
    mensaje: '«${t.titulo}» hecha',
    onUndo: () async {
      await repo.marcarCompletada(t.id, completada: false);
      refrescar();
    },
  );
}

/// Pospone la tarea (el gesto a la izquierda): lo atrasado de días
/// anteriores a hoy, lo demás un día después. Con deshacer.
Future<void> posponerConDeshacer(
  BuildContext context,
  WidgetRef ref,
  Tarea t,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final ahora = DateTime.now();
  final repo = ref.read(tareasRepositoryProvider);
  final cambios = cambiosPosponer(t, ahora);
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
  // Sin 'vence_en' = solo se soltó el bloque: la entrega sigue igual.
  final venceNuevo = cambios['vence_en'] as String?;
  final nueva = venceNuevo != null ? DateTime.parse(venceNuevo) : t.venceEn!;
  final cuando = fraseFecha(ahoraLima(nueva), ahoraLima(ahora));
  final refrescar = invalidadorHub(context);
  mostrarSnackbarDeshacer(
    context,
    mensaje: venceNuevo != null
        ? '«${t.titulo}» para $cuando'
        : 'Solté el rato de «${t.titulo}»; la entrega sigue para $cuando',
    onUndo: () async {
      await repo.actualizar(t.id, cambiosDeshacerMover(t));
      refrescar();
    },
  );
}

/// Envuelve una fila de tarea: deslizar a la derecha la marca HECHA, a la
/// izquierda la POSPONE (lo atrasado va a hoy; lo demás, un día después).
/// Las dos con deshacer. La fila se actualiza al refrescar.
class DeslizarTarea extends ConsumerWidget {
  const DeslizarTarea({super.key, required this.tarea, required this.child});

  final Tarea tarea;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (tarea.completada) return child;
    final aHoy = posponeAHoy(tarea, DateTime.now());
    return Dismissible(
      key: ValueKey('deslizar-${tarea.id}'),
      dismissThresholds: const {
        DismissDirection.startToEnd: 0.3,
        DismissDirection.endToStart: 0.3,
      },
      // Un toque ligero al cruzar el umbral: se siente que "ya va".
      onUpdate: (d) {
        if (d.reached && !d.previousReached) Tacto.ligero();
      },
      confirmDismiss: (dir) async {
        if (dir == DismissDirection.startToEnd) {
          await completarConDeshacer(context, ref, tarea);
        } else {
          await posponerConDeshacer(context, ref, tarea);
        }
        return false;
      },
      background: _Fondo(
        texto: 'Hecha',
        icono: Icons.check_rounded,
        alineacion: Alignment.centerLeft,
        color: MatixColors.green,
      ),
      secondaryBackground: _Fondo(
        texto: aHoy ? 'A hoy' : 'Después',
        icono: aHoy ? Icons.today_outlined : Icons.schedule_rounded,
        alineacion: Alignment.centerRight,
        color: MatixColors.amber,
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
    required this.color,
  });

  final String texto;
  final IconData icono;
  final Alignment alineacion;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final izquierda = alineacion == Alignment.centerLeft;
    final contenido = [
      Icon(icono, color: color, size: 20),
      const SizedBox(width: 6),
      Text(
        texto,
        style: TextStyle(color: color, fontWeight: FontWeight.w700),
      ),
    ];
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 3),
      padding: const EdgeInsets.symmetric(horizontal: 18),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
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
