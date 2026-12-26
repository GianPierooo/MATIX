import 'dart:ui' show DartPluginRegistrant;

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:supabase_flutter/supabase_flutter.dart'
    show AuthClientOptions, SupabaseClient;

import '../../config.dart';
import '../notif_id.dart';
import '../notificaciones_service.dart';
import 'plan_avisos.dart';
import 'registro_avisos.dart';

/// ¿Es un botón de las notificaciones de Matix (no del push viejo)?
bool esAccionMatix(String accion) => accion.startsWith('n_');

/// Id de tarea de un payload `tarea:<id>`; `null` si no es de tarea.
String? tareaDePayload(String? payload) =>
    payload != null && payload.startsWith('tarea:')
    ? payload.substring('tarea:'.length)
    : null;

/// Marca la tarea como hecha directo en Supabase (la misma RPC que usa la
/// app). Cliente propio y efímero: funciona en el isolate de fondo, sin
/// Riverpod ni `Supabase.initialize`.
Future<bool> _completarTarea(String tareaId) async {
  if (!MatixConfig.tieneSupabase) return false;
  final db = SupabaseClient(
    MatixConfig.supabaseUrl,
    MatixConfig.supabaseAnonKey,
    authOptions: const AuthClientOptions(autoRefreshToken: false),
  );
  try {
    await db
        .rpc('completar_tarea', params: {'p_id': tareaId})
        .timeout(const Duration(seconds: 15));
    return true;
  } catch (e) {
    debugPrint('Notif: no pude completar la tarea ($e).');
    return false;
  } finally {
    await db.dispose();
  }
}

/// Marca el pago programado como hecho (la misma RPC que usa Finanzas:
/// crea el movimiento y pasa a la siguiente fecha). Cliente efímero, como
/// [_completarTarea].
Future<bool> _registrarPago(String programadoId, String fechaEsperada) async {
  if (!MatixConfig.tieneSupabase) return false;
  final db = SupabaseClient(
    MatixConfig.supabaseUrl,
    MatixConfig.supabaseAnonKey,
    authOptions: const AuthClientOptions(autoRefreshToken: false),
  );
  try {
    await db
        .rpc(
          'fin_registrar_programado',
          params: {'p_id': programadoId, 'p_fecha_esperada': fechaEsperada},
        )
        .timeout(const Duration(seconds: 15));
    return true;
  } catch (e) {
    debugPrint('Notif: no pude marcar el pago ($e).');
    return false;
  } finally {
    await db.dispose();
  }
}

/// Atiende un botón de una notificación de Matix. Nunca lanza.
///
/// - Hecho (tareas): completa la tarea en Supabase y suelta sus avisos. Si
///   no hay red, avisa con una notificación para que no se pierda.
/// - Ya pagué: solo con la app abierta y después de confirmar (ver
///   `confirmarPagoDeAviso`). Desde el fondo no anota plata.
/// - Posponer: vuelve a mostrar el mismo aviso en 10 min, 1 hora o mañana a
///   las 9:00 (Lima). En Android la opción llega en [opcion] (la elegida en
///   el botón "Posponer"); en iPhone cada opción es su propio botón.
Future<void> atenderAccionNotif({
  required String accion,
  required int? notifId,
  required String? payload,
  String? opcion,
  required bool enFondo,
  NotificacionesService? servicio,
}) async {
  try {
    if (enFondo) DartPluginRegistrant.ensureInitialized();
    final svc = servicio ?? NotificacionesService();
    await svc.inicializar();
    await RegistroAvisos.anotarAccion(notifId, accion);
    await svc.soltarInsistencia(notifId);

    if (accion == AccionNotif.hecho) {
      final tareaId = tareaDePayload(payload);
      if (tareaId == null) return;
      final ok = await _completarTarea(tareaId);
      if (ok) {
        final base = notifIdDe(tareaId);
        await svc.cancelar(base);
        await svc.cancelar(idPospuesto(base));
        await _sacarDeLosAvisosDelDia(svc, tareaId);
      } else {
        await svc.mostrarAhora(
          id: notifIdDe(tareaId),
          titulo: 'No pude marcarla como hecha',
          cuerpo: 'Parece que no hay internet. Tócala y márcala en Matix.',
          payload: payload,
        );
      }
      return;
    }

    if (accion == AccionNotif.pague) {
      final pago = pagoDePayload(payload);
      if (pago == null) return;
      if (enFondo) {
        // Un aviso viejo (de antes de pedir confirmación) con la app
        // cerrada: no se anota plata sin confirmar. Se pide abrir Matix.
        await svc.mostrarAhora(
          id: idPagoDia(pago.$1),
          titulo: 'Confirma el pago en Matix',
          cuerpo: 'Toca aquí y confírmalo. No anoto plata sin que me digas.',
          payload: payload,
          canal: CanalNotif.pagos,
        );
        return;
      }
      final ok = await _registrarPago(pago.$1, pago.$2);
      if (ok) {
        for (final id in idsPago(pago.$1)) {
          await svc.cancelar(id);
          await svc.cancelar(idPospuesto(id));
        }
      } else {
        await svc.mostrarAhora(
          id: idPagoDia(pago.$1),
          titulo: 'No pude marcar el pago',
          cuerpo: 'Parece que no hay internet. Tócala y márcalo en Finanzas.',
          payload: payload,
          canal: CanalNotif.pagos,
        );
      }
      return;
    }

    final p = posposicionDe(accion, opcion);
    if (p == null) return;
    final original = await _original(notifId, payload);
    await svc.registrar(
      solicitudPospuestaA(original, momentoPospuesto(DateTime.now(), p)),
    );
  } catch (e) {
    debugPrint('Notif: no pude atender el botón $accion ($e).');
  }
}

