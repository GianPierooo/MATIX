/// Lógica PURA de las notificaciones locales de Matix: qué se programa, a qué
/// hora, en qué canal, cómo se respetan las horas de silencio, cómo se agrupan
/// las atrasadas y a dónde se mueve un aviso al posponerlo.
///
/// Nada de plugins aquí: `NotificacionesService` toma estas solicitudes y las
/// entrega al sistema. Todas las horas "de reloj" son de Lima (ver
/// `core/comandos/fechas_es.dart`): `cuando` siempre es un INSTANTE real.
library;

import 'package:matix/core/formatos.dart';
import '../comandos/fechas_es.dart' show ahoraLima, limaAInstante;
import '../notif_id.dart';
import 'nivel_aviso.dart';
import 'orden_dia.dart';
import 'preferencias_notif.dart';

export 'nivel_aviso.dart';
export 'orden_dia.dart';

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

  finanzas('matix_finanzas', 'Finanzas', 'Topes de gasto y presupuestos.'),

  /// Pagos programados: el que viene, el que vence hoy y el atrasado, con
  /// "Ya pagué" en la misma notificación.
  pagos(
    'matix_pagos',
    'Pagos',
    'Pago que viene, que vence hoy o que se pasó. Con botón Ya pagué.',
  ),

  /// Metas: la que va más atrasada y el avance del domingo.
  metas('matix_metas', 'Metas', 'Cómo van tus metas, sin presión.'),

  /// Entreno: hoy toca, fin del descanso y campana de rounds. Suena con la
  /// pantalla apagada.
  ejercicio(
    'matix_ejercicio',
    'Ejercicio',
    'Hoy toca entreno, fin del descanso y campana de rounds.',
  ),

  /// Hora de dormir y rutina de la noche. La alarma de despertar es nativa
  /// (canal matix_alarma) y no pasa por aquí.
  sueno('matix_sueno', 'Sueño', 'Hora de dormir y rutina de la noche.'),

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
    CanalNotif.pagos => p.pagos,
    CanalNotif.metas => p.metas,
    CanalNotif.ejercicio => p.ejercicio,
    CanalNotif.sueno => p.sueno,
    CanalNotif.nutricion => p.nutricion,
  };

  /// Cuántos avisos (no repetidos) de este canal pueden sonar en un mismo
  /// día de Lima. `null` = sin tope (lo que tú pusiste a una hora).
  int? get topeDiario => switch (this) {
    CanalNotif.recordatorios => null,
    CanalNotif.resumen => null,
    CanalNotif.vencidas => 1,
    CanalNotif.finanzas => 2,
    CanalNotif.pagos => 3,
    CanalNotif.metas => 1,
    CanalNotif.ejercicio => null,
    CanalNotif.sueno => null,
    CanalNotif.nutricion => 6,
  };

  /// Nivel cuando el aviso no trae uno (los guardados de antes).
  NivelAviso get nivel => switch (this) {
    CanalNotif.vencidas => NivelAviso.urgente,
    CanalNotif.recordatorios ||
    CanalNotif.pagos ||
    CanalNotif.finanzas => NivelAviso.importante,
    _ => NivelAviso.normal,
  };

  /// Si varios avisos de este canal caen a la misma hora, van en uno solo
  /// ("3 cosas para las 9:00: …").
  bool get agrupa =>
      this == CanalNotif.recordatorios || this == CanalNotif.pagos;

  /// Qué hacer si cae en horas de silencio, por defecto.
  PoliticaSilencio get politica => switch (this) {
    CanalNotif.recordatorios => PoliticaSilencio.respetar,
    CanalNotif.resumen => PoliticaSilencio.respetar,
    CanalNotif.vencidas => PoliticaSilencio.mover,
    CanalNotif.finanzas => PoliticaSilencio.mover,
    CanalNotif.pagos => PoliticaSilencio.mover,
    CanalNotif.metas => PoliticaSilencio.mover,
    CanalNotif.ejercicio => PoliticaSilencio.respetar,
    CanalNotif.sueno => PoliticaSilencio.respetar,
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

  /// Pagos: Ya pagué (abre la confirmación) / Mañana.
  pago,

  /// Hora de ir a la cama: "Me voy a dormir" (registra la hora).
  dormir,

  /// Cobros: Ya lo recibí / Mañana.
  cobro,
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
    this.clave,
    this.lineas,
    this.prioridad = false,
    NivelAviso? nivel,
    this.tituloPublico,
    this.cuerpoPublico,
    this.callado = false,
  }) : _politica = politica,
       _nivel = nivel;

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

  /// Qué cosa recuerda ('nutricion-agua', 'nutricion-almuerzo'…). Si ya lo
  /// hiciste (ver [materializar], `hechos`), no suena hasta que toque otra
  /// vez.
  final String? clave;

  /// Líneas para el estilo grande de Android (avisos agrupados).
  final List<String>? lineas;

  /// Suena sí o sí a su hora: sin horas de silencio, sin silencio de sueño,
  /// sin tope diario y sin agrupar (fin del descanso, campana de rounds).
  final bool prioridad;

  PoliticaSilencio get politica => _politica ?? canal.politica;

  final NivelAviso? _nivel;

  /// Lo que se ve en la notificación si no quieres montos ni nombres de
  /// deudas a la vista ([PreferenciasNotif.montosEnAvisos] apagado). `null` =
  /// el mismo texto, con los montos tapados ([ocultarMontos]).
  final String? tituloPublico;
  final String? cuerpoPublico;

  /// Entra a la barra sin sonar ni vibrar (choca con otro, ya sonaron
  /// muchos ese día, o lo bajaste). Lo Urgente nunca entra callado.
  final bool callado;

  /// Urgente, Importante o Normal. Lo pone quien arma el aviso; los
  /// guardados de antes (sin nivel) lo deducen del canal.
  NivelAviso get nivel => _nivel ?? canal.nivel;

  SolicitudAviso copyWith({
    int? id,
    DateTime? cuando,
    String? titulo,
    String? cuerpo,
    String? grupo,
    PoliticaSilencio? politica,
    NivelAviso? nivel,
    bool? callado,
    String? payload,
  }) => SolicitudAviso(
    id: id ?? this.id,
    canal: canal,
    titulo: titulo ?? this.titulo,
    cuerpo: cuerpo ?? this.cuerpo,
    cuando: cuando ?? this.cuando,
    repite: repite,
    payload: payload ?? this.payload,
    acciones: acciones,
    grupo: grupo ?? this.grupo,
    politica: politica ?? _politica,
    exacto: exacto,
    clave: clave,
    lineas: lineas,
    prioridad: prioridad,
    nivel: nivel ?? _nivel,
    tituloPublico: tituloPublico,
    // Un cuerpo nuevo (rehecho) ya no trae datos privados.
    cuerpoPublico: cuerpo != null ? null : cuerpoPublico,
    callado: callado ?? this.callado,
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
    if (clave != null) 'k': clave,
    if (lineas != null) 'l': lineas,
    if (prioridad) 'u': true,
    if (_nivel != null) 'n': _nivel.name,
    if (tituloPublico != null) 'tp': tituloPublico,
    if (cuerpoPublico != null) 'bp': cuerpoPublico,
    if (callado) 'q': true,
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
        clave: j['k'] as String?,
        lineas: (j['l'] as List?)?.cast<String>(),
        prioridad: (j['u'] as bool?) ?? false,
        nivel: NivelAviso.deNombre(j['n'] as String?),
        tituloPublico: j['tp'] as String?,
        cuerpoPublico: j['bp'] as String?,
        callado: (j['q'] as bool?) ?? false,
      );
    } catch (_) {
      return null;
    }
  }
}

// ─── Pantalla bloqueada ──────────────────────────────────────────────────

final _monto = RegExp(r'S/\s?\d[\d,]*(\.\d+)?');

/// "S/ 120.00" → "S/ ***".
String ocultarMontos(String texto) => texto.replaceAll(_monto, 'S/ ***');

