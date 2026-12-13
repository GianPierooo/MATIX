import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../config.dart';
import '../../../core/notificaciones_service.dart';
import '../../../core/providers.dart';
import '../../../core/supabase/supabase_base.dart';
import '../data/archivo_tareas_repository.dart';
import '../data/avisos_tareas.dart';
import '../data/selectores_repository.dart';
import '../data/tareas_repository.dart';
import '../domain/grupos_tareas.dart';
import '../domain/selectores.dart';
import '../domain/tarea.dart';

// ───────────────────── Repositorios ───────────────────────────────────────

/// Flag de la sección (Plan_Sin_Servidor, Fase 1.2): por defecto Supabase;
/// `--dart-define MATIX_CEREBRO_SECCIONES=tareas` vuelve al cerebro.
final tareasRepositoryProvider = Provider<TareasRepository>((ref) {
  if (MatixConfig.usaSupabase('tareas')) {
    return TareasRepositorySupabase(
      ref.watch(supabaseClientProvider),
      ref.watch(notificacionesServiceProvider),
      avisos: ref.watch(avisosTareasProvider),
    );
  }
  return TareasRepositoryCerebro(
    ref.watch(matixClientProvider),
    ref.watch(notificacionesServiceProvider),
  );
});

final selectoresRepositoryProvider = Provider<SelectoresRepository>((ref) {
  if (MatixConfig.usaSupabase('tareas')) {
    return SelectoresRepositorySupabase(ref.watch(supabaseClientProvider));
  }
  return SelectoresRepositoryCerebro(ref.watch(matixClientProvider));
});

// ───────────────────── Datos remotos ──────────────────────────────────────

/// Lista cruda de tareas. El refresh manual se hace con `ref.invalidate`.
final tareasProvider = FutureProvider<List<Tarea>>((ref) async {
  final repo = ref.watch(tareasRepositoryProvider);
  return repo.listar();
});

/// Tarea por id — deriva de la lista para no hacer fetch extra.
final tareaPorIdProvider = Provider.family<Tarea?, String>((ref, id) {
  final lista = ref.watch(tareasProvider).valueOrNull ?? const <Tarea>[];
  for (final t in lista) {
    if (t.id == id) return t;
  }
  return null;
});

/// Tareas pertenecientes a un proyecto, ordenadas por vencimiento.
final tareasDeProyectoProvider = Provider.family<List<Tarea>, String>((
  ref,
  proyectoId,
) {
  final lista = ref.watch(tareasProvider).valueOrNull ?? const <Tarea>[];
  final out = lista.where((t) => t.proyectoId == proyectoId).toList()
    ..sort((a, b) {
      if (a.completada != b.completada) return a.completada ? 1 : -1;
      if (a.venceEn == null && b.venceEn == null) return 0;
      if (a.venceEn == null) return 1;
      if (b.venceEn == null) return -1;
      return a.venceEn!.compareTo(b.venceEn!);
    });
  return out;
});

/// Subtareas de UNA tarea concreta — se usa en NuevaTareaScreen.
/// El filtro se aplica en el cerebro (query `?tarea_id=`); la app
/// solo recibe las que necesita.
final subtareasDeProvider = FutureProvider.family<List<Subtarea>, String>((
  ref,
  tareaId,
) async {
  final repo = ref.watch(tareasRepositoryProvider);
  final lista = await repo.listarSubtareasDe(tareaId);
  // El cerebro ya las devuelve ordenadas por `orden` (Postgres lo hace
  // en el SELECT), pero garantizamos consistencia ante cambios futuros.
  final out = [...lista]..sort((a, b) => a.orden.compareTo(b.orden));
  return out;
});

final categoriasProvider = FutureProvider<List<CategoriaRef>>((ref) {
  return ref.watch(selectoresRepositoryProvider).categorias();
});

final cursosProvider = FutureProvider<List<CursoRef>>((ref) {
  return ref.watch(selectoresRepositoryProvider).cursos();
});

final proyectosProvider = FutureProvider<List<ProyectoRef>>((ref) {
  return ref.watch(selectoresRepositoryProvider).proyectos();
});

// ───────────────────── Vista activa y filtros ─────────────────────────────

enum VistaTareas {
  todas,
  hoy,
  proximo,
  algunDia,
  completadas,
  porCurso;

  String get label => switch (this) {
    VistaTareas.hoy => 'Hoy',
    VistaTareas.proximo => 'Próximo',
    VistaTareas.algunDia => 'Algún día',
    VistaTareas.todas => 'Todas',
    VistaTareas.completadas => 'Hechas',
    VistaTareas.porCurso => 'Por curso',
  };
}

final vistaTareasProvider = NotifierProvider<VistaTareasNotifier, VistaTareas>(
  VistaTareasNotifier.new,
);

class VistaTareasNotifier extends Notifier<VistaTareas> {
  @override
  VistaTareas build() => VistaTareas.todas;

  void set(VistaTareas v) => state = v;
}

@immutable
class FiltrosTareas {
  const FiltrosTareas({
    this.categoriaId,
    this.cursoId,
    this.proyectoId,
    this.prioridad,
    this.venceEnDias,
  });

  /// `null` = sin filtro de esa dimensión.
  final String? categoriaId;
  final String? cursoId;
  final String? proyectoId;
  final Prioridad? prioridad;
  final int? venceEnDias; // ej. 3 = "que venzan en ≤3 días"

