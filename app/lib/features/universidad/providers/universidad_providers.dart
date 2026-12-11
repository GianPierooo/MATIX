import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../config.dart';
import '../../../core/notificaciones_service.dart';
import '../../../core/providers.dart';
import '../../../core/supabase/supabase_base.dart';
import '../../cursos/data/cursos_repository.dart';
import '../../cursos/domain/curso.dart';
import '../../cursos/domain/sesion_clase.dart';
import '../../evaluaciones/data/evaluaciones_repository.dart';
import '../../evaluaciones/domain/evaluacion.dart';
import '../../../core/universidad_activa.dart';

final cursosRepoProvider = Provider<CursosRepository>((ref) {
  if (MatixConfig.usaSupabase('universidad')) {
    return CursosRepositorySupabase(ref.watch(supabaseClientProvider));
  }
  return CursosRepositoryCerebro(ref.watch(matixClientProvider));
});

final evaluacionesRepoProvider = Provider<EvaluacionesRepository>((ref) {
  final notif = ref.watch(notificacionesServiceProvider);
  if (MatixConfig.usaSupabase('universidad')) {
    return EvaluacionesRepositorySupabase(
      ref.watch(supabaseClientProvider),
      notif,
    );
  }
  return EvaluacionesRepositoryCerebro(ref.watch(matixClientProvider), notif);
});

final cursosListProvider = FutureProvider<List<Curso>>(
  (ref) => ref.watch(cursosRepoProvider).listar(),
);

final sesionesClaseProvider = FutureProvider<List<SesionClase>>(
  (ref) => ref.watch(cursosRepoProvider).listarSesiones(),
);

/// Sesiones que ocurren el día `d`, ya enriquecidas con el curso.
final sesionesDelDiaProvider =
    Provider.family<List<(SesionClase, Curso?)>, DateTime>((ref, d) {
      // Universidad apagada: no hay clases en Hoy, Agenda ni el plan.
      if (!ref.watch(universidadActivaProvider)) return const [];
      final ses = ref.watch(sesionesClaseProvider).valueOrNull ?? const [];
      final cursos =
          ref.watch(cursosListProvider).valueOrNull ?? const <Curso>[];
      final cursosMap = {for (final c in cursos) c.id: c};
      final del = ses.where((s) => s.ocurreEn(d)).toList()
        ..sort((a, b) => a.horaInicio.compareTo(b.horaInicio));
      return [for (final s in del) (s, cursosMap[s.cursoId])];
    });

/// Sesiones de un curso concreto, ordenadas por día y hora.
final sesionesDeCursoProvider = Provider.family<List<SesionClase>, String>((
  ref,
  cursoId,
) {
  final ses = ref.watch(sesionesClaseProvider).valueOrNull ?? const [];
  final lista = ses.where((s) => s.cursoId == cursoId).toList()
    ..sort((a, b) {
      final d = a.diaSemana.compareTo(b.diaSemana);
      return d != 0 ? d : a.horaInicio.compareTo(b.horaInicio);
    });
  return lista;
});

final evaluacionesListProvider = FutureProvider<List<Evaluacion>>(
  (ref) => ref.watch(evaluacionesRepoProvider).listar(),
);

/// Evaluaciones de un curso concreto.
final evaluacionesDeCursoProvider =
    Provider.family<AsyncValue<List<Evaluacion>>, String>((ref, cursoId) {
      return ref.watch(evaluacionesListProvider).whenData((todas) {
        final lista = todas.where((e) => e.cursoId == cursoId).toList()
          ..sort((a, b) => a.fecha.compareTo(b.fecha));
        return lista;
      });
    });