/// Título, cuerpo y líneas tal como van a la notificación del sistema.
({String titulo, String cuerpo, List<String>? lineas}) textoNotificacion(
  SolicitudAviso s, {
  required bool montos,
}) {
  if (montos) return (titulo: s.titulo, cuerpo: s.cuerpo, lineas: s.lineas);
  final privado = s.tituloPublico != null || s.cuerpoPublico != null;
  return (
    titulo: ocultarMontos(s.tituloPublico ?? s.titulo),
    cuerpo: ocultarMontos(s.cuerpoPublico ?? s.cuerpo),
    // Las líneas de un aviso con datos privados (pagos juntos) los traen:
    // se muestra solo el cuerpo.
    lineas: privado ? null : s.lineas?.map(ocultarMontos).toList(),
  );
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
///
/// Para no molestar:
/// - [hechos] (`clave` → hasta cuándo): lo que ya hiciste no suena antes de
///   esa hora (un repetido salta a su siguiente vez).
/// - Varios avisos del mismo canal agrupable a la misma hora salen en uno
///   solo ([agruparAvisos]).
/// - Cada canal automático tiene un tope de avisos por día
///   ([CanalNotif.topeDiario]); entran los primeros del día.
List<SolicitudAviso> materializar(
  Iterable<SolicitudAviso> registro,
  PreferenciasNotif prefs,
  DateTime ahora, {
  int? tope,
  Map<String, DateTime> hechos = const {},
  List<FranjaSueno> sueno = const [],
  List<FranjaOcupado> ocupado = const [],
  Map<String, AjusteAprendido> aprendido = const {},
  List<SolicitudAviso> pasados = const [],
}) {
  final repetidos = <SolicitudAviso>[];
  // Lo repetido por el sistema (agua, comidas) que se arma día por día.
  final porDia = <SolicitudAviso>[];
  var unicos = <SolicitudAviso>[];
  final vistos = <int>{};
  for (final s in registro) {
    if (!vistos.add(s.id)) continue; // sin duplicados por id
    if (!s.canal.encendidoEn(prefs)) continue;
    final hechoHasta = s.clave == null ? null : hechos[s.clave];
    if (s.prioridad) {
      final c = proximoDisparo(s, ahora);
      if (s.repite != RepiteAviso.ninguna || c.isAfter(ahora)) {
        repetidos.add(s.copyWith(cuando: c));
      }
      continue;
    }
    if (s.repite != RepiteAviso.ninguna) {
      var r = s;
      if (enSilencio(r.cuando, prefs)) {
        if (r.politica == PoliticaSilencio.omitir) continue;
        if (r.politica == PoliticaSilencio.mover) {
          r = r.copyWith(cuando: fueraDeSilencio(r.cuando, prefs));
        }
      }
      final desde = hechoHasta != null && hechoHasta.isAfter(ahora)
          ? hechoHasta
          : ahora;
      porDia.add(r.copyWith(cuando: proximoDisparo(r, desde)));
      continue;
    }
    var cuando = s.cuando;
    if (enSilencio(cuando, prefs)) {
      if (s.politica == PoliticaSilencio.omitir) continue;
      if (s.politica == PoliticaSilencio.mover) {
        cuando = fueraDeSilencio(cuando, prefs);
      }
    }
    // Mientras duermes no suena nada (salvo el canal Sueño): lo que se
    // salta en silencio se salta; lo demás espera a que te despiertes.
    if (s.canal != CanalNotif.sueno) {
      final f = franjaDe(cuando, sueno);
      if (f != null) {
        // Un evento ya pasó cuando despiertas: avisar "Empieza ahora" a las
        // 6:00 de algo de las 23:30 confunde. Se salta (como lo omitible).
        if (s.politica == PoliticaSilencio.omitir || esDeEvento(s)) continue;
        // El cierre del día es para antes de dormir: a las 6:00 ya no sirve.
        cuando = s.payload == kPayloadCierre
            ? f.inicio.subtract(kCierreAntesDeDormir)
            : f.fin;
      }
    }
    if (!cuando.isAfter(ahora)) continue;
    if (hechoHasta != null && cuando.isBefore(hechoHasta)) continue;
    if (cuando == s.cuando) {
      unicos.add(s);
    } else if (cuando == franjaDe(s.cuando, sueno)?.fin &&
        tareaDeAviso(s) != null) {
      // Una tarea que caía mientras dormías: el texto de entonces ("vence
      // mañana") ya no vale a la hora de despertar.
      unicos.add(
        s.copyWith(cuando: cuando, cuerpo: cuerpoTareaAlDespertar(s.cuando)),
      );
    } else {
      unicos.add(s.copyWith(cuando: cuando));
    }
  }
  for (final s in expandirRepetidos(porDia, ahora, hechos: hechos)) {
    final f = s.canal == CanalNotif.sueno ? null : franjaDe(s.cuando, sueno);
    if (f == null) {
      unicos.add(s);
    } else if (s.politica != PoliticaSilencio.omitir) {
      unicos.add(s.copyWith(cuando: f.fin));
    }
  }
  unicos.sort((a, b) => a.cuando.compareTo(b.cuando));
  // Menos y mejor (ver orden_dia.dart), en este orden.
  unicos = aplicarAprendido(unicos, aprendido, ahora: ahora);
  unicos = fundirNoche(
    desayunoAlDespertar(unicos, sueno, ahora: ahora),
    cerradoHasta: hechos[kClaveCierre],
  );
  unicos = esperarOcupado(unicos, ocupado, sueno: sueno, ahora: ahora);
  unicos = juntarCercanos(
    aguaMedida(unicos, anotadaHasta: hechos[kClaveAguaAnotada]),
  );
  unicos = topeNormal(
    aplicarTopeDiario(agruparAvisos(unicos)),
    pasados: pasados,
    ahora: ahora,
  );
  unicos = topeSonoros(
    noChocar(unicos),
    yaSonaron: sonaronHoy(pasados, ahora),
    ahora: ahora,
  );
  unicos = conInsistencia(unicos, sueno: sueno);
  if (tope == null) return [...repetidos, ...unicos];
  final libres = (tope - repetidos.length).clamp(0, unicos.length);
  if (libres >= unicos.length) return [...repetidos.take(tope), ...unicos];
  // No cabe todo (iPhone, 64): entra todo lo de las próximas
  // [kHorizonteSeguro]; después, lo Urgente y lo Importante de los próximos
  // [kHorizonteSinAbrir]; y luego lo demás, lo más cercano primero. Al abrir
  // la app se rehace.
  int rango(SolicitudAviso s) {
    if (s.cuando.isBefore(ahora.add(kHorizonteSeguro))) return 0;
    if (s.nivel != NivelAviso.normal &&
        s.cuando.isBefore(ahora.add(kHorizonteSinAbrir))) {
      return 1;
    }
    return 2;
  }

  final elegidos =
      ([...unicos]..sort((a, b) {
            final r = rango(a).compareTo(rango(b));
            return r != 0 ? r : a.cuando.compareTo(b.cuando);
          }))
          .take(libres)
          .toList()
        ..sort((a, b) => a.cuando.compareTo(b.cuando));
  return [...repetidos.take(tope), ...elegidos];
}

/// En el iPhone, lo que cae en este plazo entra siempre (si cabe).
const kHorizonteSeguro = Duration(hours: 24);

/// Y lo Urgente e Importante de estos días va antes que lo Normal (por si
/// no abres la app en ese tiempo).
const kHorizonteSinAbrir = Duration(days: 3);

/// Payload del cierre del día.
const kPayloadCierre = 'cierre_dia';

/// Si el cierre del día cae mientras duermes, sale esto antes de acostarte.
const kCierreAntesDeDormir = Duration(minutes: 30);

/// Id de la tarea de un aviso `tarea:<id>` (o `null`).
String? tareaDeAviso(SolicitudAviso s) {
  final p = s.payload;
  return p != null && p.startsWith('tarea:') ? p.substring(6) : null;
}

/// Texto de una tarea cuyo recordatorio caía mientras dormías ([era]).
String cuerpoTareaAlDespertar(DateTime era) =>
    conPunto('La pusiste para las ${_hhmm(era)} y no te quise despertar');

/// ¿Recuerda un evento (que tiene su propia hora y no se puede correr)?
bool esDeEvento(SolicitudAviso s) => s.payload?.startsWith('evento:') ?? false;

/// Una franja de sueño (instantes reales). La arma la sección Sueño.
typedef FranjaSueno = ({DateTime inicio, DateTime fin});

/// La franja de sueño que contiene [instante], o `null`.
FranjaSueno? franjaDe(DateTime instante, List<FranjaSueno> franjas) {
  for (final f in franjas) {
    if (!instante.isBefore(f.inicio) && instante.isBefore(f.fin)) return f;
  }
  return null;
}

/// Junta los avisos de un canal agrupable ([CanalNotif.agrupa]) que caen en
/// el mismo minuto: "3 cosas para las 9:00" con la lista en el estilo
/// grande. Se queda con el id más bajo (estable entre pasadas). Recibe y
/// devuelve la lista ordenada por hora.
List<SolicitudAviso> agruparAvisos(List<SolicitudAviso> ordenados) {
  final grupos = <String, List<SolicitudAviso>>{};
  final orden = <String>[];
  for (final s in ordenados) {
    // Lo Urgente nunca se junta: sale solo, con sus botones.
    final k = s.canal.agrupa && s.nivel != NivelAviso.urgente
        ? '${s.canal.id}@${s.cuando.millisecondsSinceEpoch ~/ 60000}'
        : 'solo@${s.id}';
    (grupos[k] ??= []).add(s);
    if (grupos[k]!.length == 1) orden.add(k);
  }
  return [
    for (final k in orden)
      grupos[k]!.length == 1 ? grupos[k]!.single : avisoAgrupado(grupos[k]!),
  ];
}

/// Un solo aviso con todos los de [varios] (mismo canal, misma hora).
SolicitudAviso avisoAgrupado(List<SolicitudAviso> varios) {
  final primero = varios.reduce((a, b) => a.id <= b.id ? a : b);
  final n = varios.length;
  final titulos = [for (final s in varios) s.titulo];
  final esPago = primero.canal == CanalNotif.pagos;
  return SolicitudAviso(
    id: primero.id,
    canal: primero.canal,
    titulo: esPago
        ? '$n pagos para revisar'
        : '$n cosas para las ${_hhmm(primero.cuando)}',
    // Pagos distintos son frases distintas: una por cosa, con su punto.
    cuerpo: esPago
        ? frases(titulos)
        : conPunto(
            enumerar(
              partesJuntas(
                titulos,
                minusculas: primero.canal != CanalNotif.recordatorios,
              ),
            ),
          ),
    cuando: primero.cuando,
    payload: esPago ? 'pagos' : 'hoy',
    grupo: primero.grupo,
    politica: PoliticaSilencio.respetar,
    exacto: varios.any((s) => s.exacto),
    lineas: [for (final s in varios) '${s.titulo}: ${s.cuerpo}'],
    nivel: varios.map((s) => s.nivel).reduce((a, b) => a.max(b)),
    cuerpoPublico:
        varios.any((s) => s.tituloPublico != null || s.cuerpoPublico != null)
        ? (esPago
              ? frases([for (final s in varios) s.tituloPublico ?? s.titulo])
              : conPunto(
                  enumerar([
                    for (final s in varios) s.tituloPublico ?? s.titulo,
                  ]),
                ))
        : null,
  );
}

/// Cosas distintas, una frase cada una: "¿Te llegó Sueldo? Era para el 8 de
/// enero. Paga Luz, venció el 6 de enero." Más de [max]: "Y 2 más."
String frases(List<String> items, {int max = 3}) {
  final vis = [for (final t in items.take(max)) conPunto(t)];
  final resto = items.length - vis.length;
  return [...vis, if (resto > 0) 'Y $resto más.'].join(' ');
}

/// Deja como máximo [CanalNotif.topeDiario] avisos por canal y día de Lima
/// (los primeros del día). Recibe y devuelve la lista ordenada por hora.
List<SolicitudAviso> aplicarTopeDiario(List<SolicitudAviso> ordenados) {
  final cuenta = <String, int>{};
  final fuera = <SolicitudAviso>[];
  for (final s in ordenados) {
    final max = s.canal.topeDiario;
    if (max == null) {
      fuera.add(s);
      continue;
    }
    final k = '${s.canal.id}@${_diaLima(s.cuando).millisecondsSinceEpoch}';
    final n = (cuenta[k] ?? 0) + 1;
    cuenta[k] = n;
    if (n <= max) fuera.add(s);
  }
  return fuera;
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

  /// Pagos: abre Matix con la confirmación ("¿Ya pagaste Luz?"). Nunca
  /// registra plata sin que lo confirmes en la app.
  static const pague = 'n_pague';
  static const etiquetaPague = 'Ya pagué';
  static const etiquetaRecibi = 'Ya lo recibí';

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

  /// Sueño: "Me voy a dormir" (abre la app y registra la hora).
  static const dormir = 'n_dormir';
  static const etiquetaDormir = 'Me voy a dormir';

  /// Botones que abren la app (los atiende main.dart, no el fondo).
  static const abrenApp = {elegir, verVencidas, moverHoy, dormir, pague};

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
    this.prioridad,
  });
  final String id;
  final String titulo;
  final DateTime? venceEn;
  final DateTime? recordarEn;
  final bool completada;

  /// 'alta', 'media' o 'baja' (la que le pusiste a la tarea).
  final String? prioridad;

  Map<String, dynamic> toJson() => {
    'id': id,
    't': titulo,
    if (venceEn != null) 'v': venceEn!.toUtc().toIso8601String(),
    if (recordarEn != null) 'r': recordarEn!.toUtc().toIso8601String(),
    if (completada) 'c': true,
    if (prioridad != null) 'p': prioridad,
  };

  static TareaAviso fromJson(Map<String, dynamic> j) => TareaAviso(
    id: j['id'] as String,
    titulo: j['t'] as String,
    venceEn: j['v'] == null ? null : DateTime.parse(j['v'] as String),
    recordarEn: j['r'] == null ? null : DateTime.parse(j['r'] as String),
    completada: (j['c'] as bool?) ?? false,
    prioridad: j['p'] as String?,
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
    this.variosDias = false,
    this.repetido = false,
    this.fin,
  });
  final String eventoId;
  final String titulo;
  final DateTime inicio;
  final int notifId;
  final DateTime? recordarEn;
  final bool todoElDia;
  final String? ubicacion;

  /// Ocupa más de un día (vacaciones, un viaje, un bloque largo).
  final bool variosDias;

  /// Se repite (serie, instancia de una serie de Google o el mismo título en
  /// varios días): Despertar, A DORMIR, DOMINGO descanso.
  final bool repetido;

  /// Cuándo termina (si se sabe): para no avisar lo Normal en la oficina.
  final DateTime? fin;

  OcurrenciaAviso conRepetido(bool r) => OcurrenciaAviso(
    eventoId: eventoId,
    titulo: titulo,
    inicio: inicio,
    notifId: notifId,
    recordarEn: recordarEn,
    todoElDia: todoElDia,
    ubicacion: ubicacion,
    variosDias: variosDias,
    repetido: r,
    fin: fin,
  );

  Map<String, dynamic> toJson() => {
    'e': eventoId,
    't': titulo,
    'i': inicio.toUtc().toIso8601String(),
    'n': notifId,
    if (recordarEn != null) 'r': recordarEn!.toUtc().toIso8601String(),
    if (todoElDia) 'd': true,
    if (ubicacion != null) 'u': ubicacion,
    if (variosDias) 'v': true,
    if (repetido) 'x': true,
    if (fin != null) 'f': fin!.toUtc().toIso8601String(),
  };

  static OcurrenciaAviso fromJson(Map<String, dynamic> j) => OcurrenciaAviso(
    eventoId: j['e'] as String,
    titulo: j['t'] as String,
    inicio: DateTime.parse(j['i'] as String),
    notifId: j['n'] as int,
    recordarEn: j['r'] == null ? null : DateTime.parse(j['r'] as String),
    todoElDia: (j['d'] as bool?) ?? false,
    ubicacion: j['u'] as String?,
    variosDias: (j['v'] as bool?) ?? false,
    repetido: (j['x'] as bool?) ?? false,
    fin: j['f'] == null ? null : DateTime.parse(j['f'] as String),
  );
}

