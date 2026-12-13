/// Lógica PURA de las notificaciones locales de Matix: qué se programa, a qué
/// hora, en qué canal, cómo se respetan las horas de silencio, cómo se agrupan
/// las atrasadas y a dónde se mueve un aviso al posponerlo.
///
/// Nada de plugins aquí: `NotificacionesService` toma estas solicitudes y las
/// entrega al sistema. Todas las horas "de reloj" son de Lima (ver
/// `core/comandos/fechas_es.dart`): `cuando` siempre es un INSTANTE real.
library;

import '../comandos/fechas_es.dart' show ahoraLima, limaAInstante;
import '../notif_id.dart';
import 'preferencias_notif.dart';

// ─── Canales ─────────────────────────────────────────────────────────────

/// Canales de Android (y agrupación en iPhone). Cada uno se puede silenciar
/// por separado desde Matix o desde los ajustes del teléfono.
enum CanalNotif {
  /// Tareas, eventos y evaluaciones a la hora que pusiste. Aparecen arriba.
  recordatorios(
    'matix_recordatorios',
    'Recordatorios',
    'Tareas, eventos y entregas a la hora que pusiste.',
  ),

  /// Resumen de la mañana, cierre del día y Tu semana. Sin saltar encima.
  resumen(
    'matix_resumen',
    'Resumen del día',
    'El resumen de la mañana, el cierre del día y Tu semana.',
  ),

  /// Una sola notificación al día con lo atrasado.
  vencidas(
    'matix_vencidas',
    'Atrasadas',
    'Un aviso al día con las tareas que se quedaron atrás.',
  ),

  finanzas('matix_finanzas', 'Finanzas', 'Pagos programados y presupuestos.'),

  /// Comidas y agua: entran sin sonido.
  nutricion(
    'matix_nutricion',
    'Nutrición',
    'Comidas y vasos de agua. Llegan sin sonido.',
  );

  const CanalNotif(this.id, this.nombre, this.descripcion);
  final String id;
  final String nombre;
  final String descripcion;

  static CanalNotif deId(String? id) => CanalNotif.values.firstWhere(
    (c) => c.id == id || c.name == id,
    orElse: () => CanalNotif.recordatorios,
  );

  /// ¿El usuario tiene este tipo encendido? El canal `resumen` se filtra
  /// antes (el plan solo pide lo que está encendido).
  bool encendidoEn(PreferenciasNotif p) => switch (this) {
    CanalNotif.recordatorios => p.recordatorios,
    CanalNotif.resumen => true,
    CanalNotif.vencidas => p.vencidas,
    CanalNotif.finanzas => p.finanzas,
    CanalNotif.nutricion => p.nutricion,
  };

  /// Qué hacer si cae en horas de silencio, por defecto.
  PoliticaSilencio get politica => switch (this) {
    CanalNotif.recordatorios => PoliticaSilencio.respetar,
    CanalNotif.resumen => PoliticaSilencio.respetar,
    CanalNotif.vencidas => PoliticaSilencio.mover,
    CanalNotif.finanzas => PoliticaSilencio.mover,
    CanalNotif.nutricion => PoliticaSilencio.omitir,
  };
}

/// Cómo trata un aviso las horas de silencio.
enum PoliticaSilencio {
  /// Lo elegiste a esa hora: suena igual.
  respetar,

  /// Se corre al final del silencio.
  mover,

  /// Ese día no suena.
  omitir,
}

/// Repetición que hace el propio sistema (sin abrir la app).
enum RepiteAviso { ninguna, diaria, semanal }

/// Botones de la notificación.
enum AccionesAviso {
  ninguna,

  /// Hecho + Posponer (10 min / 1 h / mañana).
  tarea,

  /// Solo Posponer (eventos y avisos que no se "completan").
  posponer,

  /// Atrasadas: Ver y ordenar / Mover a hoy (los dos abren la app).
  vencidas,
}

/// Quién es dueño del aviso: el sincronizador lo reemplaza entero en cada
/// pasada; lo pospuesto y lo de cada sección viven aparte.
abstract final class GrupoAviso {
  static const sync = 'sync';
  static const pospuesto = 'pospuesto';
  static const seccion = 'seccion';
}

// ─── Solicitud ───────────────────────────────────────────────────────────

