import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../config.dart';
import '../../../core/comandos/fechas_es.dart' show ahoraLima;
import '../../../core/providers.dart';
import '../../../core/supabase/supabase_base.dart';
import '../application/tipo_cambio.dart';
import '../data/catalogo_finanzas_repository.dart';
import '../data/deudas_repository.dart';
import '../data/metas_repository.dart';
import '../data/movimientos_repository.dart';
import '../data/planificacion_repository.dart';
import '../domain/catalogo_finanzas.dart';
import '../domain/deudas.dart';
import '../domain/metas.dart';
import '../domain/movimiento.dart';
import '../domain/pagos.dart';
import '../domain/planificacion.dart';
import '../presentation/formato_finanzas.dart';

/// Elige el repositorio: Supabase por defecto; el cerebro solo si el build
/// trae `MATIX_CEREBRO_SECCIONES=finanzas`.
final movimientosRepoProvider = Provider<MovimientosRepository>((ref) {
  if (MatixConfig.usaSupabase('finanzas')) {
    return MovimientosRepositorySupabase(
      () => ref.read(supabaseClientProvider),
    );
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
final catalogoFinanzasRepoProvider = Provider<CatalogoFinanzasRepository>((
  ref,
) {
  if (MatixConfig.usaSupabase('finanzas')) {
    return CatalogoFinanzasRepositorySupabase(
      () => ref.read(supabaseClientProvider),
    );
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
final arbolCategoriasProvider = Provider<ArbolCategorias>(
  (ref) =>
      ArbolCategorias(ref.watch(categoriasFinProvider).valueOrNull ?? const []),
);

/// Pagos programados y presupuestos (0068). Solo Supabase; en modo cerebro,
/// vacío.
final planificacionRepoProvider = Provider<PlanificacionRepository>((ref) {
  if (MatixConfig.usaSupabase('finanzas')) {
    return PlanificacionRepositorySupabase(
      () => ref.read(supabaseClientProvider),
    );
  }
  return const PlanificacionRepositoryVacio();
});

final programadosProvider = FutureProvider<List<Programado>>(
  (ref) => ref.watch(planificacionRepoProvider).listarProgramados(),
);

final presupuestosProvider = FutureProvider<List<Presupuesto>>(
  (ref) => ref.watch(planificacionRepoProvider).listarPresupuestos(),
);

/// Tope general del mes (0071): un presupuesto sin categoría que cuenta
/// todo el gasto. null si Gian no se puso uno.
final topeMesProvider = FutureProvider<Presupuesto?>(
  (ref) => ref.watch(planificacionRepoProvider).topeMes(),
);

/// Presupuestos por categoría + el tope del mes, para los avisos de tope.
final todosLosTopesProvider = Provider<List<Presupuesto>>((ref) {
  final tope = ref.watch(topeMesProvider).valueOrNull;
  return [?tope, ...?ref.watch(presupuestosProvider).valueOrNull];
});

/// Topes en 80 % o más ahora mismo (el más grave primero). Lógica lista para
/// Notificaciones: avisar una vez por `AvisoTope.clave`.
final avisosTopeProvider = Provider<List<AvisoTope>>((ref) {
  final movs = ref.watch(movimientosListProvider).valueOrNull ?? const [];
  return avisosTope(
    ref.watch(todosLosTopesProvider),
    movs,
    ref.watch(arbolCategoriasProvider),
    ahoraLima(),
    soles: montoSoles,
  );
});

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
  final movs =
      ref.watch(movimientosListProvider).valueOrNull ?? const <Movimiento>[];
  final deudas = ref.watch(deudasProvider).valueOrNull ?? const <Deuda>[];
  return sumarAjuste(
    saldosPorCuenta(cuentas, movs),
    ajusteSaldosPorDeudas(deudas),
  );
});

/// Saldos por cuenta pasados a soles (las cuentas en dólares por el tipo de
/// cambio de hoy). Para sumar totales, el «Hoy puedes gastar» y las metas;
/// para mostrar una cuenta se usa [saldosCuentasProvider], en su moneda.
final saldosSolesProvider = Provider<Map<String, double>>((ref) {
  final cuentas = ref.watch(cuentasFinProvider).valueOrNull ?? const <Cuenta>[];
  return saldosEnSoles(
    ref.watch(saldosCuentasProvider),
    monedasPorCuenta(cuentas),
    ref.watch(tipoCambioProvider).valor,
  );
});

/// Si tienes alguna cuenta activa en dólares (para mostrar el tipo de cambio).
final usaDolaresProvider = Provider<bool>((ref) {
  final cuentas = ref.watch(cuentasFinProvider).valueOrNull ?? const <Cuenta>[];
  return cuentas.any((c) => !c.archivada && c.moneda.esDolar);
});

/// Metas de compra (0080). Solo Supabase; en modo cerebro, vacío.
final metasRepoProvider = Provider<MetasRepository>((ref) {
  if (MatixConfig.usaSupabase('finanzas')) {
    return MetasRepositorySupabase(() => ref.read(supabaseClientProvider));
  }
  return const MetasRepositoryVacio();
});

/// Todas las metas con sus aportes (activas primero).
final metasCompraProvider = FutureProvider<List<MetaCompra>>(
  (ref) => ref.watch(metasRepoProvider).listar(),
);

/// Cuánto hay apartado para metas en cada cuenta. Reserva dentro del saldo:
/// NO se resta de [saldosCuentasProvider] (la plata sigue ahí).
final apartadoCuentasProvider = Provider<Map<String, double>>((ref) =>
    apartadoPorCuenta(ref.watch(metasCompraProvider).valueOrNull ?? const []));

/// Lo apartado en metas sin cuenta: se resta del «Hoy puedes gastar».
final apartadoSinCuentaProvider = Provider<double>((ref) =>
    apartadoSinCuenta(ref.watch(metasCompraProvider).valueOrNull ?? const []));

/// Avisos de metas de hoy («vas bien», «te atrasaste», «ya juntaste», «se
/// pasó la fecha»). Para Notificaciones: avisar una vez por `clave`.
final avisosMetasProvider = Provider<List<AvisoMeta>>((ref) => avisosMetas(
      ref.watch(metasCompraProvider).valueOrNull ?? const [],
      ahoraLima(),
      soles: montoSoles,
    ));

/// Pagos por hacer de este mes y el siguiente, con todos los atrasados
/// (programados de gasto + deudas que debes con vencimiento).
final pagosPrevistosProvider = Provider<List<PagoPrevisto>>((ref) {
  final hoy = ahoraLima();
  return pagosPrevistos(
    programados: ref.watch(programadosProvider).valueOrNull ?? const [],
    deudas: ref.watch(deudasProvider).valueOrNull ?? const [],
    desde: DateTime(hoy.year, hoy.month, 1),
    hasta: DateTime(hoy.year, hoy.month + 2, 0),
    hoy: hoy,
  );
});

/// Avisos de deudas que vencen (los programados ya avisan solos). Para
/// Notificaciones: programar cada uno en `cuando`, una vez por `clave`.
final avisosDeudasProvider = Provider<List<AvisoPago>>((ref) =>
    avisosDeudasPorVencer(
      ref.watch(deudasProvider).valueOrNull ?? const [],
      ahoraLima(),
      soles: montoSoles,
    ));