// ─── Cosas de un día sin hora (tareas y eventos de día entero) ───────────

/// ¿Ese plazo es "sin hora"? Igual que Hoy y la Agenda: vence a las 23:59 o
/// a medianoche de Lima.
bool venceSinHora(DateTime v) {
  final p = ahoraLima(v);
  return (p.hour == 23 && p.minute == 59) || (p.hour == 0 && p.minute == 0);
}

/// Pendientes de [dia] (fecha de Lima a medianoche UTC) sin hora, en el
/// orden en que vienen.
List<TareaAviso> tareasSinHoraDelDia(List<TareaAviso> tareas, DateTime dia) => [
  for (final t in tareas)
    if (!t.completada &&
        t.venceEn != null &&
        venceSinHora(t.venceEn!) &&
        _diaLima(t.venceEn!) == dia)
      t,
];

/// Pendientes cuyo plazo ya pasó a las [h], sin contar las de ese mismo día
/// sin hora (esas son "de hoy", no atrasadas). Las más viejas primero.
List<TareaAviso> atrasadasA(List<TareaAviso> tareas, DateTime h) {
  final dia = _diaLima(h);
  return tareas
      .where(
        (t) =>
            !t.completada &&
            t.venceEn != null &&
            t.venceEn!.isBefore(h) &&
            !(venceSinHora(t.venceEn!) && _diaLima(t.venceEn!) == dia),
      )
      .toList()
    ..sort((a, b) => a.venceEn!.compareTo(b.venceEn!));
}