/// Un aviso que Matix quiere programar. Se guarda tal cual en el registro del
/// teléfono para poder re-aplicarlo al cambiar las preferencias o al volver a
/// abrir la app.
class SolicitudAviso {
  const SolicitudAviso({
    required this.id,
    required this.canal,
    required this.titulo,
    required this.cuerpo,
    required this.cuando,
    this.repite = RepiteAviso.ninguna,
    this.payload,
    this.acciones = AccionesAviso.ninguna,
    this.grupo = GrupoAviso.seccion,
    PoliticaSilencio? politica,
    this.exacto = true,
  }) : _politica = politica;

  final int id;
  final CanalNotif canal;
  final String titulo;
  final String cuerpo;

  /// Instante del (primer) disparo. En los repetidos, solo cuenta su hora de
  /// Lima (y el día de la semana en los semanales).
  final DateTime cuando;
  final RepiteAviso repite;
  final String? payload;
  final AccionesAviso acciones;
  final String grupo;
  final PoliticaSilencio? _politica;

  /// Alarma exacta (Android). Los avisos con hora puesta la necesitan.
  final bool exacto;

  PoliticaSilencio get politica => _politica ?? canal.politica;

  SolicitudAviso copyWith({
    int? id,
    DateTime? cuando,
    String? grupo,
    PoliticaSilencio? politica,
  }) => SolicitudAviso(
    id: id ?? this.id,
    canal: canal,
    titulo: titulo,
    cuerpo: cuerpo,
    cuando: cuando ?? this.cuando,
    repite: repite,
    payload: payload,
    acciones: acciones,
    grupo: grupo ?? this.grupo,
    politica: politica ?? _politica,
    exacto: exacto,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'c': canal.id,
    't': titulo,
    'b': cuerpo,
    'w': cuando.toUtc().toIso8601String(),
    'r': repite.name,
    if (payload != null) 'p': payload,
    'a': acciones.name,
    'g': grupo,
    if (_politica != null) 's': _politica.name,
    'x': exacto,
  };

  static SolicitudAviso? fromJson(Map<String, dynamic> j) {
    try {
      return SolicitudAviso(
        id: j['id'] as int,
        canal: CanalNotif.deId(j['c'] as String?),
        titulo: j['t'] as String,
        cuerpo: j['b'] as String,
        cuando: DateTime.parse(j['w'] as String),
        repite: RepiteAviso.values.byName((j['r'] as String?) ?? 'ninguna'),
        payload: j['p'] as String?,
        acciones: AccionesAviso.values.byName((j['a'] as String?) ?? 'ninguna'),
        grupo: (j['g'] as String?) ?? GrupoAviso.seccion,
        politica: j['s'] == null
            ? null
            : PoliticaSilencio.values.byName(j['s'] as String),
        exacto: (j['x'] as bool?) ?? true,
      );
    } catch (_) {
      return null;
    }
  }
}

// ─── Horas de silencio ───────────────────────────────────────────────────

int _minutosLima(DateTime instante) {
  final p = ahoraLima(instante);
  return p.hour * 60 + p.minute;
}

/// ¿Esa hora de Lima (en minutos del día) cae en el silencio? La franja puede
/// cruzar la medianoche (22:30 → 7:00).
bool minutoEnSilencio(int minuto, HoraDia desde, HoraDia hasta) {
  final d = desde.enMinutos;
  final h = hasta.enMinutos;
  if (d == h) return false;
  if (d < h) return minuto >= d && minuto < h;
  return minuto >= d || minuto < h;
}

bool enSilencio(DateTime instante, PreferenciasNotif p) =>
    p.silencio &&
    minutoEnSilencio(_minutosLima(instante), p.silencioDesde, p.silencioHasta);

/// Lleva un instante que cae en silencio al final del silencio (hora de
/// Lima). Si no cae, lo devuelve igual.
DateTime fueraDeSilencio(DateTime instante, PreferenciasNotif p) {
  if (!enSilencio(instante, p)) return instante;
  final pared = ahoraLima(instante);
  final h = p.silencioHasta;
  var fin = DateTime.utc(pared.year, pared.month, pared.day, h.hora, h.minuto);
  // Cruza medianoche y estamos en la parte de la noche: termina mañana.
  if (!fin.isAfter(pared)) fin = fin.add(const Duration(days: 1));
  return limaAInstante(fin);
}

// ─── Qué se entrega al sistema ───────────────────────────────────────────

