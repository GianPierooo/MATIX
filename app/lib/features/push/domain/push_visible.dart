import '../../../core/notif_id.dart';
import '../../../core/notificaciones/plan_avisos.dart' show idPospuesto;

/// Una notificación que el sistema muestra ahora: su id y, si el sistema lo
/// da (iPhone), su payload. En Android las locales no traen payload.
typedef NotifVisible = ({int? id, String? payload});

/// ¿El push de recordatorio de [payload] ('tarea:<id>' / 'evento:<id>') ya
/// está en pantalla como aviso local? Solo entonces no se muestra otra vez.
/// "Programado" no basta (Honor puede matar la alarma): tiene que estar a
/// la vista. Pura.
bool pushYaVisible(String? payload, Iterable<NotifVisible> visibles) {
  if (payload == null) return false;
  String? id;
  for (final p in const ['tarea:', 'evento:']) {
    if (payload.startsWith(p)) id = payload.substring(p.length);
  }
  if (id == null || id.isEmpty) return false;
  final base = notifIdDe(id);
  final ids = {base, idPospuesto(base)};
  return visibles.any((v) => v.payload == payload || ids.contains(v.id));
}
