import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../config.dart';
import '../../../core/providers.dart';
import '../../../core/supabase/supabase_base.dart';
import '../data/catalogo_finanzas_repository.dart';
import '../data/movimientos_repository.dart';
import '../data/planificacion_repository.dart';
import '../domain/catalogo_finanzas.dart';
import '../domain/movimiento.dart';
import '../domain/planificacion.dart';

/// Elige el repositorio: Supabase por defecto; el cerebro solo si el build
/// trae `MATIX_CEREBRO_SECCIONES=finanzas`.
final movimientosRepoProvider = Provider<MovimientosRepository>((ref) {
  if (MatixConfig.usaSupabase('finanzas')) {
    return MovimientosRepositorySupabase(() => ref.read(supabaseClientProvider));
  }
  return MovimientosRepositoryCerebro(ref.watch(matixClientProvider));
});

/// Todos los movimientos (más recientes primero). La vista de Finanzas y
/// la tarjeta de Inicio cortan esta lista por mes con los helpers puros
/// del dominio. Se invalida tras crear / editar / borrar.
final movimientosListProvider = FutureProvider<List<Movimiento>>(
  (ref) => ref.watch(movimientosRepoProvider).listar(),
);

/// Cuentas y categorías (0062). Solo Supabase; en modo cerebro, vacío.
final catalogoFinanzasRepoProvider = Provider<CatalogoFinanzasRepository>((ref) {
  if (MatixConfig.usaSupabase('finanzas')) {
    return CatalogoFinanzasRepositorySupabase(
        () => ref.read(supabaseClientProvider));
  }
  return const CatalogoFinanzasRepositoryVacio();
});

/// Todas las cuentas (también archivadas: los movimientos viejos las nombran).
final cuentasFinProvider = FutureProvider<List<Cuenta>>(
  (ref) => ref.watch(catalogoFinanzasRepoProvider).listarCuentas(),
);

/// Todas las categorías (también archivadas, por la misma razón).
final categoriasFinProvider = FutureProvider<List<CategoriaFin>>(
  (ref) => ref.watch(catalogoFinanzasRepoProvider).listarCategorias(),
);

/// Árbol de categorías listo para navegar; vacío mientras carga o si falla
/// (la UI cae al texto libre).
final arbolCategoriasProvider = Provider<ArbolCategorias>((ref) =>
    ArbolCategorias(ref.watch(categoriasFinProvider).valueOrNull ?? const []));

/// Pagos programados y presupuestos (0068). Solo Supabase; en modo cerebro,
/// vacío.
final planificacionRepoProvider = Provider<PlanificacionRepository>((ref) {
  if (MatixConfig.usaSupabase('finanzas')) {
    return PlanificacionRepositorySupabase(
        () => ref.read(supabaseClientProvider));
  }
  return const PlanificacionRepositoryVacio();
});

final programadosProvider = FutureProvider<List<Programado>>(
  (ref) => ref.watch(planificacionRepoProvider).listarProgramados(),
);

final presupuestosProvider = FutureProvider<List<Presupuesto>>(
  (ref) => ref.watch(planificacionRepoProvider).listarPresupuestos(),
);
