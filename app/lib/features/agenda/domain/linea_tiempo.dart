import 'package:matix/core/formatos.dart';
import '../../../core/comandos/fechas_es.dart' show limaAInstante;
import '../../eventos/domain/evento.dart';
import '../../hoy/domain/hoy.dart';
import '../../tareas/domain/tarea.dart';

/// Agenda = Tareas + Calendario en una línea de tiempo (rediseño). Lógica
/// pura: qué va en cada día, en qué orden y qué no tiene hora.

enum FiltroAgenda {
  todo('Todo'),
  tareas('Tareas'),
  eventos('Eventos');

  const FiltroAgenda(this.etiqueta);
  final String etiqueta;
}

class ItemAgenda {
  const ItemAgenda.evento(Evento this.evento) : tarea = null;
  const ItemAgenda.tarea(Tarea this.tarea) : evento = null;

  final Evento? evento;
  final Tarea? tarea;

  bool get esEvento => evento != null;
  String get titulo => evento?.titulo ?? tarea!.titulo;

  /// Instante en que empieza (evento) o vence (tarea).
  DateTime get cuando => evento?.iniciaEn ?? tarea!.plazoEfectivo!;
  DateTime? get fin => evento?.terminaEn;

  /// Ya pasó: el evento terminó o la tarea con hora venció.
  bool pasado(DateTime ahora) => (fin ?? cuando).isBefore(ahora);
}

class DiaAgenda {
  const DiaAgenda({
    required this.dia,
    required this.todoElDia,
    required this.conHora,
    required this.sinHora,
  });

  /// El día (fecha de Lima, sin hora).
  final DateTime dia;
  final List<Evento> todoElDia;

  /// Eventos y tareas con hora, por hora.
  final List<ItemAgenda> conHora;

  /// Tareas del día sin hora.
  final List<Tarea> sinHora;

  bool get vacio => todoElDia.isEmpty && conHora.isEmpty && sinHora.isEmpty;
  int get total => todoElDia.length + conHora.length + sinHora.length;
}

