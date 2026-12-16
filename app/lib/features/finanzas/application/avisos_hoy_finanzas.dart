import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/comandos/fechas_es.dart' show ahoraLima;
import '../../hoy/domain/aviso_hoy.dart';
import '../domain/avisos_cargos.dart';
import '../domain/avisos_hoy_plata.dart';
import '../domain/catalogo_finanzas.dart';
import '../domain/pagos.dart';
import 'plata_prefs.dart';
import '../domain/planificacion.dart';
import '../presentation/formato_finanzas.dart';
import '../providers/movimientos_providers.dart';
import '../providers/plata_providers.dart';

/// «Lo importante hoy» de Plata para Hoy y para el resumen de la mañana:
/// pagos de hoy, de mañana y atrasados (con «Ya pagué» en un toque) y el
/// tope del mes al 80 % y al 100 %.
final avisosHoyFinanzasProvider = FutureProvider<List<AvisoHoy>>((ref) async {
  final programados = await ref.watch(programadosProvider.future);
  final deudas = await ref.watch(deudasProvider.future);
  final movs = await ref.watch(movimientosListProvider.future);
  final tope = await ref.watch(topeMesProvider.future);
  await ref.watch(cuentasFinProvider.future);
  final arbol = ref.watch(arbolCategoriasProvider);
  final ahora = ahoraLima();
  final hoy = DateTime(ahora.year, ahora.month, ahora.day);
  final pagos = pagosPrevistos(
    programados: programados,
    deudas: deudas,
    desde: hoy,
    hasta: hoy.add(const Duration(days: 1)),
    hoy: ahora,
  );
  final avisos = avisosHoyPlata(
    pagos: pagos,
    hoy: ahora,
    tope: tope == null ? null : avancePresupuesto(tope, movs, arbol, ahora),
    tarjetas: ref.watch(estadosTarjetasProvider),
    disponible: ref.watch(disponibleHoyProvider),
    soles: montoSoles,
  );
  final porId = {for (final p in pagos) idAvisoPago(p): p};
  return [
    for (final a in avisos)
      if (a.accion != null && porId[a.id] != null)
        a.copyWith(alAccionar: () => pagarDirecto(ref, porId[a.id]!, arbol))
      else
        a,
    if (ref.watch(resumenSemanaProvider) case final r?)
      AvisoHoy(
        id: r.clave,
        area: AreaAviso.plata,
        prioridad: PrioridadAviso.baja,
        titulo: 'Tu resumen de la semana',
        detalle: 'Gastaste ${montoSoles(r.gastado)}',
        ruta: 'finanzas',
      ),
    for (final c in ref.watch(avisosCargosProvider).take(2))
      avisoHoyDeCargo(
        c,
        soles: montoSoles,
        alAccionar: () async {
          if (c.tipo == TipoAvisoCargo.suscripcionNueva) {
            await ref
                .read(planificacionRepoProvider)
                .guardarProgramado(filaDeSuscripcion(c));
            ref.invalidate(programadosProvider);
          }
          await ref.read(descartesPlataProvider.notifier).descartar(c.clave);
        },
      ),
  ];
});

/// «Ya pagué» sin pantalla: registra el programado como gasto (o abona lo
/// que falta de la deuda) y refresca. Lo usan los avisos de Hoy.
Future<void> pagarDirecto(
  Ref ref,
  PagoPrevisto p,
  ArbolCategorias arbol,
) async {
  final prog = p.programado;
  if (prog != null) {
    await ref
        .read(planificacionRepoProvider)
        .registrarProgramado(
          prog,
          categoriaTexto: textoCategoriaPrincipal(
            prog.categoriaId,
            arbol,
            porDefecto: 'Otros',
          ),
        );
    ref.invalidate(programadosProvider);
    ref.invalidate(movimientosListProvider);
    return;
  }
  final d = p.deuda!;
  await ref
      .read(deudasRepoProvider)
      .abonar(
        d.id,
        monto: d.pendiente,
        fecha: ahoraLima(),
        cuentaId: d.cuentaId,
      );
  ref.invalidate(deudasProvider);
  ref.invalidate(movimientosListProvider);
}
