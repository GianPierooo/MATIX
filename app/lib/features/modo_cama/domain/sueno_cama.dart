/// Lo del sueño que el Modo cama tiene en cuenta: a qué hora toca dormir
/// esta noche (la meta del plan gradual o la hora guardada) y la alarma de
/// mañana. Puro.
library;

import '../../sueno/domain/ajuste_sueno.dart' show aLasHora;
import '../../sueno/domain/horario_sueno.dart' show horaAmPm, minutoLima;

class SuenoCama {
  const SuenoCama({this.horaDormir, this.alarma});

  /// Instante en que toca acostarse esta noche (null = no se sabe).
  final DateTime? horaDormir;

  /// La alarma de mañana (null = no hay).
  final DateTime? alarma;

  /// Ya pasó la hora de dormir: no se alarga la charla. A la mañana siguiente
  /// ya no cuenta.
  bool pasada(DateTime ahora) {
    final h = horaDormir;
    return h != null && !ahora.isBefore(h) && !vieja(ahora);
  }

  /// Es de la noche anterior (el modo quedó abierto): hay que leerlo otra vez.
  bool vieja(DateTime ahora) {
    final a = alarma;
    if (a != null) return ahora.isAfter(a);
    final h = horaDormir;
    return h != null && ahora.difference(h) >= const Duration(hours: 8);
  }
}

/// Una alarma cuenta como "de mañana" si suena dentro de este rato.
const Duration kAlarmaDeManana = Duration(hours: 20);

/// La primera de [alarmas] que suena dentro de [kAlarmaDeManana].
DateTime? alarmaDeManana(List<DateTime> alarmas, DateTime ahora) {
  for (final a in alarmas) {
    if (a.isAfter(ahora)) {
      return a.difference(ahora) <= kAlarmaDeManana ? a : null;
    }
  }
  return null;
}

/// "6 am", "6:30 am".
String horaCorta(DateTime instante) => horaAmPm(minutoLima(instante));

/// Lo que se dice al preguntar por la alarma.
String textoAlarma(SuenoCama s) {
  final a = s.alarma;
  return a == null
      ? 'Mañana no tienes alarma puesta. Si quieres una, dime despiértame '
            'a las y la hora.'
      : 'Tu alarma suena mañana ${aLasHora(a)}.';
}

/// Lo que se dice al irse a dormir.
String textoBuenasNoches(SuenoCama s) {
  final a = s.alarma;
  return a == null
      ? 'Anotado. Mañana no tienes alarma. Que descanses.'
      : 'Anotado. Tu alarma suena ${aLasHora(a)}. Que descanses.';
}

const kYaEsHora =
    'Ya es tu hora de dormir. Cuando quieras, dime buenas noches.';

const _diasCama = [
  'lunes',
  'martes',
  'miércoles',
  'jueves',
  'viernes',
  'sábado',
  'domingo',
];

/// "mañana a las 6 y 30 de la mañana": día y parte del día siempre, para que
/// una hora mal entendida se note al oírla. [a] y [ahora] en hora de Lima.
String cuandoAlarma(DateTime a, DateTime ahora) {
  final hoy = DateTime(ahora.year, ahora.month, ahora.day);
  final dia = DateTime(a.year, a.month, a.day).difference(hoy).inDays;
  final cuando = switch (dia) {
    0 => 'hoy',
    1 => 'mañana ${_diasCama[a.weekday - 1]}',
    _ => 'el ${_diasCama[a.weekday - 1]}',
  };
  final h12 = a.hour % 12 == 0 ? 12 : a.hour % 12;
  final hora = a.minute == 0 ? '$h12' : '$h12 y ${a.minute}';
  final parte = switch (a.hour) {
    < 5 => 'de la madrugada',
    < 12 => 'de la mañana',
    12 => 'del mediodía',
    < 19 => 'de la tarde',
    _ => 'de la noche',
  };
  return '$cuando ${h12 == 1 ? 'a la' : 'a las'} $hora $parte';
}
