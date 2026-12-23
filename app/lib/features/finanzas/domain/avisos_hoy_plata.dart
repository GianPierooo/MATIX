/// «Lo importante hoy» de Plata (Revision_Apartados §2): pagos que vencen
/// hoy o mañana (y los atrasados), y el tope del mes al 80 % y al 100 %.
/// Puro: el provider le pone la acción de un toque («Ya pagué»).
library;

import '../../hoy/domain/aviso_hoy.dart';
import 'disponible_hoy.dart';
import 'moneda.dart';
import 'pagos.dart';
import 'planificacion.dart';
import 'tarjetas.dart';
import '../../../core/formatos.dart';

/// Id estable del aviso de un pago (es también un payload que abre Pagos).
String idAvisoPago(PagoPrevisto p) => 'pago:${clavePago(p)}';

List<AvisoHoy> avisosHoyPlata({
  required List<PagoPrevisto> pagos,
  required DateTime hoy,
  AvancePresupuesto? tope,
  List<EstadoTarjeta> tarjetas = const [],
  DisponibleHoy? disponible,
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
    out.add(
      AvisoHoy(
        id: idAvisoPago(p),
        area: AreaAviso.plata,
        prioridad: prioridad,
        titulo: titulo,
        detalle: soles(p.monto),
        accion: p.sePuedePagar ? 'Ya pagué' : null,
        ruta: 'pagos',
      ),
    );
  }
  // Tarjetas de crédito: el pago del estado de cuenta.
  for (final t in tarjetas) {
    final v = t.vence;
    if (t.aPagar <= 0 || v == null) continue;
    final String titulo;
    final int prioridad;
    if (t.atrasada) {
      titulo = 'Tu ${t.cuenta.nombre} venció';
      prioridad = PrioridadAviso.urgente + 2;
    } else if (v == h) {
      titulo = 'Paga tu ${t.cuenta.nombre} hoy';
      prioridad = PrioridadAviso.urgente;
    } else if (v == manana) {
      titulo = 'Tu ${t.cuenta.nombre} vence mañana';
      prioridad = PrioridadAviso.alta;
    } else if (!v.isAfter(h.add(const Duration(days: 3)))) {
      titulo = 'Tu ${t.cuenta.nombre} vence en ${v.difference(h).inDays} días';
      prioridad = PrioridadAviso.media;
    } else {
      continue;
    }
    out.add(
      AvisoHoy(
        id: 'plata:tarjeta:${t.cuenta.id}:${v.year}-${v.month}-${v.day}',
        area: AreaAviso.plata,
        prioridad: prioridad,
        titulo: titulo,
        detalle: t.cuenta.moneda.esDolar
            ? 'US\$ ${numeroMatix(t.aPagar, decimales: 2)}'
            : soles(t.aPagar),
        ruta: 'finanzas',
      ),
    );
  }
  // No alcanza hasta el sueldo.
  if (disponible != null && disponible.faltaAntesDelCobro > 0) {
    out.add(
      AvisoHoy(
        id: 'plata:falta-cobro',
        area: AreaAviso.plata,
        prioridad: PrioridadAviso.alta,
        titulo:
            'Te faltan ${soles(disponible.faltaAntesDelCobro)} antes de '
            '${disponible.nombreDelCobro}',
        detalle: 'Ya conté tus pagos y tarjetas',
        ruta: 'finanzas',
      ),
    );
  }
  if (tope != null && tope.monto > 0) {
    final f = tope.fraccion;
    if (f >= 1) {
      out.add(
        AvisoHoy(
          id: 'plata:tope-100',
          area: AreaAviso.plata,
          prioridad: PrioridadAviso.alta,
          titulo: 'Te pasaste del tope del mes',
          detalle: '${soles(tope.gastado)} de ${soles(tope.monto)}',
          ruta: 'finanzas',
        ),
      );
    } else if (f >= 0.8) {
      out.add(
        AvisoHoy(
          id: 'plata:tope-80',
          area: AreaAviso.plata,
          prioridad: PrioridadAviso.media,
          titulo: 'Llevas ${(f * 100).floor()} % de tu tope del mes',
          detalle: 'Te quedan ${soles(tope.restante)}',
          ruta: 'finanzas',
        ),
      );
    }
  }
  return out;
}
