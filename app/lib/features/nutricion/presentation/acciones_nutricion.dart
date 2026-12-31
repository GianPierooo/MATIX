import 'package:matix/core/sonido/sonido_matix.dart';
import '../../../core/movimiento.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/comandos/fechas_es.dart';
import '../../../core/notificaciones_service.dart'
    show notificacionesServiceProvider;
import '../application/recordatorios_nutricion.dart'
    show avisarAguaHecha, avisarComidaHecha;
import '../../../core/undo_snackbar.dart';
import '../domain/motivo_error.dart';
import '../domain/atajos.dart';
import '../domain/guardada.dart';
import '../domain/recomendar_comida.dart';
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
    Tacto.exito(EfectoMatix.completado);
    refrescarDia(ref, dia);
    unawaited(avisarAguaHecha(ref.read(notificacionesServiceProvider), dia));
    if (!context.mounted) return;
    mostrarSnackbarDeshacer(
      context,
      mensaje: 'Sumé un vaso de agua ($vaso ml)',
      onUndo: (app) async {
        await repo.borrarAgua(a.id);
        refrescarDiaEn(app, dia);
      },
    );
  } catch (e) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('No pude sumar el agua. ${motivoError(e)}')),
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
  final rs = await abrirRegistrar(context, comida: c, dia: dia);
  if (rs == null || rs.isEmpty) return;
  refrescarDia(ref, dia);
  unawaited(avisarComidaHecha(ref.read(notificacionesServiceProvider), c, dia));
  if (!context.mounted) return;
  _deshacerRegistros(context, ref, rs, dia);
}

/// "Registrado: X, 600 kcal" (o "Registré 3 cosas, 900 kcal") con Deshacer.
void _deshacerRegistros(
  BuildContext context,
  WidgetRef ref,
  List<RegistroComida> rs,
  DateTime dia, {
  Future<void> Function(ProviderContainer app)? alDeshacer,
}) {
  Tacto.exito();
  final repo = ref.read(nutricionRepoProvider);
  final kcal = rs.fold<double>(0, (a, r) => a + r.macros.kcal).round();
  mostrarSnackbarDeshacer(
    context,
    mensaje: rs.length == 1
        ? 'Registrado: ${rs.single.nombre}, $kcal kcal'
        : 'Registré ${rs.length} cosas, $kcal kcal',
    onUndo: (app) async {
      await repo.borrarRegistros([for (final r in rs) r.id]);
      refrescarDiaEn(app, dia);
      await alDeshacer?.call(app);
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
    unawaited(
      avisarComidaHecha(ref.read(notificacionesServiceProvider), comida, dia),
    );
    if (!context.mounted) return;
    _deshacerRegistros(context, ref, rs, dia);
  } catch (e) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('No pude copiar. ${motivoError(e)}')),
    );
  }
}