final _pareceDescanso = RegExp(
  r'vacaci|descanso|feriado|libre|despertar|dormir|franco',
  caseSensitive: false,
);

final _rutinaSueno = RegExp(r'dormir|despert|levant', caseSensitive: false);

/// "A DORMIR", "Despertar": la rutina de Sueño puesta como evento. El
/// resumen de la mañana no la cuenta ("Lo primero: A DORMIR" no sirve).
bool esRutinaDeSueno(String titulo) => _rutinaSueno.hasMatch(titulo);

/// ¿Un evento de día entero que vale avisar la víspera? Cumpleaños,
/// exámenes, entregas, citas: de un solo día, que no se repite y que no es
/// un descanso.
bool esDiaEspecial(OcurrenciaAviso o) =>
    o.todoElDia &&
    !o.variosDias &&
    !o.repetido &&
    !_pareceDescanso.hasMatch(o.titulo);

/// Marca como [OcurrenciaAviso.repetido] las que tienen el mismo título en
/// otro día de la lista (los repetidos de Google que llegan sueltos).
List<OcurrenciaAviso> marcarRepetidos(List<OcurrenciaAviso> occs) {
  final dias = <String, Set<DateTime>>{};
  String k(OcurrenciaAviso o) => o.titulo.trim().toLowerCase();
  for (final o in occs) {
    (dias[k(o)] ??= {}).add(_diaLima(o.inicio));
  }
  return [
    for (final o in occs)
      o.repetido || dias[k(o)]!.length < 2 ? o : o.conRepetido(true),
  ];
}

/// Eventos especiales de [dia], en orden.
List<OcurrenciaAviso> diasEspecialesDe(
  List<OcurrenciaAviso> eventos,
  DateTime dia,
) => [
  for (final o in eventos)
    if (esDiaEspecial(o) && _diaLima(o.inicio) == dia) o,
];

/// Ids fijos de los avisos del sincronizador.
int idResumenManana(int dia) => notifIdDeNudge('rediseno-manana', dia);

/// Cierre del día [dia] días adelante (el 0 es el id del cierre repetido de
/// antes, así lo reemplaza).
int idCierre(int dia) => notifIdDeNudge('rediseno-cierre', dia);
final int idCierreDia = idCierre(0);
final int idTuSemana = notifIdDeNudge('rediseno-semana', 0);
int idVencidas(int dia) => notifIdDeNudge('vencidas-del-dia', dia);

/// Aviso de las 8 de la noche con lo de hoy sin hora que llegó tarde.
final int idNocheHoy = notifIdDeNudge('hoy-sin-hora-noche', 0);

/// Víspera de los eventos de día entero de [dia] días adelante.
int idVispera(int dia) => notifIdDeNudge('vispera-dia-entero', dia);

/// Días hacia adelante que se dejan programados el resumen y las atrasadas.
/// Cada vez que abres la app se rehacen con los datos frescos.
const kDiasResumen = 7;
const kDiasVencidas = 3;

/// Lo de hoy sin hora que se creó después del aviso de la tarde: a esta
/// hora. Más tarde ya entra al cierre del día.
const kHoraNoche = HoraDia(20, 0);

/// La víspera de un cumpleaños, examen o cita de día entero (Lima).
const kHoraVispera = HoraDia(19, 0);

/// Los avisos que salen de la lista de tareas del día: la tarde (lo de hoy
/// sin hora y lo atrasado), la noche y el cierre. Se rehacen solos cuando
/// marcas algo como hecho desde la notificación.
Set<int> idsAvisosDeTareas() => {
  for (var i = 0; i < kDiasVencidas; i++) idVencidas(i),
  idNocheHoy,
  for (var i = 0; i < kDiasResumen; i++) idCierre(i),
};

