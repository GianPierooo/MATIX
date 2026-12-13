import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/comandos/fechas_es.dart' show ahoraLima;
import '../../../core/supabase/supabase_base.dart';
import '../data/metas_repository.dart';
import '../../hoy/domain/aviso_hoy.dart';
import '../domain/avisos_hoy_metas.dart';
import '../domain/avisos_metas.dart';
import '../domain/meta.dart';
import '../domain/resumen_meta.dart';
import '../domain/ritmo_metas.dart';
import '../../proyectos/presentation/detalle_proyecto_screen.dart';
import '../../proyectos/providers/proyectos_providers.dart';
import '../../tareas/providers/tareas_providers.dart';
import '../domain/proyectos_como_metas.dart';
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

/// Proyectos como metas (tipo "Proyecto"). Las habilidades no entran:
/// ya son metas de hábito (0091).
final resumenMetasProyectosProvider = FutureProvider<List<ResumenMeta>>((
  ref,
) async {
  final l = await ref.watch(proyectosListProvider.future);
  final ahora = DateTime.now();
  return [
    for (final p in l)
      if (!p.esSkill)
        _conRuta(
          resumenDeProyecto(
            p,
            ahora: ahora,
            siguienteTarea: p.tareaSiguienteId == null
                ? null
                : ref.watch(tareaPorIdProvider(p.tareaSiguienteId!))?.titulo,
          ),
          (_) => DetalleProyectoScreen(proyectoId: p.id),
        ),
  ];
});

ResumenMeta _conRuta(ResumenMeta r, WidgetBuilderMeta abrir) => ResumenMeta(
  id: r.id,
  titulo: r.titulo,
  area: r.area,
  progreso: r.progreso,
  estado: r.estado,
  detalle: r.detalle,
  siguientePaso: r.siguientePaso,
  abrir: abrir,
);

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
    AreaMeta.proyectos: ref.watch(resumenMetasProyectosProvider),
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

/// "Lo importante hoy" de Metas (lo junta Hoy, de REDISEÑO). Hábito que toca
/// hoy con "Hoy lo hice" en un toque; meta o proyecto en riesgo con
/// "Siguiente paso". Si los proyectos no cargan, avisa solo de las metas.
final avisosHoyMetasProvider = FutureProvider<List<AvisoHoy>>((ref) async {
  final generales = await ref.watch(metasProvider.future);
  List<ResumenMeta> proyectos;
  try {
    proyectos = await ref.watch(resumenMetasProyectosProvider.future);
  } catch (_) {
    proyectos = const [];
  }
  final repo = ref.watch(metasRepositoryProvider);
  final hoy = hoyMetas();
  return [
    for (final a in avisosHoyMetas(
      generales: generales,
      proyectos: proyectos,
      hoy: hoy,
    ))
      a.id.endsWith(':hoy')
          ? a.copyWith(
              alAccionar: () async {
                final metaId = a.id.split(':')[1];
                await repo.registrarAvance(metaId, dia: hoy);
                ref.invalidate(metasProvider);
              },
            )
          : a,
  ];
});

/// Refresca todo lo de metas tras un cambio.
void invalidarMetas(void Function(ProviderOrFamily) invalidar) {
  invalidar(metasProvider);
}
