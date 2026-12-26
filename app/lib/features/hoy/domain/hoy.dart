import '../../../core/formatos.dart';
import '../../../core/comandos/fechas_es.dart';
import '../../eventos/domain/evento.dart';
import '../../finanzas/domain/movimiento.dart';
import '../../proyectos/domain/proyecto.dart';
import '../../tareas/domain/tarea.dart';

/// Lógica pura de la pantalla Hoy (rediseño): qué toca ahora, qué hay para
/// hoy y qué quedó atrás. Todo en hora de Lima.

/// Hora de pared de Lima de un instante.
DateTime pared(DateTime instante) => ahoraLima(instante);

bool _mismoDia(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// Una tarea "sin hora" vence al final del día (23:59) o a medianoche.
bool tareaTieneHora(Tarea t) {
  final p = t.plazoEfectivo;
  if (p == null) return false;
  final l = pared(p);
  final finDia = l.hour == 23 && l.minute == 59;
  final medianoche = l.hour == 0 && l.minute == 0;
  return !finDia && !medianoche;
}

/// Hora de Lima con el formato único de la app ("11:10 p. m.").
String horaCorta(DateTime instante) => horaMatix(pared(instante));

/// Pendientes cuyo plazo cae hoy (Lima) y todavía no pasó, ordenadas: con
/// hora primero (por hora), luego las sin hora.
List<Tarea> tareasParaHoy(List<Tarea> todas, DateTime ahora) {
  final hoy = pared(ahora);
  final out = todas.where((t) {
    final p = t.plazoEfectivo;
    if (t.completada || p == null) return false;
    if (!_mismoDia(pared(p), hoy)) return false;
    return !p.isBefore(ahora) || !tareaTieneHora(t);
  }).toList();
  out.sort((a, b) {
    final ha = tareaTieneHora(a), hb = tareaTieneHora(b);
    if (ha != hb) return ha ? -1 : 1;
    return a.plazoEfectivo!.compareTo(b.plazoEfectivo!);
  });
  return out;
}

/// Pendientes de mañana (Lima), en el mismo orden que [tareasParaHoy]: para
/// el día terminado ("Mañana") sin inventar nada.
List<Tarea> tareasParaManana(List<Tarea> todas, DateTime ahora) {
  final l = pared(ahora);
  // Lima es UTC-5 todo el año: la medianoche de mañana en Lima.
  final inicio = DateTime.utc(l.year, l.month, l.day + 1, 5);
  return tareasParaHoy(todas, inicio);
}

/// Completadas hoy (Lima), para saber si se terminó todo lo del día.
int completadasHoy(List<Tarea> todas, DateTime ahora) {
  final hoy = pared(ahora);
  return todas
      .where(
        (t) =>
            t.completada &&
            t.completadaEn != null &&
            _mismoDia(pared(t.completadaEn!), hoy),
      )
      .length;
}

class Atrasadas {
  const Atrasadas({required this.semana, required this.viejas});

  /// Vencidas hace 7 días o menos (incluye las de hoy con hora ya pasada).
  final List<Tarea> semana;

  /// Vencidas hace más de 7 días.
  final int viejas;

  bool get vacio => semana.isEmpty && viejas == 0;
  int get total => semana.length + viejas;

  /// "4 de esta semana · 22 viejas".
  String get texto {
    final partes = <String>[
      if (semana.isNotEmpty)
        semana.length == 1
            ? '1 de esta semana'
            : '${semana.length} de esta semana',
      if (viejas > 0) viejas == 1 ? '1 vieja' : '$viejas viejas',
    ];
    return partes.join(' · ');
  }
}

Atrasadas atrasadas(List<Tarea> todas, DateTime ahora) {
  final hoy = pared(ahora);
  final hoySolo = DateTime.utc(hoy.year, hoy.month, hoy.day);
  final semana = <Tarea>[];
  var viejas = 0;
  for (final t in todas) {
    final p = t.plazoEfectivo;
    if (t.completada || p == null || !p.isBefore(ahora)) continue;
    final l = pared(p);
    // Lo de hoy sin hora no está atrasado: vence al final del día.
    if (_mismoDia(l, hoy) && !tareaTieneHora(t)) continue;
    final dias = hoySolo
        .difference(DateTime.utc(l.year, l.month, l.day))
        .inDays;
    if (dias <= 7) {
      semana.add(t);
    } else {
      viejas++;
    }
  }
  semana.sort((a, b) => a.plazoEfectivo!.compareTo(b.plazoEfectivo!));
  return Atrasadas(semana: semana, viejas: viejas);
}

enum TipoSiguiente { evento, tarea }

class Siguiente {
  const Siguiente({
    required this.tipo,
    required this.titulo,
    required this.inicio,
    this.fin,
    this.evento,
    this.tarea,
  });

  final TipoSiguiente tipo;
  final String titulo;
  final DateTime inicio;
  final DateTime? fin;
  final Evento? evento;
  final Tarea? tarea;

  bool enCurso(DateTime ahora) =>
      !inicio.isAfter(ahora) && fin != null && fin!.isAfter(ahora);

  /// "16:00 a 16:30" o "16:00".
  String get franja => fin == null
      ? horaCorta(inicio)
      : '${horaCorta(inicio)} a ${horaCorta(fin!)}';

  /// "ahora", "en 45 min", "en 2 h", "en 1 h 10 min".
  String cuanto(DateTime ahora) {
    if (enCurso(ahora) || !inicio.isAfter(ahora)) return 'ahora';
    final m = (inicio.difference(ahora).inSeconds + 59) ~/ 60;
    if (m < 60) return 'en $m min';
    final h = m ~/ 60, r = m % 60;
    return r == 0 ? 'en $h h' : 'en $h h $r min';
  }
}

/// Lo que toca ahora o lo próximo de hoy: el evento en curso, si no el
/// evento o la tarea con hora más cercana. Eventos de todo el día no
/// cuentan. `null` si no queda nada con hora hoy.
Siguiente? siguienteDeHoy(
  List<Evento> eventosHoy,
  List<Tarea> tareasHoy,
  DateTime ahora,
) {
  final hoy = pared(ahora);
  Siguiente? mejor;
  void considerar(Siguiente s) {
    if (s.enCurso(ahora)) {
      if (mejor == null || !mejor!.enCurso(ahora)) mejor = s;
      return;
    }
    if (mejor != null && mejor!.enCurso(ahora)) return;
    if (mejor == null || s.inicio.isBefore(mejor!.inicio)) mejor = s;
  }

  for (final e in eventosHoy) {
    if (e.todoElDia) continue;
    final ini = e.iniciaEn;
    final fin = e.terminaEn;
    if (!_mismoDia(pared(ini), hoy)) continue;
    final terminado = fin != null ? !fin.isAfter(ahora) : ini.isBefore(ahora);
    if (terminado) continue;
    considerar(
      Siguiente(
        tipo: TipoSiguiente.evento,
        titulo: e.titulo,
        inicio: ini,
        fin: fin,
        evento: e,
      ),
    );
  }
  for (final t in tareasHoy) {
    if (!tareaTieneHora(t)) continue;
    final p = t.plazoEfectivo!;
    final ini = t.bloqueInicio ?? p;
    final fin = t.bloqueInicio != null ? t.bloqueFin : null;
    if ((fin ?? ini).isBefore(ahora)) continue;
    considerar(
      Siguiente(
        tipo: TipoSiguiente.tarea,
        titulo: t.titulo,
        inicio: ini,
        fin: fin,
        tarea: t,
      ),
    );
  }
  return mejor;
}

/// Proyectos activos (sin skills) que no tienen paso siguiente.
List<Proyecto> proyectosSinPaso(List<Proyecto> todos) => todos
    .where((p) => p.esActivo && !p.esSkill && p.tareaSiguienteId == null)
    .toList();

/// De noche en Lima (desde las 19:00) aparece el cierre del día.
bool esNoche(DateTime ahora) => pared(ahora).hour >= 19;

/// Hora de dormir (22:00 a 5:59 en Lima): la mascota de Hoy duerme.
bool esHoraDeDormir(DateTime ahora) {
  final h = pared(ahora).hour;
  return h >= 22 || h < 6;
}

/// El momento del día en Lima, que decide el orden de Hoy.
enum TramoDia {
  /// 5:00 a 11:59.
  manana,

  /// 12:00 a 18:59.
  tarde,

  /// 19:00 a 4:59.
  noche,
}

TramoDia tramoDe(DateTime ahora) {
  final h = pared(ahora).hour;
  if (h >= 5 && h < 12) return TramoDia.manana;
  if (h >= 12 && h < 19) return TramoDia.tarde;
  return TramoDia.noche;
}

/// Los bloques de Hoy. Cada uno aparece solo si tiene algo. La motivación
/// ya no es un bloque: es una de las frases de Matix, arriba.
enum BloqueHoy { importante, ahora, sueno, tareas, numeros, metas, cierre }

/// El orden de Hoy según el momento. Nada se esconde por la hora: solo
/// cambia de lugar. "Lo importante" va siempre primero (ahí está la
/// pregunta de Sueño de la mañana y lo que urge); lo que toca ahora va
/// justo debajo, y luego la sugerencia para recuperar sueño (si la hay):
/// - mañana y tarde: lo que toca ahora y lo que queda;
/// - noche: el cierre del día, y después cómo te fue en números.
List<BloqueHoy> ordenHoy(TramoDia t) => switch (t) {
  TramoDia.manana || TramoDia.tarde => const [
    BloqueHoy.importante,
    BloqueHoy.ahora,
    BloqueHoy.sueno,
    BloqueHoy.tareas,
    BloqueHoy.numeros,
    BloqueHoy.metas,
  ],
  TramoDia.noche => const [
    BloqueHoy.importante,
    BloqueHoy.cierre,
    BloqueHoy.ahora,
    BloqueHoy.sueno,
    BloqueHoy.numeros,
    BloqueHoy.tareas,
    BloqueHoy.metas,
  ],
};

/// Cuánto tiempo quieto antes de reordenar Hoy por un cambio de tramo.
const kQuietoParaReordenar = Duration(seconds: 20);

/// El tramo con el que se pinta Hoy: el [nuevo] solo si la persona no está
/// tocando la pantalla ni la tocó hace poco; si no, se queda el [actual]
/// (que el orden no salte bajo el dedo).
/// [tocoHacePoco]: soltó la pantalla hace menos de [kQuietoParaReordenar].
TramoDia tramoSinSaltos({
  required TramoDia actual,
  required TramoDia nuevo,
  bool tocando = false,
  bool tocoHacePoco = false,
}) => (tocando || tocoHacePoco) ? actual : nuevo;

String saludo(DateTime ahora) {
  final h = pared(ahora).hour;
  if (h < 12) return 'Buenos días';
  if (h < 19) return 'Buenas tardes';
  return 'Buenas noches';
}

/// La tarea que va en la tarjeta AHORA (Hoy simple): la del bloque siguiente
/// si es una tarea; si no hay nada con hora, la primera de hoy.
Tarea? tareaAhora(Siguiente? s, List<Tarea> tareasHoy) {
  if (s != null) return s.tarea;
  return tareasHoy.isEmpty ? null : tareasHoy.first;
}

/// Lo que se gastó hoy (día de Lima [hoy]); las transferencias no cuentan.
double gastadoHoy(Iterable<Movimiento> movimientos, DateTime hoy) {
  var total = 0.0;
  for (final m in movimientos) {
    if (!m.tipo.esGasto) continue;
    final f = m.fecha;
    if (f.year == hoy.year && f.month == hoy.month && f.day == hoy.day) {
      total += m.monto;
    }
  }
  return total;
}

/// Cambios para posponer una tarea a un instante exacto (hoja Posponer):
/// mueve el plazo, el recordatorio si tenía, quita el bloque y suma una
/// reprogramación.
Map<String, dynamic> cambiosPosponerA(Tarea t, DateTime instante) {
  final iso = instante.toUtc().toIso8601String();
  return {
    'vence_en': iso,
    'recordar_en': t.recordarEn == null ? null : iso,
    'bloque_inicio': null,
    'bloque_fin': null,
    'veces_reprogramada': t.vecesReprogramada + 1,
  };
}