/// Un toque en un atajo: registra al toque en [comida] del día [dia] y
/// ofrece Deshacer.
Future<void> usarAtajo(
  BuildContext context,
  WidgetRef ref, {
  required Atajo atajo,
  required Comida comida,
  required DateTime dia,
}) async {
  final repo = ref.read(nutricionRepoProvider);
  final en = instanteParaRegistro(comida, dia, DateTime.now().toUtc());
  try {
    final rs = await repo.insertarRegistros(switch (atajo) {
      AtajoRepetirAyer(:final registros) => filasCopiaDeRegistros(
        registros,
        comida: comida,
        comidoEn: en,
      ),
      AtajoGuardada(:final guardada) => filasRegistroDesdeGuardada(
        guardada,
        comida: comida,
        comidoEn: en,
      ),
      AtajoAlimento(:final alimento, :final porcion, :final cantidad) => [
        filaRegistroDesdeAlimento(
          alimento: alimento,
          porcion: porcion,
          cantidad: cantidad,
          comida: comida,
          comidoEn: en,
        ),
      ],
    });
    if (atajo is AtajoGuardada) {
      // El contador de usos solo ordena: si falla, no importa.
      try {
        await repo.sumarUsoGuardada(atajo.guardada);
        ref.invalidate(guardadasProvider);
      } catch (_) {}
    }
    refrescarDia(ref, dia);
    unawaited(
      avisarComidaHecha(ref.read(notificacionesServiceProvider), comida, dia),
    );
    if (!context.mounted) return;
    _deshacerRegistros(context, ref, rs, dia);
  } catch (e) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('No pude registrar. ${motivoError(e)}')),
    );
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
              : 'No pude guardar. ${motivoError(e)}',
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
    // Si vino de "Lo comí" del plan, ese ítem vuelve a quedar pendiente.
    var delPlan = const <String>[];
    try {
      delPlan = await repo.desmarcarPlanDeRegistro(r.id);
    } catch (_) {}
    try {
      await repo.borrarRegistro(r.id);
    } catch (_) {
      // No se borró: el plan vuelve a quedar como estaba.
      for (final id in delPlan) {
        try {
          await repo.marcarPlan(id, hecho: true, registroId: r.id);
        } catch (_) {}
      }
      rethrow;
    }
    refrescarDia(ref, dia);
    if (delPlan.isNotEmpty) ref.invalidate(planSemanaProvider);
    if (!context.mounted) return;
    mostrarSnackbarDeshacer(
      context,
      mensaje: 'Borré ${r.nombre}',
      onUndo: (app) async {
        await repo.insertarRegistro(filaDeRegistro(r));
        for (final id in delPlan) {
          await repo.marcarPlan(id, hecho: true, registroId: r.id);
        }
        refrescarDiaEn(app, dia);
        if (delPlan.isNotEmpty) app.invalidate(planSemanaProvider);
      },
    );
  } catch (e) {
    refrescarDia(ref, dia);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('No pude borrar. ${motivoError(e)}')),
    );
  }
}

/// "Lo comí" en la sugerencia: registra cada parte y cuenta que te gustó.
/// Devuelve si se guardó.
Future<bool> comerSugerencia(
  BuildContext context,
  WidgetRef ref,
  Recomendacion r,
  DateTime dia,
) async {
  final repo = ref.read(nutricionRepoProvider);
  final comida = r.momento.comida;
  try {
    final rs = await repo.insertarRegistros(
      r.filas(instanteParaRegistro(comida, dia, DateTime.now().toUtc())),
    );
    // El conteo solo ordena: si falla, la comida ya quedó.
    try {
      await repo.sumarGusto(r.combo.clave, aceptadas: 1);
      ref.invalidate(gustosComidaProvider);
    } catch (_) {}
    refrescarDia(ref, dia);
    unawaited(
      avisarComidaHecha(ref.read(notificacionesServiceProvider), comida, dia),
    );
    if (!context.mounted) return true;
    _deshacerRegistros(
      context,
      ref,
      rs,
      dia,
      alDeshacer: (app) async {
        try {
          await repo.sumarGusto(r.combo.clave, aceptadas: -1);
          app.invalidate(gustosComidaProvider);
        } catch (_) {}
      },
    );
    return true;
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No pude registrar. ${motivoError(e)}')),
      );
    }
    return false;
  }
}

/// "Dame otra": pasa a la siguiente al toque; el conteo se guarda detrás.
void pasarSugerencia(WidgetRef ref, Recomendacion r, DateTime dia) {
  final n = ref.read(pasadasHoyProvider((dia, r.momento)).notifier);
  final yaPasada = n.state.contains(r.combo.clave);
  n.state = [...n.state, r.combo.clave];
  // En la segunda vuelta no se castiga otra vez.
  if (yaPasada) return;
  unawaited(
    ref
        .read(nutricionRepoProvider)
        .sumarGusto(r.combo.clave, descartadas: 1)
        .catchError((_) {}),
  );
}
