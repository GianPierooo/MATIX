import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/comandos/fechas_es.dart';
import '../../../core/undo_snackbar.dart';
import '../domain/guardada.dart';
import '../domain/registro.dart';
import '../providers/nutricion_providers.dart';
import 'registrar_sheet.dart';

/// Acciones de un toque que comparten la pantalla de Nutrición y la tarjeta
/// de Inicio. Todas ofrecen "Deshacer" en vez de pedir confirmación.

/// Suma un vaso (del tamaño del perfil) al día [dia].
Future<void> agregarVaso(
  BuildContext context,
  WidgetRef ref,
  DateTime dia,
) async {
  final repo = ref.read(nutricionRepoProvider);
  try {
    final vaso = (await ref.read(perfilNutricionProvider.future)).vasoMl;
    final en = instanteParaRegistro(Comida.snack, dia, DateTime.now().toUtc());
    final a = await repo.agregarAgua(vaso, en);
    refrescarDia(ref, dia);
    if (!context.mounted) return;
    mostrarSnackbarDeshacer(
      context,
      mensaje: 'Sumé un vaso de agua ($vaso ml)',
      onUndo: () async {
        await repo.borrarAgua(a.id);
        refrescarDia(ref, dia);
      },
    );
  } catch (e) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('No pude sumar el agua: $e')));
  }
}

/// Abre Registrar y, si se guardó algo, refresca y ofrece deshacer.
Future<void> registrarComida(
  BuildContext context,
  WidgetRef ref, {
  required DateTime dia,
  Comida? comida,
}) async {
  final c = comida ?? comidaPorHora(ahoraLima());
  final rs = await abrirRegistrar(context, comida: c, dia: dia);
  if (rs == null || rs.isEmpty) return;
  refrescarDia(ref, dia);
  if (!context.mounted) return;
  _deshacerRegistros(context, ref, rs, dia);
}

/// "Registrado: X, 600 kcal" (o "Registré 3 cosas, 900 kcal") con Deshacer.
void _deshacerRegistros(
  BuildContext context,
  WidgetRef ref,
  List<RegistroComida> rs,
  DateTime dia,
) {
  final repo = ref.read(nutricionRepoProvider);
  final kcal = rs.fold<double>(0, (a, r) => a + r.macros.kcal).round();
  mostrarSnackbarDeshacer(
    context,
    mensaje: rs.length == 1
        ? 'Registrado: ${rs.single.nombre}, $kcal kcal'
        : 'Registré ${rs.length} cosas, $kcal kcal',
    onUndo: () async {
      await repo.borrarRegistros([for (final r in rs) r.id]);
      refrescarDia(ref, dia);
    },
  );
}

/// Copia [origen] (otro día) a la comida [comida] del día [dia].
Future<void> copiarRegistros(
  BuildContext context,
  WidgetRef ref, {
  required List<RegistroComida> origen,
  required Comida comida,
  required DateTime dia,
}) async {
  try {
    final rs = await ref
        .read(nutricionRepoProvider)
        .insertarRegistros(
          filasCopiaDeRegistros(
            origen,
            comida: comida,
            comidoEn: instanteParaRegistro(comida, dia, DateTime.now().toUtc()),
          ),
        );
    refrescarDia(ref, dia);
    if (!context.mounted) return;
    _deshacerRegistros(context, ref, rs, dia);
  } catch (e) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('No pude copiar: $e')));
  }
}

/// Pide un nombre y guarda [registros] como comida guardada.
Future<void> guardarComoComida(
  BuildContext context,
  WidgetRef ref, {
  required List<RegistroComida> registros,
  required Comida comida,
}) async {
  final ctrl = TextEditingController(
    text: 'Mi ${comida.etiqueta.toLowerCase()} de siempre',
  );
  final nombre = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Guardar como comida'),
      content: TextField(
        controller: ctrl,
        autofocus: true,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(labelText: 'Nombre'),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () {
            final n = ctrl.text.trim();
            if (n.isNotEmpty) Navigator.pop(ctx, n);
          },
          child: const Text('Guardar'),
        ),
      ],
    ),
  );
  ctrl.dispose();
  if (nombre == null) return;
  try {
    await ref
        .read(nutricionRepoProvider)
        .crearGuardada(nombre: nombre, comida: comida, registros: registros);
    ref.invalidate(guardadasProvider);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Guardé «$nombre». La tienes en Registrar, '
          'pestaña Guardadas.',
        ),
      ),
    );
  } catch (e) {
    if (!context.mounted) return;
    final repetido =
        e.toString().contains('duplicate') || e.toString().contains('23505');
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          repetido
              ? 'Ya tienes una comida guardada con ese nombre.'
              : 'No pude guardar: $e',
        ),
      ),
    );
  }
}

/// Borra un registro con opción a deshacer (lo vuelve a insertar igual).
Future<void> borrarRegistroConDeshacer(
  BuildContext context,
  WidgetRef ref,
  RegistroComida r,
  DateTime dia,
) async {
  final repo = ref.read(nutricionRepoProvider);
  try {
    await repo.borrarRegistro(r.id);
    refrescarDia(ref, dia);
    if (!context.mounted) return;
    mostrarSnackbarDeshacer(
      context,
      mensaje: 'Borré ${r.nombre}',
      onUndo: () async {
        await repo.insertarRegistro(filaDeRegistro(r));
        refrescarDia(ref, dia);
      },
    );
  } catch (e) {
    refrescarDia(ref, dia);
    if (!context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('No pude borrar: $e')));
  }
}
