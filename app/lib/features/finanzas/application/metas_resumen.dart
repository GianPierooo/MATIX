import 'package:flutter/widgets.dart';

import '../../metas/domain/resumen_meta.dart';
import '../domain/metas.dart';
import '../domain/movimiento.dart';
import '../domain/pagos.dart';

/// Metas de compra y pagos vistos como `ResumenMeta` para "Mis metas"
/// (Vida). Puro salvo los [WidgetBuilder] que abren las pantallas.

EstadoAvanceMeta estadoAvanceDe(MetaCompra m, ProgresoMeta p) =>
    switch (p.ritmo) {
      RitmoMeta.lista || RitmoMeta.comprada => EstadoAvanceMeta.cumplida,
      RitmoMeta.archivada => EstadoAvanceMeta.pausada,
      RitmoMeta.vencida => EstadoAvanceMeta.enRiesgo,
      RitmoMeta.atrasada => EstadoAvanceMeta.atrasada,
      RitmoMeta.sinFecha => EstadoAvanceMeta.sinRitmo,
      RitmoMeta.bien =>
        p.esperadoHoy != null && m.apartado > p.esperadoHoy! * 1.1 + 0.005
            ? EstadoAvanceMeta.adelantada
            : EstadoAvanceMeta.enCamino,
    };

ResumenMeta resumenDeMetaCompra(
  MetaCompra m,
  DateTime hoy, {
  required String Function(double) soles,
  WidgetBuilder? abrir,
}) {
  final p = progresoMeta(m, hoy);
  final detalle = switch (p.ritmo) {
    RitmoMeta.comprada => 'Ya compraste ${m.nombre}.',
    RitmoMeta.lista => 'Ya juntaste los ${soles(m.monto)} para ${m.nombre}.',
    RitmoMeta.archivada => 'La dejaste en pausa con ${soles(m.apartado)} apartados.',
    _ => 'Te faltan ${soles(m.falta)} para ${m.nombre}.',
  };
  final paso = switch (p.ritmo) {
    RitmoMeta.lista => 'Cuando la compres, márcala como comprada.',
    RitmoMeta.bien || RitmoMeta.atrasada =>
      'Aparta ${soles(p.porSemana!)} esta semana.',
    RitmoMeta.vencida => 'Ponle otra fecha o sigue juntando.',
    RitmoMeta.sinFecha => 'Ponle fecha para saber cuánto apartar.',
    _ => null,
  };
  return ResumenMeta(
    id: 'compra-${m.id}',
    titulo: m.nombre,
    area: AreaMeta.finanzas,
    progreso: p.fraccion,
    estado: estadoAvanceDe(m, p),
    detalle: detalle,
    siguientePaso: paso,
    abrir: abrir,
  );
}

/// Los pagos del mes como una meta: cuántos ya registraste de los que
/// tocaban. null si este mes no hay pagos fijos.
ResumenMeta? resumenDePagosMes({
  required List<PagoPrevisto> pagos,
  required List<Movimiento> movimientos,
  required DateTime hoy,
  required String Function(double) soles,
  WidgetBuilder? abrir,
}) {
  final hechos = movimientos
      .where((m) =>
          m.programadoId != null &&
          m.fecha.year == hoy.year &&
          m.fecha.month == hoy.month)
      .length;
  final pendientes = pagos
      .where((p) =>
          p.atrasado || (p.fecha.year == hoy.year && p.fecha.month == hoy.month))
      .toList();
  final total = hechos + pendientes.length;
  if (total == 0) return null;
  final r = resumenPagosSemana(pagos, hoy);
  final EstadoAvanceMeta estado;
  final String detalle;
  if (r.nAtrasados > 0) {
    estado = EstadoAvanceMeta.enRiesgo;
    detalle = r.nAtrasados == 1
        ? 'Tienes un pago atrasado de ${soles(r.atrasado)}.'
        : 'Tienes ${r.nAtrasados} pagos atrasados, ${soles(r.atrasado)} en total.';
  } else if (pendientes.isEmpty) {
    estado = EstadoAvanceMeta.cumplida;
    detalle = 'Pagaste todo lo de este mes.';
  } else {
    estado = EstadoAvanceMeta.enCamino;
    detalle = r.nSemana == 0
        ? 'Al día. Nada que pagar hasta el domingo.'
        : 'Al día. Esta semana pagas ${soles(r.estaSemana)}.';
  }
  return ResumenMeta(
    id: 'pagos-mes',
    titulo: 'Pagos del mes',
    area: AreaMeta.finanzas,
    progreso: hechos / total,
    estado: estado,
    detalle: detalle,
    siguientePaso: pendientes.isEmpty
        ? null
        : 'Marca ${pendientes.first.nombre} cuando lo pagues.',
    abrir: abrir,
  );
}
