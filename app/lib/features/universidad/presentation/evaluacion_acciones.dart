import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../api/matix_client.dart';
import '../../../theme/matix_colors.dart';
import '../../evaluaciones/domain/evaluacion.dart';
import '../domain/resumen_universidad.dart';
import '../providers/universidad_providers.dart';
import 'nueva_evaluacion_screen.dart';

enum _Accion { nota, quitarNota, editar, borrar }

/// Acciones de una evaluación (desde Universidad o el detalle del curso):
/// poner o cambiar la nota, editar y borrar.
Future<void> mostrarAccionesEvaluacion(
  BuildContext context,
  WidgetRef ref,
  Evaluacion ev,
) async {
  final ahora = DateTime.now();
  final accion = await showModalBottomSheet<_Accion>(
    context: context,
    backgroundColor: MatixColors.cardHi,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  ev.titulo,
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: MatixColors.text,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${ev.tipo.label} · '
                  '${DateFormat("EEE d MMM HH:mm", 'es').format(ev.fecha.toLocal())}'
                  ' · ${cuandoLegible(ev.fecha, ahora)}'
                  '${ev.peso != null ? ' · ${ev.peso!.toStringAsFixed(0)}%' : ''}',
                  style: TextStyle(color: MatixColors.muted),
                ),
              ],
            ),
          ),
          ListTile(
            leading: const Icon(Icons.grade_outlined),
            title: Text(ev.tieneNota ? 'Cambiar nota' : 'Poner nota'),
            onTap: () => Navigator.pop(ctx, _Accion.nota),
          ),
          if (ev.tieneNota)
            ListTile(
              leading: const Icon(Icons.backspace_outlined),
              title: const Text('Quitar nota'),
              onTap: () => Navigator.pop(ctx, _Accion.quitarNota),
            ),
          ListTile(
            leading: const Icon(Icons.edit_outlined),
            title: const Text('Editar'),
            onTap: () => Navigator.pop(ctx, _Accion.editar),
          ),
          ListTile(
            leading: Icon(Icons.delete_outline, color: MatixColors.red),
            title: Text('Borrar', style: TextStyle(color: MatixColors.red)),
            onTap: () => Navigator.pop(ctx, _Accion.borrar),
          ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
  if (accion == null || !context.mounted) return;

  final repo = ref.read(evaluacionesRepoProvider);
  Future<void> guardar(Future<void> Function() op) async {
    try {
      await op();
    } on MatixApiException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
    ref.invalidate(evaluacionesListProvider);
  }

  switch (accion) {
    case _Accion.nota:
      final nota = await pedirNota(context, ev);
      if (nota == null || !context.mounted) return;
      await guardar(() => repo.actualizar(ev.id, {'nota_obtenida': nota}));
    case _Accion.quitarNota:
      await guardar(() => repo.actualizar(ev.id, {'nota_obtenida': null}));
    case _Accion.editar:
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) =>
              NuevaEvaluacionScreen(cursoId: ev.cursoId, evaluacion: ev),
        ),
      );
    case _Accion.borrar:
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Borrar evaluación'),
          content: Text('Se borra «${ev.titulo}». No se puede deshacer.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: MatixColors.red),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Borrar'),
            ),
          ],
        ),
      );
      if (ok != true || !context.mounted) return;
      await guardar(() => repo.borrar(ev.id));
  }
}

/// Pide la nota con un teclado numérico. Devuelve `null` si cancela.
Future<double?> pedirNota(BuildContext context, Evaluacion ev) {
  final maxima = (ev.notaMaxima == null || ev.notaMaxima == 0)
      ? 20.0
      : ev.notaMaxima!;
  final ctrl = TextEditingController(
    text: ev.notaObtenida == null
        ? ''
        : (ev.notaObtenida! % 1 == 0
              ? ev.notaObtenida!.toStringAsFixed(0)
              : ev.notaObtenida!.toString()),
  );
  String? error;
  return showDialog<double>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) {
        void aceptar() {
          final v = parsearNota(ctrl.text, maxima: maxima);
          if (v == null) {
            setState(
              () => error =
                  'Escribe una nota entre 0 y ${maxima.toStringAsFixed(0)}.',
            );
            return;
          }
          Navigator.pop(ctx, v);
        }

        return AlertDialog(
          title: Text('Nota de ${ev.titulo}'),
          content: TextField(
            controller: ctrl,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              suffixText: '/ ${maxima.toStringAsFixed(0)}',
              errorText: error,
            ),
            onSubmitted: (_) => aceptar(),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancelar'),
            ),
            FilledButton(onPressed: aceptar, child: const Text('Guardar')),
          ],
        );
      },
    ),
  );
}