/// Cuántos avisos pendientes acepta iOS (el resto los ignora en silencio).
/// Dejamos margen para los que se programan fuera del registro (pruebas,
/// push repintados).
const kTopeIos = 60;

/// De todo lo pedido, lo que de verdad se programa ahora, ya con la hora
/// corrida por el silencio. Ordenado por cercanía. Si hay [tope] (iPhone),
/// entran primero los repetidos (ocupan un solo lugar) y luego los más
/// cercanos.
List<SolicitudAviso> materializar(
  Iterable<SolicitudAviso> registro,
  PreferenciasNotif prefs,
  DateTime ahora, {
  int? tope,
}) {
  final repetidos = <SolicitudAviso>[];
  final unicos = <SolicitudAviso>[];
  final vistos = <int>{};
  for (final s in registro) {
    if (!vistos.add(s.id)) continue; // sin duplicados por id
    if (!s.canal.encendidoEn(prefs)) continue;
    if (s.repite != RepiteAviso.ninguna) {
      var r = s;
      if (enSilencio(r.cuando, prefs)) {
        if (r.politica == PoliticaSilencio.omitir) continue;
        if (r.politica == PoliticaSilencio.mover) {
          r = r.copyWith(cuando: fueraDeSilencio(r.cuando, prefs));
        }
      }
      repetidos.add(r.copyWith(cuando: proximoDisparo(r, ahora)));
      continue;
    }
    var cuando = s.cuando;
    if (enSilencio(cuando, prefs)) {
      if (s.politica == PoliticaSilencio.omitir) continue;
      if (s.politica == PoliticaSilencio.mover) {
        cuando = fueraDeSilencio(cuando, prefs);
      }
    }
    if (!cuando.isAfter(ahora)) continue;
    unicos.add(cuando == s.cuando ? s : s.copyWith(cuando: cuando));
  }
  unicos.sort((a, b) => a.cuando.compareTo(b.cuando));
  if (tope == null) return [...repetidos, ...unicos];
  final libres = (tope - repetidos.length).clamp(0, unicos.length);
  return [...repetidos.take(tope), ...unicos.take(libres)];
}

/// Próximo disparo de un aviso repetido (misma hora de Lima; en los
/// semanales, mismo día de la semana) a partir de [ahora]. En los únicos
/// devuelve su `cuando`.
DateTime proximoDisparo(SolicitudAviso s, DateTime ahora) {
  if (s.repite == RepiteAviso.ninguna) return s.cuando;
  final base = ahoraLima(s.cuando);
  final hoy = ahoraLima(ahora);
  var d = DateTime.utc(hoy.year, hoy.month, hoy.day, base.hour, base.minute);
  for (var i = 0; i < 8; i++) {
    final inst = limaAInstante(d);
    final diaOk = s.repite == RepiteAviso.diaria || d.weekday == base.weekday;
    if (diaOk && inst.isAfter(ahora)) return inst;
    d = d.add(const Duration(days: 1));
  }
  return limaAInstante(d);
}

// ─── Posponer ────────────────────────────────────────────────────────────

/// IDs de los botones. Distintos de los de la rendición de cuentas vieja.
abstract final class AccionNotif {
  static const hecho = 'n_hecho';

  /// Android: un botón "Posponer" con opciones (10 min / 1 h / Mañana).
  static const posponer = 'n_posponer';
  static const diezMin = 'n_10';
  static const unaHora = 'n_60';
  static const manana = 'n_manana';

  /// "Posponer…": abre la app con la hoja Posponer compartida (10 min,
  /// 1 hora, Esta noche, Mañana, El lunes, Elegir).
  static const elegir = 'n_elegir';

  /// Atrasadas: abre Limpiar atrasadas / mueve todas a hoy.
  static const verVencidas = 'n_ver';
  static const moverHoy = 'n_hoy';

  /// Botones que abren la app (los atiende main.dart, no el fondo).
  static const abrenApp = {elegir, verVencidas, moverHoy};

  static const etiquetaHecho = 'Listo, hecho';
  static const etiquetaElegir = 'Posponer…';

  static const opcionDiez = 'En 10 min';
  static const opcionHora = 'En 1 hora';
  static const opcionManana = 'Mañana';
  static const opciones = [opcionDiez, opcionHora, opcionManana];
}

enum Posposicion { diezMin, unaHora, manana }

