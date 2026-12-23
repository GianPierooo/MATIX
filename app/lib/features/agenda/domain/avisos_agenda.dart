/// Avisos de la Agenda para "Lo importante hoy" (docs/Revision_Apartados.md
/// §2): un evento con hora que empieza en menos de 2 horas. Puro.
library;

import '../../../core/formatos.dart';
import '../../eventos/domain/evento.dart';
import '../../hoy/domain/aviso_hoy.dart';
import '../../hoy/domain/hoy.dart' show pared;

const ventanaAvisoAgenda = Duration(hours: 2);


/// "En 45 min", "En 1 h", "En 1 h 20 min".
String faltaTexto(Duration d) {
  final m = (d.inSeconds / 60).ceil();
  if (m < 60) return 'En $m min';
  final h = m ~/ 60;
  final r = m % 60;
  return r == 0 ? 'En $h h' : 'En $h h $r min';
}

/// Un aviso por cada evento con hora (no de día entero) que empieza en
/// `(ahora, ahora + ventana]`. [eventos] ya trae las ocurrencias de las series.
List<AvisoHoy> avisosAgenda(
  Iterable<Evento> eventos,
  DateTime ahora, {
  Duration ventana = ventanaAvisoAgenda,
}) {
  final out = <AvisoHoy>[];
  final vistos = <String>{};
  for (final e in eventos) {
    if (e.todoElDia) continue;
    final ini = e.iniciaEn;
    if (!ini.isAfter(ahora) || ini.isAfter(ahora.add(ventana))) continue;
    final id = 'agenda:${e.id}:${ini.toUtc().toIso8601String()}';
    if (!vistos.add(id)) continue;
    final falta = ini.difference(ahora);
    final lugar = (e.ubicacion ?? '').trim();
    out.add(
      AvisoHoy(
        id: id,
        area: AreaAviso.agenda,
        // Lo más cercano, más arriba.
        prioridad:
            PrioridadAviso.urgente +
            (falta <= const Duration(minutes: 30) ? 5 : 0),
        // El título solo con el nombre (a 320 px "… a las 14:23" se
        // cortaba justo en la hora); la hora va abajo, junto a lo que falta.
        titulo: e.titulo,
        detalle: [
          horaMatix(pared(ini)),
          faltaTexto(falta),
          if (lugar.isNotEmpty) lugar,
        ].join(' · '),
        accion: 'Ver',
        ruta: 'evento:${e.id}',
      ),
    );
  }
  out.sort((a, b) => b.prioridad.compareTo(a.prioridad));
  return out;
}
