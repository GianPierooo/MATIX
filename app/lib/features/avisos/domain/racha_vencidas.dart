/// Pone al día la racha de la lista de pasadas con lo que ya sonó
/// ([entregados]) y lo que hiciste con eso ([bitacora]). Puro.
library;

import '../../../core/comandos/fechas_es.dart' show ahoraLima;
import '../../../core/notificaciones/plan_avisos.dart';
import '../../../core/notificaciones/registro_avisos.dart' show AccionBitacora;

/// Cuánto después de sonar cuenta un toque como respuesta a ese aviso.
const kVentanaRespuesta = Duration(hours: 20);

/// La racha nueva, o la misma [r] si no sonó nada nuevo de pasadas.
RachaVencidas? rachaConEntregados(
  RachaVencidas? r,
  List<SolicitudAviso> entregados,
  List<AccionBitacora> bitacora,
  DateTime ahora,
) {
  final sonaron = [
    for (final s in entregados)
      if ((s.clave ?? '').startsWith(kClaveVencidas) &&
          !s.cuando.isAfter(ahora))
        s,
  ]..sort((a, b) => a.cuando.compareTo(b.cuando));
  var x = r;
  for (final s in sonaron) {
    final p = ahoraLima(s.cuando);
    final dia = DateTime.utc(p.year, p.month, p.day);
    if (x != null && !dia.isAfter(x.ultimo)) continue;
    final tocado = bitacora.any(
      (b) =>
          b.id == s.id &&
          !b.en.isBefore(s.cuando) &&
          b.en.isBefore(s.cuando.add(kVentanaRespuesta)),
    );
    x = rachaSiguiente(
      x,
      s.clave!.substring(kClaveVencidas.length),
      s.cuando,
      tocado: tocado,
      salida: s.payload == kPayloadSalidaVencidas,
    );
  }
  return x;
}
