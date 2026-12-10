import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/comandos/fechas_es.dart';
import '../../../core/undo_snackbar.dart';
import '../domain/registro.dart';
import '../providers/nutricion_providers.dart';
import 'registrar_sheet.dart';

/// Acciones de un toque que comparten la pantalla de Nutrición y la tarjeta
/// de Inicio. Todas ofrecen "Deshacer" en vez de pedir confirmación.

/// Suma un vaso (del tamaño del perfil) al día [dia].
Future<void> agregarVaso(
    BuildContext context, WidgetRef ref, DateTime dia) async {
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
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('No pude sumar el agua: $e')),
    );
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
  final r = await abrirRegistrar(context, comida: c, dia: dia);
  if (r == null) return;
  refrescarDia(ref, dia);
  if (!context.mounted) return;
  final repo = ref.read(nutricionRepoProvider);
  mostrarSnackbarDeshacer(
    context,
    mensaje: 'Registrado: ${r.nombre}, ${r.macros.kcal.round()} kcal',
    onUndo: () async {
      await repo.borrarRegistro(r.id);
      refrescarDia(ref, dia);
    },
  );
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
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('No pude borrar: $e')),
    );
  }
}