bool _mismoDia(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// Arma un día: [eventosDelDia] ya trae las ocurrencias de las series;
/// [tareas] es la lista completa (se filtran las pendientes de ese día).
DiaAgenda armarDia(
  DateTime dia,
  List<Evento> eventosDelDia,
  List<Tarea> tareas, {
  FiltroAgenda filtro = FiltroAgenda.todo,
}) {
  final verEventos = filtro != FiltroAgenda.tareas;
  final verTareas = filtro != FiltroAgenda.eventos;
  final todoElDia = <Evento>[];
  final conHora = <ItemAgenda>[];
  final sinHora = <Tarea>[];
  if (verEventos) {
    for (final e in eventosDelDia) {
      if (e.todoElDia) {
        todoElDia.add(e);
      } else {
        conHora.add(ItemAgenda.evento(e));
      }
    }
  }
  if (verTareas) {
    for (final t in tareas) {
      final p = t.plazoEfectivo;
      if (t.completada || p == null || !_mismoDia(pared(p), dia)) continue;
      if (tareaTieneHora(t)) {
        conHora.add(ItemAgenda.tarea(t));
      } else {
        sinHora.add(t);
      }
    }
  }
  conHora.sort((a, b) => a.cuando.compareTo(b.cuando));
  return DiaAgenda(
    dia: dia,
    todoElDia: todoElDia,
    conHora: conHora,
    sinHora: sinHora,
  );
}

/// Dónde va la línea roja de "Ahora": el índice del primer ítem que todavía
/// no empezó (o el largo de la lista si ya pasaron todos).
int indiceAhora(List<ItemAgenda> items, DateTime ahora) {
  for (var i = 0; i < items.length; i++) {
    if (items[i].cuando.isAfter(ahora)) return i;
  }
  return items.length;
}

/// Los N días desde [desde] (fechas de Lima, sin hora).
List<DateTime> diasDesde(DateTime desde, int n) => [
  for (var i = 0; i < n; i++) DateTime(desde.year, desde.month, desde.day + i),
];

/// Las celdas de la cuadrícula de un mes, de lunes a domingo: null para los
/// huecos antes del día 1 y después del último.
List<DateTime?> celdasMes(DateTime mes) {
  final primero = DateTime(mes.year, mes.month, 1);
  final dias = DateTime(mes.year, mes.month + 1, 0).day;
  final hueco = primero.weekday - 1; // lunes = 0
  final out = <DateTime?>[
    for (var i = 0; i < hueco; i++) null,
    for (var d = 1; d <= dias; d++) DateTime(mes.year, mes.month, d),
  ];
  while (out.length % 7 != 0) {
    out.add(null);
  }
  return out;
}

/// Un rato libre del día donde cabe algo nuevo. [inicio] y [fin] son horas
/// de pared de Lima (como las da `pared`); [inicioInstante] es el instante
/// real, en la hora del teléfono, para abrir la hoja de evento rápido.
class HuecoLibre {
  const HuecoLibre(this.inicio, this.fin);
  final DateTime inicio;
  final DateTime fin;
  int get minutos => fin.difference(inicio).inMinutes;
  DateTime get inicioInstante => limaAInstante(inicio).toLocal();
}

DateTime _redondearMediaHora(DateTime t) {
  final base = DateTime.utc(t.year, t.month, t.day, t.hour);
  if (t.minute == 0 && t.second == 0) return base;
  return t.minute < 30
      ? base.add(const Duration(minutes: 30))
      : base.add(const Duration(hours: 1));
}

/// Los huecos libres de [dia] entre [desdeHora] y [hastaHora] (hora de Lima)
/// de al menos [minimoMin] minutos, para tocarlos y crear algo ahí. Solo los
/// eventos ocupan tiempo (una tarea con hora es un plazo, no un bloque). Si
/// [dia] es hoy, empiezan desde [ahora] redondeado a la media hora siguiente;
/// un día pasado no tiene huecos. [conHora] trae instantes; se pasan a Lima.
List<HuecoLibre> huecosLibres(
  DateTime dia,
  List<ItemAgenda> conHora,
  DateTime ahora, {
  int minimoMin = 60,
  int desdeHora = 8,
  int hastaHora = 22,
  int maximo = 4,
}) {
  final ahoraL = pared(ahora);
  final hoyL = DateTime.utc(ahoraL.year, ahoraL.month, ahoraL.day);
  final d = DateTime.utc(dia.year, dia.month, dia.day);
  if (d.isBefore(hoyL)) return const [];
  final limite = DateTime.utc(d.year, d.month, d.day, hastaHora);
  var cursor = DateTime.utc(d.year, d.month, d.day, desdeHora);
  if (d == hoyL) {
    final desde = _redondearMediaHora(ahoraL);
    if (desde.isAfter(cursor)) cursor = desde;
  }
  final bloques = [
    for (final it in conHora)
      if (it.esEvento)
        (
          pared(it.cuando),
          pared(it.fin ?? it.cuando.add(const Duration(hours: 1))),
        ),
  ]..sort((a, b) => a.$1.compareTo(b.$1));
  final out = <HuecoLibre>[];
  void agregar(DateTime ini, DateTime fin) {
    final f = fin.isAfter(limite) ? limite : fin;
    if (out.length < maximo &&
        ini.isBefore(f) &&
        f.difference(ini).inMinutes >= minimoMin) {
      out.add(HuecoLibre(ini, f));
    }
  }

  for (final (ini, fin) in bloques) {
    if (!cursor.isBefore(limite)) break;
    agregar(cursor, ini);
    if (fin.isAfter(cursor)) cursor = fin;
  }
  if (cursor.isBefore(limite)) agregar(cursor, limite);
  return out;
}

String _hm(DateTime t) => horaMatix(t);

/// Texto del bloque "Dormir" de la Agenda: "23:00 a 07:00" en hora de Lima.
/// [inicio] y [fin] son instantes (la noche que expone SUEÑO).
String rangoDormir(DateTime inicio, DateTime fin) =>
    '${_hm(pared(inicio))} a ${_hm(pared(fin))}';

/// Hora en que dejan de contarse huecos libres el día [dia] (pared de Lima):
/// la de acostarse si cae ese mismo día y antes de [hastaHora]; si no,
/// [hastaHora]. Pura.
/// Hay un evento propio para dormir ("A DORMIR — directo a la cama",
/// "Acostarme") cerca de la hora de dormir de SUEÑO: entonces Agenda no
/// muestra además el bloque "Dormir", que repetía lo mismo.
bool hayEventoDeDormir(List<ItemAgenda> conHora, DateTime? inicioSueno) {
  for (final it in conHora) {
    if (!it.esEvento) continue;
    final t = it.titulo
        .toLowerCase()
        .replaceAll('á', 'a')
        .replaceAll('é', 'e')
        .replaceAll('í', 'i')
        .replaceAll('ó', 'o')
        .replaceAll('ú', 'u');
    final esDormir =
        t.contains('dormir') ||
        t.contains('a la cama') ||
        t.contains('acostar');
    if (!esDormir) continue;
    if (inicioSueno == null ||
        it.cuando.difference(inicioSueno).abs() <= const Duration(hours: 3)) {
      return true;
    }
  }
  return false;
}

int topeHuecos(DateTime dia, DateTime? inicioSueno, {int hastaHora = 22}) {
  if (inicioSueno == null) return hastaHora;
  final p = pared(inicioSueno);
  final mismoDia =
      p.year == dia.year && p.month == dia.month && p.day == dia.day;
  return mismoDia && p.hour < hastaHora ? p.hour : hastaHora;
}

/// Quita los huecos que se cruzan con un bloque fijo de otra área (el entreno
/// planificado): [inicio] en pared de Lima, de [minutos]. Pura.
List<HuecoLibre> sinChoque(
  List<HuecoLibre> huecos,
  DateTime? inicio,
  int minutos,
) {
  if (inicio == null || minutos <= 0) return huecos;
  final fin = inicio.add(Duration(minutes: minutos));
  return [
    for (final h in huecos)
      if (!(h.inicio.isBefore(fin) && h.fin.isAfter(inicio))) h,
  ];
}