/// Saca la tarea hecha del aviso de la tarde, el de la noche y el cierre
/// (rehechos con la última foto), sin esperar a que abras la app.
Future<void> _sacarDeLosAvisosDelDia(
  NotificacionesService svc,
  String tareaId,
) async {
  try {
    final foto = await RegistroAvisos.leerFoto();
    if (foto == null) return;
    final tareas = conTareaHecha(foto.$1, tareaId);
    await RegistroAvisos.guardarFoto(tareas, foto.$2);
    final ahora = DateTime.now();
    await svc.reemplazarAvisos(
      idsAvisosDeTareas(),
      avisosDeTareas(
        tareas: tareas,
        prefs: await RegistroAvisos.preferencias(),
        ahora: ahora,
        ritualesPush: await RegistroAvisos.ritualesPush(),
        avisadasEnLaTarde: await RegistroAvisos.leerAvisadasTarde(ahora),
        racha: await RegistroAvisos.rachaVencidas(),
      ),
    );
  } catch (e) {
    debugPrint('Notif: no pude rehacer los avisos del día ($e).');
  }
}

/// Lo que se está posponiendo: el aviso registrado con [notifId] o, si ya
/// no está (se borró el registro), uno genérico con el mismo payload.
Future<SolicitudAviso> _original(int? notifId, String? payload) async {
  final reg = await RegistroAvisos.leer();
  return (notifId == null ? null : reg[notifId]) ??
      SolicitudAviso(
        id: notifId ?? notifIdDeNudge('pospuesto-sin-id', 0),
        canal: CanalNotif.recordatorios,
        titulo: 'Recordatorio',
        cuerpo: 'Lo pospusiste para ahora.',
        cuando: DateTime.now(),
        payload: payload,
        acciones: tareaDePayload(payload) != null
            ? AccionesAviso.tarea
            : AccionesAviso.posponer,
      );
}

/// Título del aviso [notifId] (para la hoja Posponer), o uno genérico.
Future<String> tituloDeAviso(int? notifId, String? payload) async =>
    (await _original(notifId, payload)).titulo;

/// "Posponer…" ya elegido en la hoja: vuelve a avisar en [cuando].
Future<void> posponerAvisoA({
  required int? notifId,
  required String? payload,
  required DateTime cuando,
  required NotificacionesService servicio,
}) async {
  try {
    final original = await _original(notifId, payload);
    await servicio.registrar(solicitudPospuestaA(original, cuando));
  } catch (e) {
    debugPrint('Notif: no pude posponer ($e).');
  }
}
