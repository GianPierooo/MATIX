import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../config.dart';
import '../../../core/providers.dart';
import '../../../core/supabase/supabase_base.dart';
import '../data/movimientos_repository.dart';
import '../domain/movimiento.dart';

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
