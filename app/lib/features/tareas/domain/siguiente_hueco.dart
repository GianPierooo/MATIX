import '../../../core/comandos/fechas_es.dart';
import '../../cursos/domain/sesion_clase.dart';
import '../../eventos/domain/evento.dart';
import '../../eventos/domain/recurrencia.dart';
import '../../planificador/domain/disponibilidad.dart';
import 'tarea.dart';

/// El planificador local (Fase 5): busca el siguiente hueco libre de tu
/// agenda para una tarea que quedó sin hacer. Sin IA ni servidor.
///
/// Port de `rollover.buscar_hueco` + `horario.ventanas_libres` del cerebro.
/// Cada día se arma con tu disponibilidad (Ajustes, por día de la semana),
/// y se le resta lo que ya está ocupado: eventos del calendario (también los
/// recurrentes), el horario de clases y las otras tareas con hora. Todo en
/// hora de pared de Lima, en minutos desde la medianoche. Lógica pura.

/// Cuánto tiempo se reserva para una tarea (el cerebro usaba 20).
const kDuracionHuecoMin = 30;

/// Margen alrededor de cada compromiso, para no quedar pegado.
const kBufferHuecoMin = 10;

/// Hasta cuántos días hacia adelante se busca (como el cerebro).
const kHorizonteHuecoDias = 7;

/// Un tramo del día en minutos desde la medianoche de Lima: [ini, fin).
class Franja {
  const Franja(this.ini, this.fin);
  final int ini;
  final int fin;
  int get dur => fin - ini;

  @override
  bool operator ==(Object other) =>
      other is Franja && other.ini == ini && other.fin == fin;
  @override
  int get hashCode => Object.hash(ini, fin);
  @override
  String toString() => 'Franja($ini, $fin)';
}

/// El hueco elegido, en hora de pared de Lima.
class HuecoLibre {
  const HuecoLibre(this.inicio, this.fin);
  final DateTime inicio;
  final DateTime fin;

  DateTime get inicioInstante => limaAInstante(inicio);
  DateTime get finInstante => limaAInstante(fin);
}

int _min(DateTime pared) => pared.hour * 60 + pared.minute;