/// Traduce el botón (y, en Android, la opción elegida) a cuánto posponer.
/// `null` si no es un botón de posponer. Una opción desconocida o vacía
/// cuenta como 10 min: tocar "Posponer" nunca debe perder el aviso.
Posposicion? posposicionDe(String? accion, [String? opcion]) {
  switch (accion) {
    case AccionNotif.diezMin:
      return Posposicion.diezMin;
    case AccionNotif.unaHora:
      return Posposicion.unaHora;
    case AccionNotif.manana:
      return Posposicion.manana;
    case AccionNotif.posponer:
      final o = (opcion ?? '').trim().toLowerCase();
      if (o.contains('ma')) return Posposicion.manana; // "Mañana"/"manana"
      if (o.contains('hora') || o.contains('1 h')) return Posposicion.unaHora;
      return Posposicion.diezMin;
  }
  return null;
}

/// Cuándo vuelve el aviso. "Mañana" es a las 9:00 de Lima (si es de
/// madrugada, antes de las 5, es hoy a las 9).
DateTime momentoPospuesto(DateTime ahora, Posposicion p) {
  switch (p) {
    case Posposicion.diezMin:
      return ahora.add(const Duration(minutes: 10));
    case Posposicion.unaHora:
      return ahora.add(const Duration(hours: 1));
    case Posposicion.manana:
      final pared = ahoraLima(ahora);
      var dia = DateTime.utc(pared.year, pared.month, pared.day, 9);
      if (pared.hour >= 5) dia = dia.add(const Duration(days: 1));
      return limaAInstante(dia);
  }
}

/// Id del aviso pospuesto de [idOriginal]: distinto del original para que
/// el sincronizador (que reescribe los suyos) no lo pise.
int idPospuesto(int idOriginal) => notifIdDeNudge('pospuesto-$idOriginal', 0);

/// La solicitud del aviso pospuesto.
SolicitudAviso solicitudPospuesta(
  SolicitudAviso original,
  DateTime ahora,
  Posposicion p,
) => original.copyWith(
  id: idPospuesto(original.id),
  cuando: momentoPospuesto(ahora, p),
  grupo: GrupoAviso.pospuesto,
  politica: PoliticaSilencio.respetar,
);

/// Pospone [original] a un momento exacto (lo elegido en la hoja Posponer).
/// Si ya era un pospuesto, se mueve ese mismo.
SolicitudAviso solicitudPospuestaA(SolicitudAviso original, DateTime cuando) =>
    original.grupo == GrupoAviso.pospuesto
    ? original.copyWith(cuando: cuando)
    : original.copyWith(
        id: idPospuesto(original.id),
        cuando: cuando,
        grupo: GrupoAviso.pospuesto,
        politica: PoliticaSilencio.respetar,
      );

// ─── Plan del sincronizador (tareas, eventos, resumen, cierre) ───────────

/// Lo mínimo de una tarea para avisar (el sincronizador la arma del modelo).
class TareaAviso {
  const TareaAviso({
    required this.id,
    required this.titulo,
    this.venceEn,
    this.recordarEn,
    this.completada = false,
  });
  final String id;
  final String titulo;
  final DateTime? venceEn;
  final DateTime? recordarEn;
  final bool completada;

  Map<String, dynamic> toJson() => {
    'id': id,
    't': titulo,
    if (venceEn != null) 'v': venceEn!.toUtc().toIso8601String(),
    if (recordarEn != null) 'r': recordarEn!.toUtc().toIso8601String(),
    if (completada) 'c': true,
  };

  static TareaAviso fromJson(Map<String, dynamic> j) => TareaAviso(
    id: j['id'] as String,
    titulo: j['t'] as String,
    venceEn: j['v'] == null ? null : DateTime.parse(j['v'] as String),
    recordarEn: j['r'] == null ? null : DateTime.parse(j['r'] as String),
    completada: (j['c'] as bool?) ?? false,
  );
}

/// Una ocurrencia concreta de un evento (las series ya vienen expandidas).
class OcurrenciaAviso {
  const OcurrenciaAviso({
    required this.eventoId,
    required this.titulo,
    required this.inicio,
    required this.notifId,
    this.recordarEn,
    this.todoElDia = false,
    this.ubicacion,
  });
  final String eventoId;
  final String titulo;
  final DateTime inicio;
  final int notifId;
  final DateTime? recordarEn;
  final bool todoElDia;
  final String? ubicacion;

