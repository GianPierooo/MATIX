import '../../../core/comandos/fechas_es.dart';
import 'tarea.dart';

/// Lógica pura de la revisión de vencidas viejas (sin red ni widgets).
///
/// Una tarea es "vieja" si sigue pendiente y su plazo efectivo venció hace
/// más de [kDiasVieja] días. En Inicio no se listan una por una: van en una
/// sola fila que abre la revisión.

const kDiasVieja = 30;

/// Umbrales que ofrece "Archivar todas las de más de X días".
const kOpcionesArchivar = [30, 60, 90, 180];

bool esVencidaVieja(Tarea t, DateTime ahora, {int dias = kDiasVieja}) {
  final p = t.plazoEfectivo;
  if (t.completada || p == null) return false;
  return p.isBefore(ahora.subtract(Duration(days: dias)));
}

/// Las vencidas de más de [dias] días, la más vieja primero.
List<Tarea> vencidasViejas(
  List<Tarea> todas,
  DateTime ahora, {
  int dias = kDiasVieja,
}) {
  return todas.where((t) => esVencidaVieja(t, ahora, dias: dias)).toList()
    ..sort((a, b) => a.plazoEfectivo!.compareTo(b.plazoEfectivo!));
}

/// Días de calendario (en Lima) desde que venció. 0 si no venció.
int diasVencida(Tarea t, DateTime ahora) {
  final p = t.plazoEfectivo;
  if (p == null) return 0;
  final a = ahoraLima(ahora);
  final v = ahoraLima(p);
  final d = DateTime.utc(a.year, a.month, a.day)
      .difference(DateTime.utc(v.year, v.month, v.day))
      .inDays;
  return d < 0 ? 0 : d;
}

/// "Venció hace 3 días", "Venció hace unos 6 meses".
String fraseVencida(int dias) {
  if (dias <= 0) return 'Venció hoy';
  if (dias == 1) return 'Venció ayer';
  if (dias < 60) return 'Venció hace $dias días';
  final meses = (dias / 30).round();
  return 'Venció hace unos $meses meses';
}

/// Nuevo plazo al reprogramar una tarea al día [dia] (fecha de pared de
/// Lima; solo importan año, mes y día).
///
/// Conserva la hora de Lima del vencimiento original. Si con esa hora el
/// plazo ya pasó (reprogramar "a hoy" una tarea de las 9 a. m. a las 5 p. m.),
/// la deja para las 11:59 p. m. de ese día. El recordatorio se mueve lo
/// mismo que el vencimiento; si así quedaría en el pasado, se quita.
({DateTime venceEn, DateTime? recordarEn}) reprogramarA(
  Tarea t,
  DateTime dia,
  DateTime ahora,
) {
  final original = t.venceEn ?? t.plazoEfectivo;
  final hora = original == null ? null : ahoraLima(original);
  var pared = DateTime.utc(
    dia.year,
    dia.month,
    dia.day,
    hora?.hour ?? 23,
    hora?.minute ?? 59,
  );
  var vence = limaAInstante(pared);
  if (!vence.isAfter(ahora)) {
    pared = DateTime.utc(dia.year, dia.month, dia.day, 23, 59);
    vence = limaAInstante(pared);
  }
  DateTime? recordar;
  final r = t.recordarEn;
  if (r != null && original != null) {
    final movido = r.add(vence.difference(original));
    if (movido.isAfter(ahora)) recordar = movido;
  }
  return (venceEn: vence, recordarEn: recordar);
}

/// Cambios para `TareasRepository.actualizar` al reprogramar. Quita el
/// bloque del plan del día viejo: si no, el plazo efectivo seguiría vencido.
Map<String, dynamic> cambiosReprogramar(
  Tarea t,
  DateTime dia,
  DateTime ahora,
) {
  final r = reprogramarA(t, dia, ahora);
  return {
    'vence_en': r.venceEn.toUtc().toIso8601String(),
    'recordar_en': r.recordarEn?.toUtc().toIso8601String(),
    'bloque_inicio': null,
    'bloque_fin': null,
  };
}
