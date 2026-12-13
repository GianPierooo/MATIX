/// «Lo importante hoy» de Plata (Revision_Apartados §2): pagos que vencen
/// hoy o mañana (y los atrasados), y el tope del mes al 80 % y al 100 %.
/// Puro: el provider le pone la acción de un toque («Ya pagué»).
library;

import '../../hoy/domain/aviso_hoy.dart';
import 'pagos.dart';
import 'planificacion.dart';

/// Id estable del aviso de un pago (es también un payload que abre Pagos).
String idAvisoPago(PagoPrevisto p) => 'pago:${clavePago(p)}';

List<AvisoHoy> avisosHoyPlata({
  required List<PagoPrevisto> pagos,
  required DateTime hoy,
  AvancePresupuesto? tope,
  required String Function(double) soles,
}) {
  final h = DateTime(hoy.year, hoy.month, hoy.day);
  final manana = h.add(const Duration(days: 1));
  final out = <AvisoHoy>[];
  for (final p in pagos) {
    final String titulo;
    final int prioridad;
    if (p.atrasado) {
      titulo = '${p.nombre} está atrasado';
      prioridad = PrioridadAviso.urgente + 2;
    } else if (p.fecha == h) {
      titulo = '${p.nombre} vence hoy';
      prioridad = PrioridadAviso.urgente;
    } else if (p.fecha == manana) {
      titulo = '${p.nombre} vence mañana';
      prioridad = PrioridadAviso.alta;
    } else {
      continue;
    }
    out.add(AvisoHoy(
      id: idAvisoPago(p),
      area: AreaAviso.plata,
      prioridad: prioridad,
      titulo: titulo,
      detalle: soles(p.monto),
      accion: p.sePuedePagar ? 'Ya pagué' : null,
      ruta: 'pagos',
    ));
  }
  if (tope != null && tope.monto > 0) {
    final f = tope.fraccion;
    if (f >= 1) {
      out.add(AvisoHoy(
        id: 'plata:tope-100',
        area: AreaAviso.plata,
        prioridad: PrioridadAviso.alta,
        titulo: 'Te pasaste del tope del mes',
        detalle: '${soles(tope.gastado)} de ${soles(tope.monto)}',
        ruta: 'finanzas',
      ));
    } else if (f >= 0.8) {
      out.add(AvisoHoy(
        id: 'plata:tope-80',
        area: AreaAviso.plata,
        prioridad: PrioridadAviso.media,
        titulo: 'Llevas ${(f * 100).floor()} % de tu tope del mes',
        detalle: 'Te quedan ${soles(tope.restante)}',
        ruta: 'finanzas',
      ));
    }
  }
  return out;
}
