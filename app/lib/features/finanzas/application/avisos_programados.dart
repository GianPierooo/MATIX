import 'package:flutter/foundation.dart';

import '../../../core/notif_id.dart';
import '../../../core/notificaciones_service.dart';
import '../domain/movimiento.dart';
import '../domain/planificacion.dart';

/// Avisos locales de los pagos programados (bloque C): uno el día de aviso
/// (N días antes) y otro el mismo día, a las 9:00 de Lima. Sin servidor: el
/// teléfono los dispara aunque la app esté cerrada. Se reprograman cada vez
/// que se carga la lista (idempotente: mismo id = reemplaza).
int idAvisoPrevio(String programadoId) =>
    notifIdDeNudge('fin-programado-$programadoId', 0);
int idAvisoDia(String programadoId) =>
    notifIdDeNudge('fin-programado-$programadoId', 1);

/// Título y cuerpo del aviso (sin markdown).
(String, String) textoAviso(Programado p, {required bool elDia, required String Function(double) soles}) {
  final verbo = p.tipo.esIngreso ? 'Te toca recibir' : 'Te toca pagar';
  final cuando = elDia
      ? 'hoy'
      : p.avisarDiasAntes == 1
      ? 'mañana'
      : 'en ${p.avisarDiasAntes} días';
  return (
    '$verbo ${p.nombre} $cuando',
    '${soles(p.monto)}. Ábrelo en Finanzas y márcalo como '
        '${p.tipo.esIngreso ? 'recibido' : 'pagado'} de un toque.',
  );
}

Future<void> aplicarAvisosProgramados(
  NotificacionesService n,
  List<Programado> programados, {
  required String Function(double) soles,
}) async {
  if (kIsWeb) return;
  for (final p in programados) {
    try {
      if (!p.activo) {
        await cancelarAvisosProgramado(n, p.id);
        continue;
      }
      final dia = p.proximaFecha;
      if (p.avisarDiasAntes > 0) {
        final (t, c) = textoAviso(p, elDia: false, soles: soles);
        final f = p.diaAviso;
        await n.programar(
          id: idAvisoPrevio(p.id),
          titulo: t,
          cuerpo: c,
          cuando: DateTime(f.year, f.month, f.day, 9),
          payload: 'finanzas',
          canal: CanalNotif.finanzas,
        );
      } else {
        await n.cancelar(idAvisoPrevio(p.id));
      }
      final (t, c) = textoAviso(p, elDia: true, soles: soles);
      await n.programar(
        id: idAvisoDia(p.id),
        titulo: t,
        cuerpo: c,
        cuando: DateTime(dia.year, dia.month, dia.day, 9),
        payload: 'finanzas',
        canal: CanalNotif.finanzas,
      );
    } catch (_) {
      // Un aviso que no se pudo programar no debe romper la pantalla.
    }
  }
}

Future<void> cancelarAvisosProgramado(NotificacionesService n, String id) async {
  if (kIsWeb) return;
  try {
    await n.cancelar(idAvisoPrevio(id));
    await n.cancelar(idAvisoDia(id));
  } catch (_) {}
}