  Map<String, dynamic> toJson() => {
    'e': eventoId,
    't': titulo,
    'i': inicio.toUtc().toIso8601String(),
    'n': notifId,
    if (recordarEn != null) 'r': recordarEn!.toUtc().toIso8601String(),
    if (todoElDia) 'd': true,
    if (ubicacion != null) 'u': ubicacion,
  };

  static OcurrenciaAviso fromJson(Map<String, dynamic> j) => OcurrenciaAviso(
    eventoId: j['e'] as String,
    titulo: j['t'] as String,
    inicio: DateTime.parse(j['i'] as String),
    notifId: j['n'] as int,
    recordarEn: j['r'] == null ? null : DateTime.parse(j['r'] as String),
    todoElDia: (j['d'] as bool?) ?? false,
    ubicacion: j['u'] as String?,
  );
}

/// Ids fijos de los avisos del sincronizador.
int idResumenManana(int dia) => notifIdDeNudge('rediseno-manana', dia);
final int idCierreDia = notifIdDeNudge('rediseno-cierre', 0);
final int idTuSemana = notifIdDeNudge('rediseno-semana', 0);
int idVencidas(int dia) => notifIdDeNudge('vencidas-del-dia', dia);

/// Días hacia adelante que se dejan programados el resumen y las atrasadas.
/// Cada vez que abres la app se rehacen con los datos frescos.
const kDiasResumen = 7;
const kDiasVencidas = 3;

String _hhmm(DateTime instante) {
  final p = ahoraLima(instante);
  return '${p.hour}:${p.minute.toString().padLeft(2, '0')}';
}

DateTime _diaLima(DateTime instante) {
  final p = ahoraLima(instante);
  return DateTime.utc(p.year, p.month, p.day);
}

/// Próximas [n] veces de [hora] (Lima) a partir de [ahora] (sin contar las
/// que ya pasaron hoy).
List<DateTime> proximasHoras(DateTime ahora, HoraDia hora, int n) {
  final hoy = _diaLima(ahora);
  final fuera = <DateTime>[];
  for (var i = 0; fuera.length < n && i < n + 1; i++) {
    final d = hoy.add(Duration(days: i));
    final inst = limaAInstante(
      DateTime.utc(d.year, d.month, d.day, hora.hora, hora.minuto),
    );
    if (inst.isAfter(ahora)) fuera.add(inst);
  }
  return fuera;
}

/// Lista "A, B y C" (con "y N más" si son muchas).
String enumerar(List<String> items, {int max = 3}) {
  if (items.isEmpty) return '';
  final vis = items.take(max).toList();
  final resto = items.length - vis.length;
  if (resto > 0) return '${vis.join(', ')} y $resto más';
  if (vis.length == 1) return vis.first;
  return '${vis.sublist(0, vis.length - 1).join(', ')} y ${vis.last}';
}

/// Texto del recordatorio de una tarea.
String cuerpoRecordatorioTarea(TareaAviso t, DateTime cuando) {
  final v = t.venceEn;
  if (v == null) return 'Te lo dejaste para esta hora.';
  final dv = _diaLima(v);
  final dc = _diaLima(cuando);
  final dias = dv.difference(dc).inDays;
  if (!v.isAfter(cuando)) return 'Ya se pasó la hora. Aún estás a tiempo.';
  if (dias == 0) return 'Vence hoy a las ${_hhmm(v)}.';
  if (dias == 1) return 'Vence mañana a las ${_hhmm(v)}.';
  return 'Vence en $dias días.';
}

/// Texto del recordatorio de un evento.
String cuerpoRecordatorioEvento(OcurrenciaAviso o, DateTime cuando) {
  final lugar = (o.ubicacion == null || o.ubicacion!.trim().isEmpty)
      ? ''
      : ', en ${o.ubicacion!.trim()}';
  if (o.todoElDia) return 'Es hoy$lugar.';
  final min = o.inicio.difference(cuando).inMinutes;
  if (min <= 0) return 'Empieza ahora$lugar.';
  if (min < 60) return 'Empieza en $min min, a las ${_hhmm(o.inicio)}$lugar.';
  final mismoDia = _diaLima(o.inicio) == _diaLima(cuando);
  return mismoDia
      ? 'Hoy a las ${_hhmm(o.inicio)}$lugar.'
      : 'Mañana a las ${_hhmm(o.inicio)}$lugar.';
}