bool _mismoDia(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// "HH:MM[:SS]" → minutos; null si no se entiende.
int? hhmmAMin(String s) {
  final p = s.trim().split(':');
  if (p.length < 2) return null;
  final h = int.tryParse(p[0]);
  final m = int.tryParse(p[1]);
  if (h == null || m == null) return null;
  return h * 60 + m;
}

/// Lo ocupado del día [dia] (fecha de Lima): eventos con hora, clases y
/// otras tareas pendientes con hora (menos [excluirTareaId]).
List<Franja> ocupadosDelDia(
  DateTime dia, {
  List<Evento> eventos = const [],
  List<SesionClase> sesiones = const [],
  List<Tarea> tareas = const [],
  String? excluirTareaId,
}) {
  final out = <Franja>[];
  final diaLocal = DateTime(dia.year, dia.month, dia.day);

  for (final e in eventos) {
    if (e.todoElDia) continue;
    final ini = ahoraLima(e.iniciaEn);
    final durMin = e.terminaEn == null
        ? 60
        : e.terminaEn!.difference(e.iniciaEn).inMinutes;
    final dur = durMin <= 0 ? 60 : durMin;
    final inicios = <DateTime>[];
    final regla = e.regla;
    if (regla == null) {
      if (_mismoDia(ini, dia)) inicios.add(ini);
    } else {
      inicios.addAll(
        ocurrenciasEnDia(
          regla: regla,
          inicioSerie: DateTime(
            ini.year,
            ini.month,
            ini.day,
            ini.hour,
            ini.minute,
          ),
          dia: diaLocal,
        ),
      );
    }
    for (final o in inicios) {
      final a = _min(o);
      out.add(Franja(a, a + dur));
    }
  }

  for (final s in sesiones) {
    if (s.diaSemana != dia.weekday - 1) continue;
    final a = hhmmAMin(s.horaInicio);
    final b = hhmmAMin(s.horaFin);
    if (a == null || b == null || b <= a) continue;
    out.add(Franja(a, b));
  }

  for (final t in tareas) {
    if (t.completada || t.id == excluirTareaId) continue;
    final p = t.plazoEfectivo;
    if (p == null) continue;
    final fin = ahoraLima(p);
    if (!_mismoDia(fin, dia)) continue;
    // Sin hora real (fin del día o medianoche) no ocupa una franja.
    final m = _min(fin);
    if (m == 23 * 60 + 59 || m == 0) continue;
    final bi = t.bloqueInicio;
    final ini = bi != null && t.bloqueFin != null
        ? _min(ahoraLima(bi))
        : m - kDuracionHuecoMin;
    out.add(Franja(ini < 0 ? 0 : ini, m));
  }

  out.sort((a, b) => a.ini.compareTo(b.ini));
  return out;
}

/// Junta lo ocupado con su margen a cada lado y fusiona lo que se pisa.
List<Franja> fusionarOcupados(List<Franja> ocupados, {int buffer = 0}) {
  final r =
      [
        for (final o in ocupados)
          if (o.fin > o.ini) Franja(o.ini - buffer, o.fin + buffer),
      ]..sort((a, b) {
        final c = a.ini.compareTo(b.ini);
        return c != 0 ? c : a.fin.compareTo(b.fin);
      });
  final out = <Franja>[];
  for (final f in r) {
    if (out.isNotEmpty && f.ini <= out.last.fin) {
      final u = out.removeLast();
      out.add(Franja(u.ini, f.fin > u.fin ? f.fin : u.fin));
    } else {
      out.add(f);
    }
  }
  return out;
}

/// Los huecos libres dentro de [desde, hasta] restando lo ocupado.
List<Franja> ventanasLibres(
  List<Franja> ocupados, {
  required int desde,
  required int hasta,
  int buffer = kBufferHuecoMin,
}) {
  if (desde >= hasta) return const [];
  final libres = <Franja>[];
  var cursor = desde;
  for (final o in fusionarOcupados(ocupados, buffer: buffer)) {
    if (o.fin <= cursor) continue;
    if (o.ini > cursor) {
      final fin = o.ini < hasta ? o.ini : hasta;
      if (fin > cursor) libres.add(Franja(cursor, fin));
    }
    if (o.fin > cursor) cursor = o.fin;
    if (cursor >= hasta) break;
  }
  if (cursor < hasta) libres.add(Franja(cursor, hasta));
  return libres;
}

/// Desde qué minuto se puede proponer hoy: ahora + 10 min, redondeado
/// al siguiente cuarto de hora (nada de "hoy a las 14:03").
int desdeHoy(DateTime ahoraPared) {
  final m = _min(ahoraPared) + 10;
  return ((m + 14) ~/ 15) * 15;
}

/// El siguiente hueco libre de [durMin] minutos desde [ahora], hasta
/// [horizonte] días adelante. Con [desdeManana], salta el día de hoy.
/// `null` si no cabe en ningún lado (no se re-agenda a ciegas).
HuecoLibre? siguienteHueco({
  required DateTime ahora,
  required DisponibilidadSemanal disponibilidad,
  List<Evento> eventos = const [],
  List<SesionClase> sesiones = const [],
  List<Tarea> tareas = const [],
  String? excluirTareaId,
  int durMin = kDuracionHuecoMin,
  int horizonte = kHorizonteHuecoDias,
  bool desdeManana = false,
}) {
  final h = ahoraLima(ahora);
  for (var off = desdeManana ? 1 : 0; off <= horizonte; off++) {
    final dia = DateTime.utc(h.year, h.month, h.day + off);
    final v = disponibilidad.ventanaDe(dia);
    if (v == null) continue;
    var desde = v.inicio * 60;
    if (off == 0) {
      final d = desdeHoy(h);
      if (d > desde) desde = d;
    }
    final hasta = v.fin * 60;
    final ocupados = ocupadosDelDia(
      dia,
      eventos: eventos,
      sesiones: sesiones,
      tareas: tareas,
      excluirTareaId: excluirTareaId,
    );
    for (final l in ventanasLibres(ocupados, desde: desde, hasta: hasta)) {
      if (l.dur >= durMin) {
        return HuecoLibre(
          dia.add(Duration(minutes: l.ini)),
          dia.add(Duration(minutes: l.ini + durMin)),
        );
      }
    }
  }
  return null;
}

/// Cambios para dejar la tarea en el hueco: bloque de inicio a fin, el
/// vencimiento al final del bloque, el recordatorio (si tenía) al inicio,
/// y una reprogramación más (alimenta el aviso honesto de arrastre).
Map<String, dynamic> cambiosHueco(Tarea t, HuecoLibre h) => {
  'bloque_inicio': h.inicioInstante.toIso8601String(),
  'bloque_fin': h.finInstante.toIso8601String(),
  'vence_en': h.finInstante.toIso8601String(),
  'recordar_en': t.recordarEn == null
      ? null
      : h.inicioInstante.toIso8601String(),
  'veces_reprogramada': t.vecesReprogramada + 1,
};

/// Coloca varias tareas, una tras otra, sin pisarse: cada hueco elegido
/// queda ocupado para la siguiente (como `colocar_secuencial` del cerebro).
/// Devuelve un hueco (o null si ya no cabe) por cada tarea, en orden.
List<HuecoLibre?> huecosSeguidos({
  required DateTime ahora,
  required DisponibilidadSemanal disponibilidad,
  required List<Tarea> aColocar,
  List<Evento> eventos = const [],
  List<SesionClase> sesiones = const [],
  List<Tarea> tareas = const [],
  int durMin = kDuracionHuecoMin,
  int horizonte = kHorizonteHuecoDias,
}) {
  final ids = {for (final t in aColocar) t.id};
  final ocupadas = [
    for (final t in tareas)
      if (!ids.contains(t.id)) t,
  ];
  final out = <HuecoLibre?>[];
  for (var i = 0; i < aColocar.length; i++) {
    final h = siguienteHueco(
      ahora: ahora,
      disponibilidad: disponibilidad,
      eventos: eventos,
      sesiones: sesiones,
      tareas: ocupadas,
      durMin: durMin,
      horizonte: horizonte,
    );
    out.add(h);
    if (h != null) {
      ocupadas.add(
        Tarea(
          id: '_colocada_$i',
          titulo: '',
          venceEn: h.finInstante,
          bloqueInicio: h.inicioInstante,
          bloqueFin: h.finInstante,
          creadaEn: ahora,
          actualizadaEn: ahora,
        ),
      );
    }
  }
  return out;
}
