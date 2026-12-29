import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/comandos/fechas_es.dart' as fechas;
import '../../../core/notificaciones_service.dart';
import '../../apuntes/providers/apuntes_providers.dart';
import '../../ejercicio/providers/ejercicio_providers.dart';
import '../../eventos/providers/eventos_providers.dart';
import '../../finanzas/application/avisos_programados.dart';
import '../../finanzas/application/finanzas_chat.dart';
import '../../finanzas/application/tipo_cambio.dart';
import '../../finanzas/domain/catalogo_finanzas.dart';
import '../../finanzas/providers/movimientos_providers.dart';
import '../../metas/providers/metas_providers.dart';
import '../../nutricion/providers/nutricion_providers.dart';
import '../../proyectos/providers/proyectos_providers.dart';
import '../../sueno/providers/sueno_providers.dart';
import '../../tareas/providers/tareas_providers.dart';
import '../conversar/conversar_providers.dart';
import 'guardar_cosas.dart';

/// Plata por frases. Una sola instancia: el chat y el guardador comparten la
/// pregunta abierta ("¿cuánto fue?").
final finanzasChatProvider = Provider<FinanzasChat>(
  (ref) => FinanzasChat(
    movimientos: ref.watch(movimientosRepoProvider),
    catalogo: ref.watch(catalogoFinanzasRepoProvider),
    planificacion: ref.watch(planificacionRepoProvider),
    deudas: ref.watch(deudasRepoProvider),
    tipoCambio: () => ref.read(tipoCambioProvider).valor,
  ),
);

/// Guarda cada cosa entendida en su área (lo usan la hoja y el chat).
final guardadorCosasProvider = Provider<GuardadorCosas>((ref) {
  return GuardadorCosas(
    proponer: (c) =>
        ref.read(conversadorProvider).horasPara(c, fechas.ahoraLima()),
    tareas: ref.watch(tareasRepositoryProvider),
    eventos: ref.watch(eventosRepositoryProvider),
    movimientos: ref.watch(movimientosRepoProvider),
    nutricion: ref.watch(nutricionRepoProvider),
    crearApunte: (titulo) async {
      final repo = ref.read(apuntesRepoProvider);
      final a = await repo.crear(titulo: titulo);
      return (a.id, () => repo.borrar(a.id));
    },
    sueno: ref.watch(suenoRepositoryProvider),
    planificacion: ref.watch(planificacionRepoProvider),
    ejercicio: ref.watch(ejercicioRepoProvider),
    ponerAlarma: (h, m) => ref
        .read(alarmaNativaProvider)
        .crearEnReloj(hora: h, minuto: m, mensaje: 'Matix'),
    abrirReloj: () => ref.read(alarmaNativaProvider).abrirReloj(),
    deudaPorFrase: (f, {orden}) =>
        ref.read(finanzasChatProvider).anotarDeuda(f, orden: orden),
    metasCompra: ref.watch(metasRepoProvider),
    metas: () => ref.read(metasRepositoryProvider),
    avisarPago: (p) =>
        aplicarAvisosProgramados(ref.read(notificacionesServiceProvider), [p]),
    quitarAvisosPago: (id) =>
        cancelarAvisosProgramado(ref.read(notificacionesServiceProvider), id),
  );
});

/// Lo que ya está cargado de cada área, para ver las tarjetas en vivo.
final datosAreasYaProvider = Provider.autoDispose<DatosAreas>(
  (ref) => DatosAreas(
    arbol: ref.watch(arbolCategoriasProvider),
    cuentas: ref.watch(cuentasFinProvider).valueOrNull ?? const [],
    movimientos: ref.watch(movimientosListProvider).valueOrNull ?? const [],
    programados: ref.watch(programadosProvider).valueOrNull ?? const [],
    alimentos: ref.watch(catalogoNutricionProvider).valueOrNull ?? const [],
    vasoMl: ref.watch(perfilNutricionProvider).valueOrNull?.vasoMl ?? 250,
    tipoCambio: ref.watch(tipoCambioProvider).valor,
    noches: ref.watch(nochesSuenoProvider).valueOrNull ?? const [],
    deudas: ref.watch(deudasProvider).valueOrNull ?? const [],
    nombres: [
      for (final p in ref.watch(proyectosListProvider).valueOrNull ?? const [])
        p.nombre,
      for (final m in ref.watch(metasProvider).valueOrNull ?? const [])
        m.meta.titulo,
      for (final m in ref.watch(metasCompraProvider).valueOrNull ?? const [])
        m.nombre,
    ],
  ),
);

/// Lo que ya se sabe de cada área. Nada de esto puede frenar el guardado: lo
/// que no cargue a tiempo queda vacío.
final leerDatosAreasProvider = Provider<Future<DatosAreas> Function()>((ref) {
  Future<T?> suave<T>(Future<T> f) async {
    try {
      return await f.timeout(const Duration(seconds: 4));
    } catch (_) {
      return null;
    }
  }

  return () async {
    final (cats, cuentas, movs, prog, alim, noches, deudas, proys, (metas, compras)) = await (
      suave(ref.read(categoriasFinProvider.future)),
      suave(ref.read(cuentasFinProvider.future)),
      suave(ref.read(movimientosListProvider.future)),
      suave(ref.read(programadosProvider.future)),
      suave(ref.read(catalogoNutricionProvider.future)),
      suave(ref.read(nochesSuenoProvider.future)),
      suave(ref.read(deudasProvider.future)),
      suave(ref.read(proyectosListProvider.future)),
      (
        suave(ref.read(metasProvider.future)),
        suave(ref.read(metasCompraProvider.future)),
      ).wait,
    ).wait;
    return DatosAreas(
      arbol: ArbolCategorias(cats ?? const []),
      cuentas: cuentas ?? const [],
      movimientos: movs ?? const [],
      programados: prog ?? const [],
      alimentos: alim ?? const [],
      vasoMl: ref.read(perfilNutricionProvider).valueOrNull?.vasoMl ?? 250,
      tipoCambio: ref.read(tipoCambioProvider).valor,
      noches: noches ?? const [],
      deudas: deudas ?? const [],
      nombres: [
        for (final p in proys ?? const []) p.nombre,
        for (final m in metas ?? const []) m.meta.titulo,
        for (final m in compras ?? const []) m.nombre,
      ],
    );
  };
});