  bool get vacio =>
      categoriaId == null &&
      cursoId == null &&
      proyectoId == null &&
      prioridad == null &&
      venceEnDias == null;

  int get activos => [
    categoriaId,
    cursoId,
    proyectoId,
    prioridad,
    venceEnDias,
  ].where((e) => e != null).length;

  FiltrosTareas copyWith({
    Object? categoriaId = _kSentinel,
    Object? cursoId = _kSentinel,
    Object? proyectoId = _kSentinel,
    Object? prioridad = _kSentinel,
    Object? venceEnDias = _kSentinel,
  }) {
    return FiltrosTareas(
      categoriaId: identical(categoriaId, _kSentinel)
          ? this.categoriaId
          : categoriaId as String?,
      cursoId: identical(cursoId, _kSentinel)
          ? this.cursoId
          : cursoId as String?,
      proyectoId: identical(proyectoId, _kSentinel)
          ? this.proyectoId
          : proyectoId as String?,
      prioridad: identical(prioridad, _kSentinel)
          ? this.prioridad
          : prioridad as Prioridad?,
      venceEnDias: identical(venceEnDias, _kSentinel)
          ? this.venceEnDias
          : venceEnDias as int?,
    );
  }

  static const _kSentinel = Object();
}

final filtrosTareasProvider =
    NotifierProvider<FiltrosTareasNotifier, FiltrosTareas>(
      FiltrosTareasNotifier.new,
    );

class FiltrosTareasNotifier extends Notifier<FiltrosTareas> {
  @override
  FiltrosTareas build() => const FiltrosTareas();

  void set(FiltrosTareas f) => state = f;
  void limpiar() => state = const FiltrosTareas();
}

// ───────────────────── Tareas filtradas (lo que la lista muestra) ────────

/// Aplica vista + filtros sobre la lista cruda, sin tocar la red.
final tareasFiltradasProvider = Provider<AsyncValue<List<Tarea>>>((ref) {
  final raw = ref.watch(tareasProvider);
  final vista = ref.watch(vistaTareasProvider);
  final f = ref.watch(filtrosTareasProvider);

  return raw.whenData((tareas) {
    final ahora = DateTime.now();
    bool toca(Tarea t, Set<CuandoToca> cuando) =>
        !t.completada && cuando.contains(cuandoToca(t, ahora));

    Iterable<Tarea> out = tareas;

    // Vista
    switch (vista) {
      // Hoy también muestra lo atrasado (resaltado), para no esconderlo.
      case VistaTareas.hoy:
        out = out.where((t) => toca(t, {CuandoToca.atrasada, CuandoToca.hoy}));
      case VistaTareas.proximo:
        out = out.where((t) => toca(t, {CuandoToca.proximo}));
      case VistaTareas.algunDia:
        out = out.where((t) => toca(t, {CuandoToca.algunDia}));
      case VistaTareas.todas:
        out = out.where((t) => !t.completada);
      case VistaTareas.completadas:
        out = out.where((t) => t.completada);
      case VistaTareas.porCurso:
        out = out.where((t) => !t.completada && t.cursoId != null);
    }

    // Filtros adicionales
    if (f.categoriaId != null) {
      out = out.where((t) => t.categoriaId == f.categoriaId);
    }
    if (f.cursoId != null) {
      out = out.where((t) => t.cursoId == f.cursoId);
    }
    if (f.proyectoId != null) {
      out = out.where((t) => t.proyectoId == f.proyectoId);
    }
    if (f.prioridad != null) {
      out = out.where((t) => t.prioridad == f.prioridad);
    }
    if (f.venceEnDias != null) {
      final limite = ahora.add(Duration(days: f.venceEnDias!));
      out = out.where((t) => t.venceEn != null && t.venceEn!.isBefore(limite));
    }

    // Orden: vencidas primero, luego por fecha de vencimiento, luego prioridad.
    final lista = out.toList()
      ..sort((a, b) {
        final av = a.estaVencida ? 0 : 1;
        final bv = b.estaVencida ? 0 : 1;
        if (av != bv) return av - bv;
        if (a.venceEn == null && b.venceEn == null) {
          return a.prioridad.index.compareTo(b.prioridad.index);
        }
        if (a.venceEn == null) return 1;
        if (b.venceEn == null) return -1;
        return a.venceEn!.compareTo(b.venceEn!);
      });
    return lista;
  });
});

// ───────────────────── Archivo (0065) ─────────────────────────────────────

/// Archivo de tareas: archivar no borra y se puede deshacer.
final archivoTareasRepositoryProvider = Provider<ArchivoTareasRepository>((
  ref,
) {
  final tareas = ref.watch(tareasRepositoryProvider);
  final sb = tareas is TareasRepositorySupabase ? tareas : null;
  return ArchivoTareasRepository(
    ref.watch(supabaseClientProvider),
    avisos: ref.watch(avisosTareasProvider),
    alArchivar: sb?.alArchivar,
    alDesarchivar: sb?.alDesarchivar,
  );
});

/// Las tareas archivadas (pantalla "Archivadas").
final tareasArchivadasProvider = FutureProvider<List<Tarea>>((ref) {
  return ref.watch(archivoTareasRepositoryProvider).listar();
});
