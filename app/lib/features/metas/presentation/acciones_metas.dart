import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/error_amable.dart';
import '../../../core/hub_refresh.dart';
import '../../../core/movimiento.dart';
import '../../../core/undo_snackbar.dart';
import '../../tareas/providers/tareas_providers.dart';
import '../../idiomas/presentation/ingles_screen.dart';
import '../domain/meta.dart';
import '../domain/ritmo_metas.dart';
import '../providers/metas_providers.dart';
import 'widgets_metas.dart';

void _aviso(BuildContext context, String t) {
  final m = ScaffoldMessenger.maybeOf(context);
  m?.clearSnackBars();
  m?.showSnackBar(
    SnackBar(content: Text(t), behavior: SnackBarBehavior.floating),
  );
}

/// Registra un avance (un toque). Si con eso se cumple algo, celebra con la
/// mascota; si no, deja un "Deshacer".
Future<void> registrarAvanceMeta(
  BuildContext context,
  WidgetRef ref,
  MetaCompleta mc, {
  double cantidad = 1,
  String? nota,
}) async {
  final hoy = hoyMetas();
  final m = mc.meta;
  if (m.tipo == TipoMeta.habito &&
      mc.avances.any((a) => soloDiaMeta(a.fecha) == hoy)) {
    _aviso(context, 'Hoy ya lo marcaste. Mañana sigues.');
    return;
  }
  final repo = ref.read(metasRepositoryProvider);
  final contenedor = ProviderScope.containerOf(context, listen: false);
  Tacto.ligero();
  try {
    final id = await repo.registrarAvance(
      m.id,
      dia: hoy,
      cantidad: cantidad,
      nota: nota,
    );
    final antes = calcularRitmo(mc, hoy);
    final despues = calcularRitmo(
      MetaCompleta(m, [
        ...mc.avances,
        AvanceMeta(id: id, metaId: m.id, fecha: hoy, cantidad: cantidad),
      ], mc.pasos),
      hoy,
    );
    contenedor.invalidate(metasProvider);
    if (!context.mounted) return;
    final fiesta = celebracion(m, antes, despues);
    if (fiesta != null) {
      await mostrarCelebracionMeta(context, fiesta);
      return;
    }
    mostrarSnackbarDeshacer(
      context,
      mensaje: m.tipo == TipoMeta.habito
          ? 'Anotado: ${despues.hechasSemana} de ${m.vecesSemana} esta semana'
          : 'Anotado: ${numMeta(despues.real)} de ${numMeta(m.objetivo ?? 0)}',
      onUndo: (app) async {
        await repo.borrarAvance(id);
        app.invalidate(metasProvider);
      },
    );
  } catch (e) {
    if (context.mounted) {
      _aviso(context, 'No pude anotarlo. ${explicarError(e)}');
    }
  }
}

/// Marca o desmarca un paso de un hito; celebra si era el último.
Future<void> marcarPasoMeta(
  BuildContext context,
  WidgetRef ref,
  MetaCompleta mc,
  PasoMeta paso,
  bool hecho,
) async {
  final hoy = hoyMetas();
  final repo = ref.read(metasRepositoryProvider);
  final contenedor = ProviderScope.containerOf(context, listen: false);
  if (hecho) Tacto.ligero();
  try {
    await repo.marcarPaso(paso.id, hecho: hecho);
    contenedor.invalidate(metasProvider);
    final antes = calcularRitmo(mc, hoy);
    final despues = calcularRitmo(
      MetaCompleta(mc.meta, mc.avances, [
        for (final p in mc.pasos)
          p.id == paso.id
              ? PasoMeta(
                  id: p.id,
                  metaId: p.metaId,
                  titulo: p.titulo,
                  hecho: hecho,
                  orden: p.orden,
                  tareaId: p.tareaId,
                )
              : p,
      ]),
      hoy,
    );
    final fiesta = celebracion(mc.meta, antes, despues);
    if (fiesta != null && context.mounted) {
      await mostrarCelebracionMeta(context, fiesta);
    }
  } catch (e) {
    if (context.mounted) {
      _aviso(context, 'No pude guardar el paso. ${explicarError(e)}');
    }
  }
}

/// Pasa un paso (o el siguiente paso de la meta) a Tareas con un toque.
Future<void> pasarATareas(
  BuildContext context,
  WidgetRef ref, {
  required Meta meta,
  required String titulo,
  PasoMeta? paso,
}) async {
  final repo = ref.read(tareasRepositoryProvider);
  final metasRepo = ref.read(metasRepositoryProvider);
  final refrescarHub = invalidadorHub(context);
  final contenedor = ProviderScope.containerOf(context, listen: false);
  try {
    final t = await repo.crear(
      titulo: titulo,
      nota: 'Para tu meta: ${meta.titulo}',
    );
    if (paso != null) await metasRepo.enlazarTarea(paso.id, t.id);
    Tacto.exito();
    refrescarHub();
    contenedor.invalidate(metasProvider);
    if (!context.mounted) return;
    _aviso(context, 'Listo, ya está en Tareas.');
  } catch (e) {
    if (context.mounted) {
      _aviso(context, 'No pude pasarlo a Tareas. ${explicarError(e)}');
    }
  }
}

/// Pide una cantidad (para metas numéricas) y la registra.
Future<void> registrarCantidadMeta(
  BuildContext context,
  WidgetRef ref,
  MetaCompleta mc,
) async {
  final ctrl = TextEditingController();
  final unidad = (mc.meta.unidad ?? '').trim();
  final v = await showDialog<double>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('¿Cuánto avanzaste?'),
      content: TextField(
        controller: ctrl,
        autofocus: true,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(
          hintText: unidad.isEmpty ? 'Cantidad' : 'Cantidad de $unidad',
        ),
        onSubmitted: (s) =>
            Navigator.of(ctx).pop(double.tryParse(s.replaceAll(',', '.'))),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(
            ctx,
          ).pop(double.tryParse(ctrl.text.replaceAll(',', '.'))),
          child: const Text('Anotar'),
        ),
      ],
    ),
  );
  if (v == null || v == 0 || !context.mounted) return;
  await registrarAvanceMeta(context, ref, mc, cantidad: v);
}

/// Botón de un toque para la lista: "Hoy sí" en hábitos, "+1" en numéricas.
class BotonAvanceRapido extends ConsumerWidget {
  const BotonAvanceRapido(this.mc, {super.key});
  final MetaCompleta mc;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final m = mc.meta;
    if (!m.activa || m.tipo == TipoMeta.hito) return const SizedBox.shrink();
    final hechoHoy =
        m.tipo == TipoMeta.habito &&
        mc.avances.any((a) => soloDiaMeta(a.fecha) == hoyMetas());
    if (hechoHoy) {
      return const Chip(
        label: Text('Hoy listo'),
        visualDensity: VisualDensity.compact,
      );
    }
    final ingles = m.clave == 'ingles';
    return FilledButton.tonal(
      style: FilledButton.styleFrom(
        visualDensity: VisualDensity.compact,
        padding: const EdgeInsets.symmetric(horizontal: 14),
      ),
      onPressed: () => ingles
          ? Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const InglesScreen()),
            )
          : registrarAvanceMeta(context, ref, mc),
      child: Text(
        ingles
            ? 'Empezar'
            : m.tipo == TipoMeta.habito
            ? 'Hoy sí'
            : '+1',
      ),
    );
  }
}
