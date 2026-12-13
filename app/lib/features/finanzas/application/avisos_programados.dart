import 'package:flutter/foundation.dart';

import '../../../core/notificaciones/plan_avisos.dart';
import '../../../core/notificaciones_service.dart';
import '../domain/movimiento.dart';
import '../domain/planificacion.dart';

/// Avisos locales de los pagos programados: unos días antes (si se pidió),
/// el mismo día y, si se pasó sin marcarlo, al día siguiente, a las 9:00 de
/// Lima, en el canal Pagos y con "Ya pagué". Sin servidor: el teléfono los
/// dispara aunque la app esté cerrada. Idempotente (mismo id = reemplaza).
int idAvisoPrevio(String programadoId) => idPagoPrevio(programadoId);
int idAvisoDia(String programadoId) => idPagoDia(programadoId);

/// Lo que necesita el plan de avisos de un programado.
PagoAviso pagoAvisoDe(Programado p) => PagoAviso(
  id: p.id,
  nombre: p.nombre,
  monto: p.monto,
  fecha: DateTime.utc(
    p.proximaFecha.year,
    p.proximaFecha.month,
    p.proximaFecha.day,
  ),
  esIngreso: p.tipo.esIngreso,
  avisarDiasAntes: p.avisarDiasAntes,
  activo: p.activo,
);

/// Programa los avisos de estos pagos (antes, el día y atrasado, con "Ya
/// pagué"; ver `solicitudesPago`). Los inactivos se cancelan. Los mismos
/// avisos los mantiene el sincronizador al abrir la app, sin pasar por
/// Finanzas. [soles] se mantiene por compatibilidad.
Future<void> aplicarAvisosProgramados(
  NotificacionesService n,
  List<Programado> programados, {
  String Function(double)? soles,
}) async {
  if (kIsWeb) return;
  try {
    final ahora = DateTime.now();
    final nuevos = <SolicitudAviso>[];
    for (final p in programados) {
      if (!p.activo) {
        await cancelarAvisosProgramado(n, p.id);
        continue;
      }
      final sols = solicitudesPago(pagoAvisoDe(p), ahora);
      final ids = {for (final s in sols) s.id};
      for (final id in idsPago(p.id)) {
        if (!ids.contains(id)) await n.cancelar(id);
      }
      nuevos.addAll(sols);
    }
    if (nuevos.isNotEmpty) await n.registrarVarios(nuevos);
  } catch (_) {
    // Un aviso que no se pudo programar no debe romper la pantalla.
  }
}

Future<void> cancelarAvisosProgramado(NotificacionesService n, String id) async {
  if (kIsWeb) return;
  try {
    for (final i in idsPago(id)) {
      await n.cancelar(i);
    }
  } catch (_) {}
}