/// Título y cuerpo del resumen de la mañana del día de [cuando].
(String, String) textoResumenManana(
  DateTime cuando,
  List<TareaAviso> tareas,
  List<OcurrenciaAviso> eventos,
) {
  final dia = _diaLima(cuando);
  final delDia = tareas
      .where(
        (t) =>
            !t.completada && t.venceEn != null && _diaLima(t.venceEn!) == dia,
      )
      .toList();
  final evs = eventos.where((e) => _diaLima(e.inicio) == dia).toList()
    ..sort((a, b) => a.inicio.compareTo(b.inicio));
  if (delDia.isEmpty && evs.isEmpty) {
    return (
      'Buenos días',
      'Hoy no tienes nada agendado. Buen día para avanzar lo tuyo.',
    );
  }
  final partes = <String>[];
  if (evs.isNotEmpty) {
    partes.add(evs.length == 1 ? '1 evento' : '${evs.length} eventos');
  }
  if (delDia.isNotEmpty) {
    partes.add(delDia.length == 1 ? '1 tarea' : '${delDia.length} tareas');
  }
  final conHora = evs.where((e) => !e.todoElDia).toList();
  final primero = conHora.isNotEmpty
      ? ' Lo primero: ${conHora.first.titulo} a las ${_hhmm(conHora.first.inicio)}.'
      : '';
  return ('Buenos días', 'Hoy tienes ${partes.join(' y ')}.$primero');
}

/// Título y cuerpo del aviso de atrasadas (todas juntas en uno solo).
(String, String)? textoVencidas(List<TareaAviso> atrasadas) {
  if (atrasadas.isEmpty) return null;
  if (atrasadas.length == 1) {
    return (
      'Se te quedó una tarea atrás',
      '${atrasadas.first.titulo}. ¿La haces hoy o la mueves?',
    );
  }
  return (
    'Tienes ${atrasadas.length} tareas atrasadas',
    '${enumerar(atrasadas.map((t) => t.titulo).toList())}. '
        'Revísalas un momento y decide qué va hoy.',
  );
}

/// El recordatorio de una tarea, o `null` si no toca (hecha, sin hora o la
/// hora ya pasó). Lo usan el plan y el repositorio de tareas al guardar.
SolicitudAviso? solicitudRecordatorioTarea(TareaAviso t, DateTime ahora) {
  final r = t.recordarEn;
  if (t.completada || r == null || !r.isAfter(ahora)) return null;
  return SolicitudAviso(
    id: notifIdDe(t.id),
    canal: CanalNotif.recordatorios,
    titulo: t.titulo,
    cuerpo: cuerpoRecordatorioTarea(t, r),
    cuando: r,
    payload: 'tarea:${t.id}',
    acciones: AccionesAviso.tarea,
    grupo: GrupoAviso.sync,
  );
}

/// Cuándo avisar de una ocurrencia: su propio recordatorio o, si no trae
/// uno y tiene hora, `prefs.antesEvento` minutos antes de que empiece.
DateTime? recordatorioDeEvento(OcurrenciaAviso o, PreferenciasNotif prefs) {
  if (o.recordarEn != null) return o.recordarEn;
  if (o.todoElDia || prefs.antesEvento <= 0) return null;
  return o.inicio.subtract(Duration(minutes: prefs.antesEvento));
}

