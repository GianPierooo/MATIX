import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../config.dart';
import '../../../core/providers.dart';
import '../../../core/supabase/supabase_base.dart';
import '../data/catalogo_finanzas_repository.dart';
import '../data/deudas_repository.dart';
import '../data/movimientos_repository.dart';
import '../data/planificacion_repository.dart';
import '../domain/catalogo_finanzas.dart';
import '../domain/deudas.dart';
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

/// Deudas (0069). Solo Supabase; en modo cerebro, vacío.
final deudasRepoProvider = Provider<DeudasRepository>((ref) {
  if (MatixConfig.usaSupabase('finanzas')) {
    return DeudasRepositorySupabase(() => ref.read(supabaseClientProvider));
  }
  return const DeudasRepositoryVacio();
});

final deudasProvider = FutureProvider<List<Deuda>>(
  (ref) => ref.watch(deudasRepoProvider).listar(),
);

/// Saldos por cuenta contando movimientos Y deudas (prestar saca de la
/// cuenta; que te devuelvan mete). Vacío mientras algo carga.
final saldosCuentasProvider = Provider<Map<String, double>>((ref) {
  final cuentas = ref.watch(cuentasFinProvider).valueOrNull ?? const <Cuenta>[];
  final movs = ref.watch(movimientosListProvider).valueOrNull ?? const <Movimiento>[];
  final deudas = ref.watch(deudasProvider).valueOrNull ?? const <Deuda>[];
  return sumarAjuste(saldosPorCuenta(cuentas, movs), ajusteSaldosPorDeudas(deudas));
});