String _hhmm(DateTime instante) {
  return horaMatix(ahoraLima(instante));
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
/// [s] con punto final, salvo que ya cierre con signo ("¿Ya almorzaste?"
/// no lleva "?.").
String conPunto(String s) =>
    RegExp(r'[.?!…]$').hasMatch(s.trimRight()) ? s : '$s.';

String enumerar(List<String> items, {int max = 3}) {
  if (items.isEmpty) return '';
  final vis = items.take(max).toList();
  final resto = items.length - vis.length;
  if (resto > 0) return '${vis.join(', ')} y $resto más';
  if (vis.length == 1) return vis.first;
  return '${vis.sublist(0, vis.length - 1).join(', ')} '
      '${conjuncion(vis.last)} ${vis.last}';
}

/// "y" o "e" delante de [siguiente] ("Luz e Internet", "agua y hielo");
/// con [o], "o" o "u" ("siete u ocho"). Mira el sonido, no la letra: "hi"
/// + vocal ("hielo", "hierro") suena "y" y lleva "y".
String conjuncion(String siguiente, {bool o = false}) {
  final p = siguiente.replaceFirst(RegExp(r'^[¿¡"«(\s]+'), '').toLowerCase();
  if (o) {
    return RegExp(r'^h?[oóò]').hasMatch(p) ? 'u' : 'o';
  }
  return RegExp(r'^h?[iíì](?![aeiouáéíóú])').hasMatch(p) ? 'e' : 'y';
}

/// Texto del recordatorio de una tarea.
String cuerpoRecordatorioTarea(TareaAviso t, DateTime cuando) {
  final v = t.venceEn;
  if (v == null) return 'Te lo dejaste para esta hora.';
  final dv = _diaLima(v);
  final dc = _diaLima(cuando);
  final dias = dv.difference(dc).inDays;
  if (!v.isAfter(cuando)) return 'Ya se pasó la hora. Aún estás a tiempo.';
  if (venceSinHora(v)) {
    if (dias == 0) return 'Es para hoy.';
    if (dias == 1) return 'Es para mañana.';
    return 'Es para dentro de $dias días.';
  }
  if (dias == 0) return conPunto('Vence hoy a las ${_hhmm(v)}');
  if (dias == 1) return conPunto('Vence mañana a las ${_hhmm(v)}');
  return 'Vence en $dias días.';
}

/// Cierra con punto sin duplicarlo tras "p. m.".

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

/// Lo que el resumen de la mañana nombra del día de [cuando]: los eventos
/// especiales de día entero (cumpleaños, examen, cita) primero, luego las
/// tareas con hora (por hora) y las sin hora.
List<String> nombresDelDia(
  DateTime cuando,
  List<TareaAviso> tareas,
  List<OcurrenciaAviso> eventos,
) {
  final dia = _diaLima(cuando);
  final delDia =
      tareas
          .where(
            (t) =>
                !t.completada &&
                t.venceEn != null &&
                _diaLima(t.venceEn!) == dia,
          )
          .toList()
        ..sort((a, b) {
          final sa = venceSinHora(a.venceEn!), sb = venceSinHora(b.venceEn!);
          if (sa != sb) return sa ? 1 : -1;
          return a.venceEn!.compareTo(b.venceEn!);
        });
  return [
    for (final e in diasEspecialesDe(eventos, dia)) e.titulo,
    for (final t in delDia) t.titulo,
  ];
}

/// Título y cuerpo del resumen de la mañana del día de [cuando]. Nombra
/// hasta tres cosas ("y 2 más") y dice qué evento con hora va primero.
(String, String) textoResumenManana(
  DateTime cuando,
  List<TareaAviso> tareas,
  List<OcurrenciaAviso> eventos,
) {
  final dia = _diaLima(cuando);
  final nombres = nombresDelDia(cuando, tareas, eventos);
  final conHora =
      eventos
          .where(
            (e) =>
                !e.todoElDia &&
                _diaLima(e.inicio) == dia &&
                !esRutinaDeSueno(e.titulo),
          )
          .toList()
        ..sort((a, b) => a.inicio.compareTo(b.inicio));
  final primero = conHora.isEmpty
      ? ''
      : conPunto(
          'Lo primero: ${conHora.first.titulo} a las '
          '${_hhmm(conHora.first.inicio)}',
        );
  if (nombres.isNotEmpty) {
    return (
      'Buenos días',
      'Hoy: ${enumerar(nombres)}.${primero.isEmpty ? '' : ' $primero'}',
    );
  }
  if (conHora.isNotEmpty) {
    final n = conHora.length;
    return (
      'Buenos días',
      n == 1
          ? conPunto(
              'Hoy: ${conHora.first.titulo} a las '
              '${_hhmm(conHora.first.inicio)}',
            )
          : 'Hoy tienes $n eventos. $primero',
    );
  }
  return ('Buenos días', kNadaAgendado);
}

const kNadaAgendado =
    'Hoy no tienes nada agendado. Buen día para avanzar lo tuyo.';

/// Título y cuerpo del aviso de la tarde: lo de hoy sin hora que sigue
/// pendiente y lo atrasado, juntos en uno solo.
(String, String)? textoTarde(List<TareaAviso> hoy, List<TareaAviso> atrasadas) {
  if (hoy.isEmpty) return textoVencidas(atrasadas);
  final nombresHoy = enumerar([for (final t in hoy) t.titulo]);
  if (atrasadas.isEmpty) {
    return hoy.length == 1
        ? (
            'Haz hoy ${hoy.single.titulo}',
            'No tiene hora. ¿Ahora o la pasas a mañana?',
          )
        : (
            'Elige una de tus ${hoy.length} cosas de hoy',
            '$nombresHoy. Con una que hagas ya avanzas.',
          );
  }
  final m = atrasadas.length;
  return (
    'Elige qué va hoy: ${hoy.length} de hoy y $m '
        '${m == 1 ? 'pasada' : 'pasadas'}',
    'Hoy: $nombresHoy. Pasadas: '
        '${enumerar([for (final t in atrasadas) t.titulo])}.',
  );
}

/// Título y cuerpo del aviso de las 8 de la noche (lo de hoy sin hora que
/// llegó después del aviso de la tarde).
(String, String)? textoNoche(List<TareaAviso> hoy) {
  if (hoy.isEmpty) return null;
  return hoy.length == 1
      ? (
          'Haz ${hoy.single.titulo} o pásala a mañana',
          'Era para hoy y sigue pendiente.',
        )
      : (
          'Haz una o pasa a mañana tus ${hoy.length} cosas de hoy',
          '${enumerar([for (final t in hoy) t.titulo])}.',
        );
}

/// Cuerpo del cierre del día: si quedó algo de ese día sin hora, lo nombra.
String cuerpoCierre(List<TareaAviso> pendientesDelDia) {
  const base =
      'Anota tres cosas que sí hiciste y suelta lo que traes en la '
      'cabeza. Son dos minutos.';
  if (pendientesDelDia.isEmpty) return base;
  final n = pendientesDelDia.length;
  return 'Te ${n == 1 ? 'quedó' : 'quedaron'} '
      '${enumerar([for (final t in pendientesDelDia) t.titulo])}: '
      'pásal${n == 1 ? 'a' : 'as'} a mañana o suéltal${n == 1 ? 'a' : 'as'}. '
      'Luego anota tres cosas que sí hiciste.';
}

/// Título y cuerpo de la víspera de los eventos especiales de mañana.
(String, String)? textoVispera(List<OcurrenciaAviso> manana) {
  if (manana.isEmpty) return null;
  if (manana.length == 1) {
    final o = manana.single;
    final lugar = (o.ubicacion == null || o.ubicacion!.trim().isEmpty)
        ? ''
        : ' En ${o.ubicacion!.trim()}.';
    return ('Mañana: ${o.titulo}', 'Para que no te agarre de sorpresa.$lugar');
  }
  return (
    'Mañana tienes ${manana.length} cosas',
    '${enumerar([for (final o in manana) o.titulo])}. Déjalo listo desde hoy.',
  );
}

/// Título y cuerpo del aviso de atrasadas (todas juntas en uno solo).
(String, String)? textoVencidas(List<TareaAviso> atrasadas) {
  if (atrasadas.isEmpty) return null;
  if (atrasadas.length == 1) {
    return (
      'Decide qué haces con ${atrasadas.first.titulo}',
      'Se pasó su fecha. Hazla hoy o muévela a otro día.',
    );
  }
  return (
    'Ordena ${atrasadas.length} tareas que se pasaron',
    '${enumerar(atrasadas.map((t) => t.titulo).toList())}. '
        'Elige cuál va hoy.',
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
    nivel: nivelRecordatorioTarea(t, r),
  );
}

/// Urgente si a esa hora ya se pasó el plazo; Normal si la marcaste de
/// prioridad baja; si no, Importante (es de hoy y con hora).
NivelAviso nivelRecordatorioTarea(TareaAviso t, DateTime cuando) {
  final v = t.venceEn;
  if (v != null && !v.isAfter(cuando)) return NivelAviso.urgente;
  if (t.prioridad == 'baja') return NivelAviso.normal;
  return NivelAviso.importante;
}

/// Urgente si suena a [kMinutosPorEmpezar] o menos de que empiece; si no,
/// Importante.
/// Lo que se repite (la oficina, una clase) es rutina: Importante, sin
/// insistir.
NivelAviso nivelRecordatorioEvento(OcurrenciaAviso o, DateTime cuando) =>
    !o.todoElDia &&
        !o.repetido &&
        o.inicio.difference(cuando).inMinutes <= kMinutosPorEmpezar
    ? NivelAviso.urgente
    : NivelAviso.importante;

/// Cuándo avisar de una ocurrencia: su propio recordatorio o, si no trae
/// uno y tiene hora, `prefs.antesEvento` minutos antes de que empiece.
DateTime? recordatorioDeEvento(OcurrenciaAviso o, PreferenciasNotif prefs) {
  if (o.recordarEn != null) return o.recordarEn;
  if (o.todoElDia || prefs.antesEvento <= 0) return null;
  return o.inicio.subtract(Duration(minutes: prefs.antesEvento));
}

// ─── Pagos y metas ───────────────────────────────────────────────────────

/// Lo mínimo de un pago programado de Finanzas (`fin_programados`).
class PagoAviso {
  const PagoAviso({
    required this.id,
    required this.nombre,
    required this.monto,
    required this.fecha,
    this.esIngreso = false,
    this.avisarDiasAntes = 1,
    this.activo = true,
  });

  final String id;
  final String nombre;
  final double monto;

  /// Día del pago (fecha de pared de Lima; la hora no cuenta).
  final DateTime fecha;
  final bool esIngreso;
  final int avisarDiasAntes;
  final bool activo;

  /// `aaaa-mm-dd` del día del pago.
  String get fechaIso =>
      '${fecha.year.toString().padLeft(4, '0')}-'
      '${fecha.month.toString().padLeft(2, '0')}-'
      '${fecha.day.toString().padLeft(2, '0')}';

  /// Payload del aviso: abre Por pagar y lo usa "Ya pagué".
  String get payload => 'pago:$id:$fechaIso';

  /// Lee una fila de `fin_programados`. `null` si no sirve.
  static PagoAviso? deFila(Map<String, dynamic> j) {
    try {
      final f = DateTime.parse(j['proxima_fecha'] as String);
      return PagoAviso(
        id: j['id'] as String,
        nombre: j['nombre'] as String,
        monto: (j['monto'] as num).toDouble(),
        fecha: DateTime.utc(f.year, f.month, f.day),
        esIngreso: j['tipo'] == 'ingreso',
        avisarDiasAntes: (j['avisar_dias_antes'] as num?)?.toInt() ?? 1,
        activo: (j['activo'] as bool?) ?? true,
      );
    } catch (_) {
      return null;
    }
  }

  Map<String, dynamic> aFila() => {
    'id': id,
    'nombre': nombre,
    'monto': monto,
    'proxima_fecha': fechaIso,
    'tipo': esIngreso ? 'ingreso' : 'gasto',
    'avisar_dias_antes': avisarDiasAntes,
    'activo': activo,
  };
}

/// (id del programado, fecha esperada) de un payload `pago:<id>:<aaaa-mm-dd>`.
(String, String)? pagoDePayload(String? payload) {
  if (payload == null || !payload.startsWith('pago:')) return null;
  final resto = payload.substring('pago:'.length);
  final i = resto.lastIndexOf(':');
  if (i <= 0 || i == resto.length - 1) return null;
  return (resto.substring(0, i), resto.substring(i + 1));
}

/// Ids de los tres avisos de un pago (los dos primeros son los de siempre de
/// Finanzas, así se reemplazan y no se duplican).
int idPagoPrevio(String id) => notifIdDeNudge('fin-programado-$id', 0);
int idPagoDia(String id) => notifIdDeNudge('fin-programado-$id', 1);
int idPagoAtrasado(String id) => notifIdDeNudge('fin-programado-$id', 2);
List<int> idsPago(String id) => [
  idPagoPrevio(id),
  idPagoDia(id),
  idPagoAtrasado(id),
];

/// "S/ 1,234.50".
String soles(double monto) {
  final m = monto.abs();
  final entero = m.truncate();
  final cent = ((m - entero) * 100).round();
  final e = entero + (cent == 100 ? 1 : 0);
  final c = cent == 100 ? 0 : cent;
  final txt = e.toString();
  final b = StringBuffer();
  for (var i = 0; i < txt.length; i++) {
    if (i > 0 && (txt.length - i) % 3 == 0) b.write(',');
    b.write(txt[i]);
  }
  return 'S/ $b.${c.toString().padLeft(2, '0')}';
}

const _meses = [
  'enero',
  'febrero',
  'marzo',
  'abril',
  'mayo',
  'junio',
  'julio',
  'agosto',
  'setiembre',
  'octubre',
  'noviembre',
  'diciembre',
];

/// "6 de enero" de una fecha de pared.
String diaDeMes(DateTime d) => '${d.day} de ${_meses[d.month - 1]}';

/// Días después del vencimiento en que se recuerda un pago sin marcar.
const kDiasPagoAtrasado = [1, 3, 7];

/// Hora a la que avisan los pagos (Lima).
const kHoraPagos = HoraDia(9, 0);

/// Los avisos de un pago: unos días antes (si pediste), el mismo día y, si
/// se pasó sin marcarlo, uno al día siguiente. Todos con "Ya pagué".
List<SolicitudAviso> solicitudesPago(PagoAviso p, DateTime ahora) {
  if (!p.activo) return const [];
  final monto = soles(p.monto);
  final acciones = p.esIngreso ? AccionesAviso.cobro : AccionesAviso.pago;
  final boton = p.esIngreso ? 'Ya lo recibí' : 'Ya pagué';
  DateTime a9(DateTime dia) => limaAInstante(
    DateTime.utc(
      dia.year,
      dia.month,
      dia.day,
      kHoraPagos.hora,
      kHoraPagos.minuto,
    ),
  );
  // El cuerpo lleva el monto; en la pantalla bloqueada va sin él.
  SolicitudAviso sol(
    int id,
    String t,
    String resto,
    DateTime cuando, {
    NivelAviso nivel = NivelAviso.urgente,
    String? antes,
  }) => SolicitudAviso(
    id: id,
    canal: CanalNotif.pagos,
    titulo: t,
    cuerpo: '$monto${antes ?? '.'} $resto',
    cuando: cuando,
    payload: p.payload,
    acciones: acciones,
    grupo: GrupoAviso.sync,
    exacto: false,
    nivel: nivel,
    cuerpoPublico: resto,
  );
  String vencio(DateTime dia, int dias) =>
      dias == 1 ? 'venció ayer' : 'venció el ${diaDeMes(dia)}';
  SolicitudAviso atrasado(DateTime dia, int dias, DateTime cuando) => sol(
    idPagoAtrasado(p.id),
    p.esIngreso
        ? '¿Te llegó ${p.nombre}? Era para el ${diaDeMes(dia)}'
        : 'Paga ${p.nombre}, ${vencio(dia, dias)}',
    p.esIngreso
        ? 'Si ya te llegó, toca $boton.'
        : 'Si ya lo hiciste, toca $boton.',
    cuando,
  );
  final fuera = <SolicitudAviso>[];
  final hoy = _diaLima(ahora);
  final dia = DateTime.utc(p.fecha.year, p.fecha.month, p.fecha.day);
  if (dia.isBefore(hoy)) {
    // Ya se pasó y sigue sin marcarse: al día siguiente (Urgente), y luego
    // a los 3 y a los 7 días (Importante). No persigue todos los días: en
    // Hoy y en Por pagar sigue a la vista.
    for (final d in kDiasPagoAtrasado) {
      final cuando = a9(dia.add(Duration(days: d)));
      if (!cuando.isAfter(ahora)) continue;
      final a = atrasado(dia, d, cuando);
      fuera.add(
        d == 1 && !p.esIngreso ? a : a.copyWith(nivel: NivelAviso.importante),
      );
      break;
    }
    return fuera;
  }
  if (p.avisarDiasAntes > 0) {
    final n = p.avisarDiasAntes;
    final cuando = a9(dia.subtract(Duration(days: n)));
    final cuandoTxt = n == 1 ? 'mañana' : 'en $n días';
    if (cuando.isAfter(ahora)) {
      fuera.add(
        sol(
          idPagoPrevio(p.id),
          p.esIngreso
              ? 'Te llega ${p.nombre} $cuandoTxt'
              : 'Paga ${p.nombre} $cuandoTxt',
          'Cuando lo hagas, toca $boton y listo.',
          cuando,
          nivel: NivelAviso.importante,
        ),
      );
    }
  }
  final enDia = a9(dia);
  if (enDia.isAfter(ahora)) {
    fuera.add(
      sol(
        idPagoDia(p.id),
        p.esIngreso ? 'Hoy te llega ${p.nombre}' : 'Paga ${p.nombre} hoy',
        (p.esIngreso
            ? 'Si ya te llegó, toca $boton.'
            : 'Si ya lo hiciste, toca $boton.'),
        enDia,
        // Plata que te llega no es urgente (no insiste).
        nivel: p.esIngreso ? NivelAviso.importante : NivelAviso.urgente,
      ),
    );
  }
  final a = atrasado(dia, 1, a9(dia.add(const Duration(days: 1))));
  fuera.add(p.esIngreso ? a.copyWith(nivel: NivelAviso.importante) : a);
  return fuera;
}

/// Lo mínimo de una meta para avisar.
class MetaAviso {
  const MetaAviso({
    required this.id,
    required this.titulo,
    required this.avance,
    this.inicio,
    this.limite,
    this.atraso,
    this.detalle,
  });

  /// La línea de ritmo de la sección Metas ("Te faltan 2 esta semana").
  final String? detalle;

  final String id;
  final String titulo;

  /// De 0 a 1.
  final double avance;

  /// Atraso ya calculado por la sección Metas (0 a 1). Si viene, manda
  /// sobre lo que se deduce de [inicio] y [limite].
  final double? atraso;
  final DateTime? inicio;
  final DateTime? limite;

  /// Cuánto debería llevar hoy si avanzara parejo (0 a 1); `null` sin fechas.
  double? esperadoA(DateTime ahora) {
    final i = inicio;
    final l = limite;
    if (i == null || l == null || !l.isAfter(i)) return null;
    final f = ahora.difference(i).inMinutes / l.difference(i).inMinutes;
    return f.clamp(0.0, 1.0);
  }

  /// Cuánto va por detrás de lo esperado (0 si va al día o adelantada).
  double atrasoA(DateTime ahora) {
    if (atraso != null) return atraso!.clamp(0.0, 1.0);
    final e = esperadoA(ahora);
    if (e == null) return 0;
    return (e - avance).clamp(0.0, 1.0);
  }

  int get porcentaje => (avance.clamp(0.0, 1.0) * 100).round();

  Map<String, dynamic> toJson() => {
    'id': id,
    't': titulo,
    'a': avance,
    if (inicio != null) 'i': inicio!.toUtc().toIso8601String(),
    if (limite != null) 'l': limite!.toUtc().toIso8601String(),
    if (atraso != null) 'x': atraso,
    if (detalle != null) 'd': detalle,
  };

  static MetaAviso? fromJson(Map<String, dynamic> j) {
    try {
      return MetaAviso(
        id: j['id'] as String,
        titulo: j['t'] as String,
        avance: (j['a'] as num).toDouble(),
        inicio: j['i'] == null ? null : DateTime.parse(j['i'] as String),
        limite: j['l'] == null ? null : DateTime.parse(j['l'] as String),
        atraso: (j['x'] as num?)?.toDouble(),
        detalle: j['d'] as String?,
      );
    } catch (_) {
      return null;
    }
  }
}

/// La meta que más se quedó atrás (al menos 10 puntos), o `null`.
MetaAviso? metaMasAtrasada(List<MetaAviso> metas, DateTime ahora) {
  MetaAviso? peor;
  var max = 0.10;
  for (final m in metas) {
    final a = m.atrasoA(ahora);
    if (a >= max) {
      max = a;
      peor = m;
    }
  }
  return peor;
}

/// Pagos (no cobros) que caen en los 7 días desde el día de [cuando].
List<PagoAviso> pagosDeLaSemana(List<PagoAviso> pagos, DateTime cuando) {
  final d = _diaLima(cuando);
  final hasta = d.add(const Duration(days: 7));
  return pagos
      .where(
        (p) =>
            p.activo &&
            !p.esIngreso &&
            !DateTime.utc(
              p.fecha.year,
              p.fecha.month,
              p.fecha.day,
            ).isBefore(d) &&
            DateTime.utc(
              p.fecha.year,
              p.fecha.month,
              p.fecha.day,
            ).isBefore(hasta),
      )
      .toList()
    ..sort((a, b) => a.fecha.compareTo(b.fecha));
}

/// Lo que el resumen de la mañana suma de pagos y metas ("" si nada).
String extraResumenManana(
  DateTime cuando,
  List<PagoAviso> pagos,
  List<MetaAviso> metas,
) {
  final partes = <String>[];
  final sem = pagosDeLaSemana(pagos, cuando);
  if (sem.isNotEmpty) {
    final total = sem.fold<double>(0, (a, p) => a + p.monto);
    partes.add(
      sem.length == 1
          ? 'Esta semana pagas ${sem.first.nombre} (${soles(total)}).'
          : 'Esta semana pagas ${enumerar([for (final p in sem) p.nombre])}, '
                '${soles(total)} en total.',
    );
  }
  final m = metaMasAtrasada(metas, cuando);
  if (m != null) {
    final d = m.detalle?.trim() ?? '';
    partes.add(
      d.isNotEmpty
          ? 'Tu meta ${m.titulo}: ${d.endsWith('.') ? d : '$d.'}'
          : 'Tu meta ${m.titulo} va al ${m.porcentaje}%; un pasito hoy la '
                'pone al día.',
    );
  }
  return partes.join(' ');
}

/// "Lo importante hoy" de Hoy (los `AvisoHoy` de cada área, ya ordenados)
/// tal como se vio un día. El resumen de la mañana de ESE día lo usa; los
/// de otros días se arman con tareas y eventos.
class LoImportante {
  const LoImportante({required this.dia, required this.titulos});

  /// Día de Lima (fecha a medianoche UTC).
  final DateTime dia;

  /// Títulos de los avisos, del más al menos importante.
  final List<String> titulos;

  /// El cuerpo del resumen si [cuando] cae ese día; si no, `null`.
  String? paraElDia(DateTime cuando) {
    if (_diaLima(cuando) != dia) return null;
    if (titulos.isEmpty) {
      return 'Hoy no tienes nada urgente. Buen día para avanzar lo tuyo.';
    }
    final top = titulos.take(3).toList();
    if (top.length == 1) return 'Lo importante hoy: ${top.single}.';
    return 'Lo importante hoy: ${enumerar(top)}.'
        '${titulos.length > 3 ? ' Y ${titulos.length - 3} más en Hoy.' : ''}';
  }

  Map<String, dynamic> toJson() => {'d': dia.toIso8601String(), 't': titulos};

  static LoImportante? fromJson(Map<String, dynamic> j) {
    try {
      return LoImportante(
        dia: DateTime.parse(j['d'] as String),
        titulos: (j['t'] as List).cast<String>(),
      );
    } catch (_) {
      return null;
    }
  }
}

/// [LoImportante] de hoy con estos títulos.
LoImportante loImportanteDeHoy(List<String> titulos, DateTime ahora) =>
    LoImportante(dia: _diaLima(ahora), titulos: titulos);

/// Cuerpo del aviso del domingo (Tu semana) con el avance de las metas.
String cuerpoTuSemana(List<MetaAviso> metas) {
  const base = 'Mira cómo te fue y elige el foco de la próxima.';
  if (metas.isEmpty) return base;
  final orden = [...metas]..sort((a, b) => a.avance.compareTo(b.avance));
  final txt = enumerar([
    for (final m in orden) '${m.titulo} ${m.porcentaje}%',
  ], max: 4);
  return 'Tus metas: $txt. $base';
}

/// La motivación del día (Metas, "Mis porqués") para el resumen de la
/// mañana: `motivaciones` va por día de Lima (`DateTime.utc(a, m, d)`) y
/// solo trae algo si Gian la prendió. Pura.
String? lineaMotivacion(DateTime cuando, Map<DateTime, String> motivaciones) {
  final t = motivaciones[_diaLima(cuando)]?.trim();
  if (t == null || t.isEmpty) return null;
  final fin = RegExp(r'[.!?…]$').hasMatch(t) ? '' : '.';
  return 'Para hoy: $t$fin';
}

/// [cuerpo] con la motivación del día al final, si hay.
String conMotivacion(
  String cuerpo,
  DateTime cuando,
  Map<DateTime, String> motivaciones,
) {
  final l = lineaMotivacion(cuando, motivaciones);
  return l == null ? cuerpo : '$cuerpo $l';
}

/// Instante de [hora] (Lima) del día de [ahora].
DateTime _aLaHoraDeHoy(DateTime ahora, HoraDia hora) {
  final d = _diaLima(ahora);
  return limaAInstante(
    DateTime.utc(d.year, d.month, d.day, hora.hora, hora.minuto),
  );
}

/// Ids de lo de hoy sin hora que entra en el aviso de la tarde de hoy, si
/// ese aviso todavía no sonó (`null` si ya pasó la hora o está apagado). El
/// sincronizador los guarda: lo que llegue después va al aviso de la noche.
Set<String>? avisadasEnLaTardeDeHoy(
  List<TareaAviso> tareas,
  PreferenciasNotif prefs,
  DateTime ahora,
) {
  if (!prefs.recordatorios) return null;
  if (!_aLaHoraDeHoy(ahora, prefs.horaVencidas).isAfter(ahora)) return null;
  return {for (final t in tareasSinHoraDelDia(tareas, _diaLima(ahora))) t.id};
}

/// Los avisos que salen de la lista de tareas del día:
///
/// - La tarde (`prefs.horaVencidas`, 17:00): UN aviso con lo de ese día sin
///   hora que sigue pendiente y lo atrasado, juntos (canal Atrasadas si hay
///   algo atrasado; si no, Recordatorios).
/// - La noche (20:00, solo hoy): lo de hoy sin hora que llegó después del
///   aviso de la tarde ([avisadasEnLaTarde]: lo que ya iba en ese aviso;
///   `null` = no se sabe, entra todo).
/// - El cierre del día (uno por día, 7 días): nombra lo de ese día sin hora
///   que sigue pendiente, así lo que se crea aún más tarde no queda mudo.
///
/// Pura: la usan el sincronizador y el botón "Listo, hecho" (para quitar la
/// tarea de estos avisos sin abrir la app).
List<SolicitudAviso> avisosDeTareas({
  required List<TareaAviso> tareas,
  required PreferenciasNotif prefs,
  required DateTime ahora,
  Set<String> ritualesPush = const {},
  Set<String>? avisadasEnLaTarde,
  RachaVencidas? racha,
}) {
  final fuera = <SolicitudAviso>[];

  final horas = proximasHoras(ahora, prefs.horaVencidas, kDiasVencidas);
  // La racha avanza con cada día que se planea (como si hubiera salido).
  var r = racha;
  for (var i = 0; i < horas.length; i++) {
    final h = horas[i];
    final hoy = prefs.recordatorios
        ? tareasSinHoraDelDia(tareas, _diaLima(h))
        : const <TareaAviso>[];
    var atrasadas = prefs.vencidas
        ? atrasadasA(tareas, h)
        : const <TareaAviso>[];
    // La misma lista sin tocar no sale todos los días (ver turnoVencidas).
    final firma = firmaVencidas([for (final t in atrasadas) t.id]);
    var turno = atrasadas.isEmpty
        ? TurnoVencidas.normal
        : turnoVencidas(firma, r, h);
    if (turno == TurnoVencidas.no) atrasadas = const [];
    // La salida va sola: con cosas de hoy, ese día sale lo de hoy.
    if (turno == TurnoVencidas.salida && hoy.isNotEmpty) {
      atrasadas = const [];
      turno = TurnoVencidas.no;
    }
    final texto = turno == TurnoVencidas.salida
        ? textoSalidaVencidas([for (final t in atrasadas) t.titulo])
        : textoTarde(hoy, atrasadas);
    if (texto == null) continue;
    final hayAtrasadas = atrasadas.isNotEmpty;
    if (hayAtrasadas) {
      r = rachaSiguiente(r, firma, h, salida: turno == TurnoVencidas.salida);
    }
    final salida = turno == TurnoVencidas.salida;
    fuera.add(
      SolicitudAviso(
        id: idVencidas(i),
        canal: hayAtrasadas ? CanalNotif.vencidas : CanalNotif.recordatorios,
        titulo: texto.$1,
        cuerpo: texto.$2,
        cuando: h,
        clave: hayAtrasadas ? '$kClaveVencidas$firma' : null,
        payload: salida
            ? kPayloadSalidaVencidas
            : hayAtrasadas
            ? 'vencidas'
            : 'hoy',
        acciones: hayAtrasadas && !salida
            ? AccionesAviso.vencidas
            : AccionesAviso.ninguna,
        grupo: GrupoAviso.sync,
        politica: PoliticaSilencio.mover,
        exacto: false,
        // Sale todos los días: Importante (no insiste). Lo Urgente es la
        // tarea que vence a su hora, no la lista de lo pasado.
        nivel: NivelAviso.importante,
        lineas: hoy.isNotEmpty && hayAtrasadas
            ? [
                for (final t in hoy) 'Hoy: ${t.titulo}',
                for (final t in atrasadas.take(3)) 'Atrasada: ${t.titulo}',
              ]
            : null,
      ),
    );
  }

  final tarde = _aLaHoraDeHoy(ahora, prefs.horaVencidas);
  final noche = _aLaHoraDeHoy(ahora, kHoraNoche);
  if (prefs.recordatorios &&
      noche.isAfter(tarde) &&
      !ahora.isBefore(tarde) &&
      ahora.isBefore(noche)) {
    final ya = avisadasEnLaTarde ?? const <String>{};
    final texto = textoNoche([
      for (final t in tareasSinHoraDelDia(tareas, _diaLima(ahora)))
        if (!ya.contains(t.id)) t,
    ]);
    if (texto != null) {
      fuera.add(
        SolicitudAviso(
          id: idNocheHoy,
          canal: CanalNotif.recordatorios,
          titulo: texto.$1,
          cuerpo: texto.$2,
          cuando: noche,
          payload: 'hoy',
          grupo: GrupoAviso.sync,
          // En silencio o durmiendo no se corre a mañana: lo nombra el
          // cierre del día y, si no, sale como atrasada.
          politica: PoliticaSilencio.omitir,
          exacto: false,
          nivel: NivelAviso.importante,
        ),
      );
    }
  }

  if (prefs.cierre && !ritualesPush.contains('cierre')) {
    final horas = proximasHoras(ahora, prefs.horaCierre, kDiasResumen);
    for (var i = 0; i < horas.length; i++) {
      fuera.add(
        SolicitudAviso(
          id: idCierre(i),
          canal: CanalNotif.resumen,
          titulo: '¿Cerramos el día?',
          cuerpo: cuerpoCierre(tareasSinHoraDelDia(tareas, _diaLima(horas[i]))),
          cuando: horas[i],
          payload: kPayloadCierre,
          grupo: GrupoAviso.sync,
          clave: kClaveCierre,
        ),
      );
    }
  }
  return fuera;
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
  List<PagoAviso> pagos = const [],
  List<MetaAviso> metas = const [],
  LoImportante? loImportante,
  Map<DateTime, String> motivaciones = const {},
  Set<String>? avisadasEnLaTarde,
  RachaVencidas? rachaVencidas,
}) {
  final fuera = <SolicitudAviso>[];

  // 0) Pagos programados (antes, el día y atrasado), con "Ya pagué".
  if (prefs.pagos) {
    for (final p in pagos) {
      fuera.addAll(solicitudesPago(p, ahora));
    }
  }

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
        nivel: nivelRecordatorioEvento(o, r),
      ),
    );
  }

  // 3) La tarde, la noche y el cierre: lo de hoy sin hora y lo atrasado.
  fuera.addAll(
    avisosDeTareas(
      tareas: tareas,
      prefs: prefs,
      ahora: ahora,
      ritualesPush: ritualesPush,
      avisadasEnLaTarde: avisadasEnLaTarde,
      racha: rachaVencidas,
    ),
  );

  // 3b) La víspera de un cumpleaños, examen o cita de día entero.
  if (prefs.recordatorios) {
    final horas = proximasHoras(ahora, kHoraVispera, kDiasResumen);
    for (var i = 0; i < horas.length; i++) {
      final manana = _diaLima(horas[i]).add(const Duration(days: 1));
      final especiales = diasEspecialesDe(eventos, manana);
      final texto = textoVispera(especiales);
      if (texto == null) continue;
      fuera.add(
        SolicitudAviso(
          id: idVispera(i),
          canal: CanalNotif.recordatorios,
          titulo: texto.$1,
          cuerpo: texto.$2,
          cuando: horas[i],
          payload: especiales.length == 1
              ? 'evento:${especiales.single.eventoId}'
              : 'calendario',
          grupo: GrupoAviso.sync,
          // Si esa noche estás en silencio o durmiendo, no se corre a la
          // mañana (ahí ya sería "hoy"): lo dice el resumen de la mañana.
          politica: PoliticaSilencio.omitir,
          exacto: false,
          nivel: NivelAviso.importante,
        ),
      );
    }
  }

  // 4) Resumen de la mañana con lo de ese día, con nombres. Si el servidor
  //    todavía manda el suyo por push, no se duplica: queda solo ese.
  if (prefs.manana && !ritualesPush.contains('briefing')) {
    final horas = proximasHoras(ahora, prefs.horaManana, kDiasResumen);
    for (var i = 0; i < horas.length; i++) {
      final (t, c) = textoResumenManana(horas[i], tareas, eventos);
      final nombres = nombresDelDia(horas[i], tareas, eventos);
      // "Lo importante hoy" de Hoy (pagos, metas, atrasadas…) suma lo que
      // no se nombró ya.
      final importante = loImportante?.paraElDia(horas[i]) == null
          ? null
          : [
              for (final x in loImportante!.titulos)
                if (!nombres.contains(x)) x,
            ];
      // Sin nada agendado, lo importante de Hoy va de frente.
      final soloImportante =
          c == kNadaAgendado && importante != null && importante.isNotEmpty;
      final extra = soloImportante
          ? ''
          : importante != null
          ? (importante.isEmpty
                ? ''
                : 'Además: ${enumerar(importante, max: 2)}.')
          : extraResumenManana(
              horas[i],
              prefs.pagos ? pagos : const [],
              prefs.metas ? metas : const [],
            );
      final lineas = [...nombres.take(3), ...?importante?.take(2)];
      fuera.add(
        SolicitudAviso(
          id: idResumenManana(i),
          canal: CanalNotif.resumen,
          titulo: t,
          cuerpo: conMotivacion(
            soloImportante
                ? loImportante!.paraElDia(horas[i])!
                : extra.isEmpty
                ? c
                : '$c $extra',
            horas[i],
            motivaciones,
          ),
          cuando: horas[i],
          payload: 'manana',
          grupo: GrupoAviso.sync,
          lineas: lineas.length > 1
              ? [...lineas, ?lineaMotivacion(horas[i], motivaciones)]
              : null,
        ),
      );
    }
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
          cuerpo: cuerpoTuSemana(prefs.metas ? metas : const []),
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

/// La foto de tareas con [tareaId] ya hecha (para rehacer los avisos del
/// día sin abrir la app).
List<TareaAviso> conTareaHecha(List<TareaAviso> tareas, String tareaId) => [
  for (final t in tareas)
    t.id == tareaId
        ? TareaAviso(
            id: t.id,
            titulo: t.titulo,
            venceEn: t.venceEn,
            recordarEn: t.recordarEn,
            completada: true,
            prioridad: t.prioridad,
          )
        : t,
];

/// ¿Este pospuesto sigue teniendo sentido? Si es de una tarea que ya no está
/// pendiente, no.
bool pospuestoVigente(SolicitudAviso s, Set<String> tareasPendientes) {
  final p = s.payload;
  if (p == null || !p.startsWith('tarea:')) return true;
  return tareasPendientes.contains(p.substring('tarea:'.length));
}

/// Título de una deuda sin el nombre de la persona (para la pantalla
/// bloqueada): "Hoy vence lo de Carlos" → "Hoy vence una deuda". Pura.
String tituloDeudaPublico(String titulo) {
  final debo = RegExp(r'^(.*?)\s*vence lo de .+$').firstMatch(titulo);
  if (debo != null) return '${debo.group(1)} vence una deuda'.trim();
  final meDeben = RegExp(r'^(.*?)\s*te paga .+$').firstMatch(titulo);
  if (meDeben != null) {
    return '${meDeben.group(1)} te devuelven una plata'.trim();
  }
  return 'Tienes una deuda por revisar';
}