/// Todo lo que el sincronizador deja programado. Lo que está apagado en las
/// preferencias no se pide (las atrasadas y los recordatorios se filtran
/// además al materializar, por si cambian sin datos nuevos).
///
/// `ritualesPush`: rituales que el servidor todavía manda por push (`config_rituales` con
/// `activo`): 'briefing', 'cierre', 'repaso'. Mientras sigan activos allá,
/// el teléfono no programa su copia local, así llega uno solo.
List<SolicitudAviso> planSincronizado({
  required List<TareaAviso> tareas,
  required List<OcurrenciaAviso> eventos,
  required PreferenciasNotif prefs,
  required DateTime ahora,
  Set<String> ritualesPush = const {},
}) {
  final fuera = <SolicitudAviso>[];

  // 1) Recordatorios de tareas (a la hora que pusiste).
  for (final t in tareas) {
    final s = solicitudRecordatorioTarea(t, ahora);
    if (s != null) fuera.add(s);
  }

  // 2) Recordatorios de eventos (cada ocurrencia con su id).
  for (final o in eventos) {
    final r = recordatorioDeEvento(o, prefs);
    if (r == null || !r.isAfter(ahora)) continue;
    fuera.add(
      SolicitudAviso(
        id: o.notifId,
        canal: CanalNotif.recordatorios,
        titulo: o.titulo,
        cuerpo: cuerpoRecordatorioEvento(o, r),
        cuando: r,
        payload: 'evento:${o.eventoId}',
        acciones: AccionesAviso.posponer,
        grupo: GrupoAviso.sync,
      ),
    );
  }

  // 3) Atrasadas: una sola notificación al día, con lo que esté vencido a
  //    esa hora (si no hay nada, no se manda).
  if (prefs.vencidas) {
    final horas = proximasHoras(ahora, prefs.horaVencidas, kDiasVencidas);
    for (var i = 0; i < horas.length; i++) {
      final h = horas[i];
      final atrasadas =
          tareas
              .where(
                (t) =>
                    !t.completada &&
                    t.venceEn != null &&
                    t.venceEn!.isBefore(h),
              )
              .toList()
            ..sort((a, b) => a.venceEn!.compareTo(b.venceEn!));
      final texto = textoVencidas(atrasadas);
      if (texto == null) continue;
      fuera.add(
        SolicitudAviso(
          id: idVencidas(i),
          canal: CanalNotif.vencidas,
          titulo: texto.$1,
          cuerpo: texto.$2,
          cuando: h,
          payload: 'vencidas',
          acciones: AccionesAviso.vencidas,
          grupo: GrupoAviso.sync,
          exacto: false,
        ),
      );
    }
  }

  // 4) Resumen de la mañana con lo de ese día. Si el servidor todavía manda
  //    el suyo por push, no se duplica: queda solo el del servidor.
  if (prefs.manana && !ritualesPush.contains('briefing')) {
    final horas = proximasHoras(ahora, prefs.horaManana, kDiasResumen);
    for (var i = 0; i < horas.length; i++) {
      final (t, c) = textoResumenManana(horas[i], tareas, eventos);
      fuera.add(
        SolicitudAviso(
          id: idResumenManana(i),
          canal: CanalNotif.resumen,
          titulo: t,
          cuerpo: c,
          cuando: horas[i],
          payload: 'manana',
          grupo: GrupoAviso.sync,
        ),
      );
    }
  }

  // 5) Cierre del día: suave, todos los días (lo repite el sistema).
  if (prefs.cierre && !ritualesPush.contains('cierre')) {
    fuera.add(
      SolicitudAviso(
        id: idCierreDia,
        canal: CanalNotif.resumen,
        titulo: '¿Cerramos el día?',
        cuerpo:
            'Anota tres cosas que sí hiciste y suelta lo que traes en la '
            'cabeza. Son dos minutos.',
        cuando: proximasHoras(ahora, prefs.horaCierre, 1).first,
        repite: RepiteAviso.diaria,
        payload: 'cierre_dia',
        grupo: GrupoAviso.sync,
      ),
    );
  }

  // 6) Tu semana: domingo 19:00.
  if (prefs.semana && !ritualesPush.contains('repaso')) {
    var d = proximasHoras(ahora, const HoraDia(19, 0), 8);
    d = d.where((x) => ahoraLima(x).weekday == DateTime.sunday).toList();
    if (d.isNotEmpty) {
      fuera.add(
        SolicitudAviso(
          id: idTuSemana,
          canal: CanalNotif.resumen,
          titulo: 'Tu semana',
          cuerpo: 'Mira cómo te fue y elige el foco de la próxima.',
          cuando: d.first,
          repite: RepiteAviso.semanal,
          payload: 'semana',
          grupo: GrupoAviso.sync,
          politica: PoliticaSilencio.mover,
          exacto: false,
        ),
      );
    }
  }
  return fuera;
}

/// Ids de tareas aún pendientes (para soltar los pospuestos de tareas que ya
/// hiciste o borraste).
Set<String> idsTareasPendientes(List<TareaAviso> tareas) => {
  for (final t in tareas)
    if (!t.completada) t.id,
};

/// ¿Este pospuesto sigue teniendo sentido? Si es de una tarea que ya no está
/// pendiente, no.
bool pospuestoVigente(SolicitudAviso s, Set<String> tareasPendientes) {
  final p = s.payload;
  if (p == null || !p.startsWith('tarea:')) return true;
  return tareasPendientes.contains(p.substring('tarea:'.length));
}
