import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/comandos/fechas_es.dart' show ahoraLima;
import '../../../core/supabase/supabase_base.dart';
import '../data/metas_repository.dart';
import '../domain/avisos_metas.dart';
import '../domain/meta.dart';
import '../domain/resumen_meta.dart';
import '../domain/ritmo_metas.dart';
import '../presentation/detalle_meta_screen.dart';
import 'fuentes_metas.dart';

final metasRepositoryProvider = Provider<MetasGeneralesRepository>(
  (ref) => MetasGeneralesRepository(ref.watch(supabaseClientProvider)),
);

/// Metas generales (no archivadas) con avances y pasos.
final metasProvider = FutureProvider<List<MetaCompleta>>(
  (ref) => ref.watch(metasRepositoryProvider).listar(),
);

/// Una meta por id, derivada de la lista.
final metaPorIdProvider = Provider.family<MetaCompleta?, String>((ref, id) {
  final l = ref.watch(metasProvider).valueOrNull;
  if (l == null) return null;
  for (final m in l) {
    if (m.meta.id == id) return m;
  }
  return null;
});

/// Hoy en Lima (sin hora).
DateTime hoyMetas() => soloDiaMeta(ahoraLima());

/// Las metas generales como [ResumenMeta].
final resumenMetasGeneralesProvider = FutureProvider<List<ResumenMeta>>((
  ref,
) async {
  final l = await ref.watch(metasProvider.future);
  final hoy = hoyMetas();
  return [
    for (final mc in l)
      resumirMeta(
        mc,
        hoy,
        conRuta: (r) => ResumenMeta(
          id: r.id,
          titulo: r.titulo,
          area: r.area,
          progreso: r.progreso,
          estado: r.estado,
          detalle: r.detalle,
          siguientePaso: r.siguientePaso,
          abrir: (_) => DetalleMetaScreen(metaId: mc.meta.id),
        ),
      ),
  ];
});

/// Lo que junta "Mis metas": cada área por separado, para que el fallo de una
/// no tumbe las otras.
class MetasDeTodas {
  const MetasDeTodas({
    required this.metas,
    required this.cargando,
    required this.areasConError,
  });

  /// Ordenadas con [compararPorAtraso].
  final List<ResumenMeta> metas;
  final bool cargando;
  final List<AreaMeta> areasConError;
}

final todasLasMetasProvider = Provider<MetasDeTodas>((ref) {
  final fuentes = {
    AreaMeta.general: ref.watch(resumenMetasGeneralesProvider),
    AreaMeta.finanzas: ref.watch(resumenMetasFinanzasProvider),
    AreaMeta.nutricion: ref.watch(resumenMetasNutricionProvider),
    AreaMeta.ejercicio: ref.watch(resumenMetasEjercicioProvider),
    AreaMeta.sueno: ref.watch(resumenMetasSuenoProvider),
  };
  final metas = <ResumenMeta>[];
  final errores = <AreaMeta>[];
  var cargando = false;
  fuentes.forEach((area, v) {
    if (v.hasError && !v.hasValue) {
      errores.add(area);
    } else if (v.hasValue) {
      metas.addAll(v.value!);
    } else {
      cargando = true;
    }
  });
  metas.sort(compararPorAtraso);
  return MetasDeTodas(metas: metas, cargando: cargando, areasConError: errores);
});

/// La meta que va más atrasada, para la tarjeta "Tus metas" de Hoy.
final metaMasAtrasadaProvider = Provider<ResumenMeta?>(
  (ref) => masAtrasada(ref.watch(todasLasMetasProvider).metas),
);

/// Avisos de hoy para el canal Metas (los programa NOTIFICACIONES).
final avisosMetasGeneralesProvider = FutureProvider<List<AvisoMetaGeneral>>((
  ref,
) async {
  final l = await ref.watch(metasProvider.future);
  return avisosMetasDeHoy(l, ahoraLima());
});

/// Refresca todo lo de metas tras un cambio.
void invalidarMetas(void Function(ProviderOrFamily) invalidar) {
  invalidar(metasProvider);
}
