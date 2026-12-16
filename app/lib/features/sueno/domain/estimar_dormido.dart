/// A qué hora te quedaste dormido de verdad (puro).
///
/// Tocar "Me voy a dormir" marca cuándo te metes a la cama, no cuándo te
/// duermes. En Android Matix sabe (con tu permiso de "Acceso al uso") cuándo
/// usaste el teléfono. Si después de acostarte seguiste con el teléfono, te
/// dormiste poco después de soltarlo por última vez. Un vistazo a las 3 am
/// (después de un hueco largo) ya no cuenta: para entonces ya dormías.
library;

import '../../../core/comandos/fechas_es.dart' show limaAInstante;

/// Un rato usando el teléfono (desbloqueado, con una app al frente).
typedef UsoTelefono = ({DateTime inicio, DateTime fin});

/// Lo que se tarda en dormir después de soltar el teléfono (promedio adulto).
const kLatenciaSueno = Duration(minutes: 10);

/// Un hueco así sin tocar el teléfono ya es sueño.
const kHuecoDeSueno = Duration(minutes: 60);

/// Por debajo de esto no vale la pena preguntar.
const kDiferenciaMinima = Duration(minutes: 15);

/// Hora estimada en que se durmió, redondeada a 5 min. `null` si no hay nada
/// que proponer (no usó el teléfono después de acostarse, o fue un ratito).
DateTime? estimarDormido({
  required DateTime acostado,
  required DateTime despertado,
  required List<UsoTelefono> usos,
}) {
  if (!despertado.isAfter(acostado)) return null;
  final orden = [...usos]..sort((a, b) => a.inicio.compareTo(b.inicio));
  var soltado = acostado;
  for (final u in orden) {
    if (!u.fin.isAfter(acostado)) continue;
    if (!u.inicio.isBefore(despertado)) break;
    // Un hueco largo antes de este uso: ya estaba dormido.
    if (u.inicio.difference(soltado) >= kHuecoDeSueno) break;
    final fin = u.fin.isAfter(despertado) ? despertado : u.fin;
    if (fin.isAfter(soltado)) soltado = fin;
  }
  final propuesta = _redondear(soltado.add(kLatenciaSueno));
  if (propuesta.difference(acostado) < kDiferenciaMinima) return null;
  // Tiene que quedar al menos una hora de sueño: si no, el dato es raro
  // (se quedó con el teléfono hasta la mañana) y mejor no adivinar.
  if (despertado.difference(propuesta) < const Duration(hours: 1)) return null;
  return propuesta;
}

/// Cuándo soltó el teléfono según la estimación (para el texto).
DateTime soltoElTelefono(DateTime dormidoEn) =>
    dormidoEn.subtract(kLatenciaSueno);

/// El instante de una hora elegida a mano para la noche que empieza [noche]
/// (fecha de Lima): desde el mediodía es esa noche; antes, la madrugada
/// siguiente. [minutoDia] en minutos desde 00:00.
DateTime instanteDeNoche(DateTime noche, int minutoDia) {
  final dia = minutoDia >= 12 * 60 ? noche : noche.add(const Duration(days: 1));
  return limaAInstante(
    DateTime.utc(
      dia.year,
      dia.month,
      dia.day,
    ).add(Duration(minutes: minutoDia)),
  );
}

DateTime _redondear(DateTime t) {
  final u = t.toUtc();
  final min = (u.minute / 5).round() * 5;
  return DateTime.utc(
    u.year,
    u.month,
    u.day,
    u.hour,
  ).add(Duration(minutes: min));
}
