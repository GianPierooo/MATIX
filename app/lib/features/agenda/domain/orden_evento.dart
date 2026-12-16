/// Lo que el asistente SIN IA entiende de una frase sobre eventos
/// (docs/Asistente_Sin_IA.md, CALENDARIO): agendar, mover o cambiar la hora,
/// cambiar la duración y cancelar, y cómo encontrar el evento del que se habla
/// ("lo de mañana", "el de Juan", "muévelo").
///
/// Todo es PURO (sin red ni base) y trabaja en hora de pared de Lima, como
/// `fechas_es`. La fecha y la hora sueltas las resuelve `fechas_es.parsear`;
/// aquí va lo propio de un evento: rango ("de 3 a 5pm"), duración ("por 2
/// horas"), "en 2 horas", recurrencia ("todos los lunes"), lugar, persona y
/// aviso ("avísame 30 min antes").
library;

import '../../../core/comandos/fechas_ampliadas.dart' show interpretarFecha;
import '../../../core/comandos/fechas_es.dart' as fechas;
import '../../eventos/domain/borrador_evento.dart' show reglaDesdeLeida;
import '../../eventos/domain/evento.dart';
import '../../eventos/domain/recurrencia.dart';

// ── Texto ───────────────────────────────────────────────────────────────────

/// Texto original y su forma normalizada (misma longitud) para cortar ambos a
/// la vez con los índices de una RegExp sobre la normalizada.
class _Texto {
  _Texto(String s) : orig = s, norm = fechas.normFecha(s);
  String orig;
  String norm;

  /// Quita [m] de los dos (lo reemplaza por un espacio).
  void quitar(RegExpMatch m) => reemplazar(m.start, m.end, ' ');

  void reemplazar(int ini, int fin, String por) {
    orig = orig.replaceRange(ini, fin, por);
    norm = norm.replaceRange(ini, fin, fechas.normFecha(por));
  }
}

String _limpiarEspacios(String s) => s
    .replaceAll(RegExp(r'\s+'), ' ')
    .replaceAll(RegExp(r'\s+([,.;:!?])'), r'$1')
    .trim();

String _recortarPuntuacion(String s) =>
    s.replaceAll(RegExp(r'^[\s,.;:\-]+|[\s,.;:\-!?]+$'), '');

String _capitalizar(String s) =>
    s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

const _numeros = {
  'un': 1,
  'una': 1,
  'uno': 1,
  'dos': 2,
  'tres': 3,
  'cuatro': 4,
  'cinco': 5,
  'seis': 6,
  'siete': 7,
  'ocho': 8,
  'nueve': 9,
  'diez': 10,
  'quince': 15,
  'veinte': 20,
  'treinta': 30,
  'cuarenta': 40,
  'cuarenta y cinco': 45,
};

int? _numero(String s) => int.tryParse(s) ?? _numeros[s.trim()];

const _numRe =
    r'(\d{1,3}|un|una|uno|dos|tres|cuatro|cinco|seis|siete|ocho|'
    r'nueve|diez|quince|veinte|treinta|cuarenta(?: y cinco)?|media)';
const _unidadRe = r'(horas?|hrs?|h|minutos?|mins?|m)';

/// Minutos de "2 horas", "media hora", "90 minutos", "hora y media".
int? _minutos(String cant, String unidad, {bool yMedia = false}) {
  final esHora = unidad.startsWith('h');
  final n = cant == 'media' ? null : _numero(cant);
  if (cant == 'media') return esHora ? 30 : null;
  if (n == null) return null;
  return (esHora ? n * 60 : n) + (yMedia && esHora ? 30 : 0);
}

const _diasNombre = {
  'lunes': 1,
  'martes': 2,
  'miercoles': 3,
  'jueves': 4,
  'viernes': 5,
  'sabado': 6,
  'domingo': 7,
};
const _diasRe = r'(lunes|martes|miercoles|jueves|viernes|sabado|domingo)';

// ── Hora ────────────────────────────────────────────────────────────────────

/// ¿La frase dice una hora (no solo un día)?
bool _tieneHora(String norm) => RegExp(
  r'\b\d{1,2}(?::\d{2})?\s*[ap]\.?\s?m\b|\ba\s+la?s?\s+\d|\b\d{1,2}:\d{2}\b|'
  r'\b(?:en|por|esta|este)\s+(?:la\s+)?(?:manana|tarde|noche)\b|'
  r'\bmedio\s?dia\b|\bde\s+la\s+(?:manana|tarde|noche|madrugada)\b',
).hasMatch(norm);

/// Para "a las N" sin a. m./p. m.: lo más probable en una agenda (de 1 a 7,
/// la tarde; de 8 a 11, la mañana; 12, mediodía). Lo dudoso se marca para
/// ofrecer el chip de corrección.
String _meridianoProbable(int h) => (h >= 8 && h <= 11) ? 'am' : 'pm';

final _aLasSinMeridiano = RegExp(
  r'\ba\s+la?s?\s+(\d{1,2})(?::(\d{2}))?\b(?!\s*(?:[ap]\.?\s?m\b|:|de\s+la\s+'
  r'(?:manana|tarde|noche|madrugada)|hrs?\b|horas?\b))',
);

/// Pone a. m./p. m. a un "a las N" dudoso. Devuelve la hora tal como la dijo
/// ("5", "5:30") si la tuvo que suponer.
String? _suponerMeridiano(_Texto t) {
  final m = _aLasSinMeridiano.firstMatch(t.norm);
  if (m == null) return null;
  final h = int.parse(m.group(1)!);
  if (h < 1 || h > 12) return null;
  final mer = _meridianoProbable(h);
  t.reemplazar(m.end, m.end, mer);
  return m.group(2) == null ? '$h' : '$h:${m.group(2)}';
}

// ── Lo que se extrae ────────────────────────────────────────────────────────

/// Minutos de aviso: "avísame 30 min antes", "con aviso de 1 hora". -1 =
/// "sin aviso". null = no dijo nada.
int? _extraerAviso(_Texto t) {
  final sin = RegExp(
    r'\b(?:y\s+)?sin\s+(?:aviso|recordatorio|alarma)\b',
  ).firstMatch(t.norm);
  if (sin != null) {
    t.quitar(sin);
    return -1;
  }
  final m = RegExp(
    '\\b(?:y\\s+)?(?:avisame|recuerdamelo|con aviso de|con aviso|aviso de|'
    'recordatorio de|recordatorio)\\s+$_numRe\\s*$_unidadRe\\s*(?:antes)?\\b',
  ).firstMatch(t.norm);
  if (m == null) return null;
  final min = _minutos(m.group(1)!, m.group(2)!);
  if (min == null) return null;
  t.quitar(m);
  return min;
}

/// Persona del título ("con Juan", "con la doctora Pérez"): queda en el
/// título y sirve para buscar ("el de Juan").
String? personaDe(String titulo) {
  final m = RegExp(
    r'\bcon\s+(?:el\s+|la\s+|mi\s+)?((?:doctora?|dr\.?|dra\.?|profe(?:sora?)?)\s+)?'
    r'([A-Za-zÁÉÍÓÚÑáéíóúñ]+(?:\s+[A-ZÁÉÍÓÚÑ][a-záéíóúñ]+)?)',
  ).firstMatch(titulo);
  if (m == null) return null;
  return _limpiarEspacios('${m.group(1) ?? ''}${m.group(2)!}');
}

// ── Agendar ─────────────────────────────────────────────────────────────────

/// Un evento a crear, en hora de pared de Lima.
class OrdenAgendar {
  const OrdenAgendar({
    required this.titulo,
    this.inicio,
    this.fin,
    this.todoElDia = false,
    this.lugar,
    this.persona,
    this.regla,
    this.avisoMin,
    this.sinAviso = false,
    this.alternativa,
    this.repeticion,
    this.soloPrimeraVez,
  });

  final String titulo;

  /// null = no dijo cuándo (hay que preguntar).
  final DateTime? inicio;
  final DateTime? fin;
  final bool todoElDia;
  final String? lugar;
  final String? persona;
  final ReglaRecurrencia? regla;

  /// Minutos de aviso que pidió (null = el de siempre).
  final int? avisoMin;
  final bool sinAviso;

  /// La otra lectura de una hora sin a. m./p. m. ("a las 5" → se tomó 5
  /// p. m. y la otra es 5 a. m.), para el chip de corrección.
  final DateTime? alternativa;

  /// Cómo se dijo la repetición ("cada lunes"), si quedó guardada.
  final String? repeticion;

  /// Repetición que Matix aún no guarda ("cada 2 semanas"): se agenda solo
  /// la primera vez y se dice claro.
  final String? soloPrimeraVez;

  bool get sinFecha => inicio == null;
}

final _verboAgendar = RegExp(
  r'^(?:(?:oye\s+|hey\s+)?matix\s*[,:]?\s+)?'
  r'(?:agendame|agendalo|agenda|agendar|programame|programa|'
  r'pon(?:me|lo)?\s+en\s+(?:mi|el)\s+(?:calendario|agenda)|'
  r'anota(?:me)?\s+en\s+(?:mi|el)\s+(?:calendario|agenda)|'
  r'crea(?:me)?\s+(?:un\s+)?evento|nuevo\s+evento|'
  r'tengo\s+(?=(?:una?\s+)?(?:reunion|cita|junta|clase|examen|almuerzo|cena)\b))'
  r'\s*[:,]?\s*',
);

/// "agéndame dentista mañana a las 4pm", "agenda reunión con Juan el viernes
/// de 3 a 5pm en la oficina", "pon en mi calendario yoga todos los lunes a las
/// 7am", "tengo cita con la doctora el 20 a las 10". null si no es agendar.
OrdenAgendar? detectarAgendar(String mensaje, DateTime ahora) {
  final t = _Texto(mensaje.trim());
  final v = _verboAgendar.firstMatch(t.norm);
  if (v == null) return null;
  t.reemplazar(0, v.end, '');
  // "agenda una tarea X" es de Tareas.
  if (RegExp(r'^(?:una?\s+)?(?:tarea|pendiente)\b').hasMatch(t.norm)) {
    return null;
  }
  final art = RegExp(r'^(?:un|una|el|la)\s+').firstMatch(t.norm);
  if (art != null) t.quitar(art);

  final aviso = _extraerAviso(t);
  final todoDia = RegExp(r'\btodo\s+el\s+dia\b').firstMatch(t.norm);
  if (todoDia != null) t.quitar(todoDia);
  // ¿Dijo una hora? Si no ("el viernes", "cada lunes"), es de todo el día.
  final conHora =
      _tieneHora(t.norm) ||
      RegExp(
        r'\b(?:en|dentro\s+de)\s+(?:\d+|una?|media|dos|tres)\s+'
        r'(?:horas?|minutos?|mins?)\b|\bde\s+\d{1,2}(?::\d{2})?\s*(?:[ap]\.?\s?m\.?\s*)?'
        r'a\s+\d|\bentre\s+las?\s+\d|\bdesde\s+las?\s+\d|\ba\s+la\s+una\b',
      ).hasMatch(t.norm);

  // Fecha, rango, duración, "en 2 horas", repetición y la otra lectura de
  // "a las 5": todo lo lee `interpretarFecha` (SIN-IA, §10).
  final l = interpretarFecha(t.orig, ahora);
  if (l == null) return OrdenAgendar(titulo: _titulo(t.orig).titulo);
  final rec = l.recurrencia;
  final regla = rec == null ? null : reglaDesdeLeida(rec);
  final todoElDia = todoDia != null || (!conHora && l.fin == null);
  var inicio = l.inicio;
  DateTime? fin = l.fin;
  if (todoElDia) {
    inicio = DateTime.utc(inicio.year, inicio.month, inicio.day);
    fin = null;
  } else {
    fin ??= inicio.add(const Duration(minutes: 60));
  }
  final tl = _titulo(l.textoLimpio);
  return OrdenAgendar(
    titulo: tl.titulo,
    inicio: inicio,
    fin: fin,
    todoElDia: todoElDia,
    lugar: tl.lugar,
    persona: personaDe(tl.titulo),
    regla: regla,
    avisoMin: aviso != null && aviso >= 0 ? aviso : null,
    sinAviso: aviso == -1,
    alternativa: todoElDia ? null : l.alternativa,
    repeticion: regla == null ? null : rec!.describir(),
    soloPrimeraVez: rec != null && regla == null ? rec.describir() : null,
  );
}

/// Título limpio y lugar ("Dentista en Miraflores" → Dentista + Miraflores).
({String titulo, String? lugar}) _titulo(String resto) {
  // Conectores que quedan colgando al quitar la fecha ("a las", "el").
  var s = _limpiarEspacios(
    _recortarPuntuacion(resto).replaceAll(
      RegExp(
        r'\s+(?:a\s+las?|a|para\s+el|para|el|desde|de)(?=\s+en\s|\s*,|\s*$)',
        caseSensitive: false,
      ),
      '',
    ),
  );
  String? lugar;
  final m = RegExp(
    r'\s+en\s+(?:el\s+|la\s+|los\s+|las\s+|mi\s+)?([^,]{2,40})$',
    caseSensitive: false,
  ).firstMatch(s);
  if (m != null &&
      !RegExp(
        r'^(?:linea|vivo|casa)$',
        caseSensitive: false,
      ).hasMatch(fechas.normFecha(m.group(1)!.trim()))) {
    lugar = _capitalizar(m.group(1)!.trim());
    s = s.substring(0, m.start).trim();
  }
  s = _recortarPuntuacion(
    s.replaceFirst(
      RegExp(r'^(?:que\s+|un\s+|una\s+)', caseSensitive: false),
      '',
    ),
  );
  return (titulo: s.isEmpty ? 'Evento' : _capitalizar(s), lugar: lugar);
}

// ── Encontrar el evento ─────────────────────────────────────────────────────

/// De qué evento se habla.
class RefEvento {
  const RefEvento({this.palabras = const [], this.dia, this.pronombre = false});

  /// Palabras a buscar en el título, lugar o persona (normalizadas).
  final List<String> palabras;

  /// "lo de mañana", "el del viernes" (pared de Lima, solo día).
  final DateTime? dia;

  /// "muévelo", "ese", "mejor a las 5": el último evento del que se habló.
  final bool pronombre;

  bool get vacia => palabras.isEmpty && dia == null;
}

const _vacias = {
  'el',
  'la',
  'lo',
  'los',
  'las',
  'de',
  'del',
  'evento',
  'eventos',
  'mi',
  'mis',
  'que',
  'tengo',
  'con',
  'en',
  'a',
  'al',
  'y',
  'un',
  'una',
  'para',
  'cita',
  'reunion',
  'ese',
  'esa',
  'eso',
  'este',
  'esta',
  'hoy',
  'manana',
  'pasado',
  'lunes',
  'martes',
  'miercoles',
  'jueves',
  'viernes',
  'sabado',
  'domingo',
  'calendario',
  'agenda',
  'mejor',
  'por',
  'favor',
  'porfa',
};

/// Día de "lo de mañana", "el del viernes", "pasado mañana", "hoy".
DateTime? _diaDe(String norm, DateTime ahora) {
  final hoy = DateTime.utc(ahora.year, ahora.month, ahora.day);
  if (RegExp(r'\bpasado\s+manana\b').hasMatch(norm)) {
    return hoy.add(const Duration(days: 2));
  }
  if (RegExp(r'\bmanana\b').hasMatch(norm)) {
    return hoy.add(const Duration(days: 1));
  }
  if (RegExp(r'\bhoy\b').hasMatch(norm)) return hoy;
  final d = RegExp(_diasRe).firstMatch(norm);
  if (d != null) {
    final w = _diasNombre[d.group(1)!]!;
    return hoy.add(Duration(days: (w - hoy.weekday + 7) % 7));
  }
  return null;
}

RefEvento refDe(String texto, DateTime ahora) {
  final norm = fechas.normFecha(texto);
  final palabras = [
    for (final p in norm.split(RegExp(r'[^a-z0-9ñ]+')))
      if (p.length >= 3 && !_vacias.contains(p)) p,
  ];
  // "que la reunión dure 2 horas": sin nombre, el tipo de evento ayuda.
  if (palabras.isEmpty) {
    final tipo = RegExp(
      r'\b(reunion|cita|junta|clase|examen|almuerzo|cena)\b',
    ).firstMatch(norm);
    if (tipo != null) palabras.add(tipo.group(1)!);
  }
  return RefEvento(
    palabras: palabras,
    dia: _diaDe(norm, ahora),
    pronombre: palabras.isEmpty,
  );
}

/// Eventos que encajan con [ref] entre [ocurrencias] (ya expandidas: una por
/// cada vez que pasa). Primero los que vienen, del más cercano al más lejano;
/// luego los de hoy que ya pasaron. [ultimoId]: el último evento del que se
/// habló, para "muévelo". Puro.
List<Evento> buscarEventos(
  Iterable<Evento> ocurrencias,
  RefEvento ref,
  DateTime ahora, {
  String? ultimoId,
}) {
  final ahoraI = fechas.limaAInstante(ahora);
  bool mismoDia(Evento e, DateTime d) {
    final p = fechas.ahoraLima(e.iniciaEn);
    return p.year == d.year && p.month == d.month && p.day == d.day;
  }

  bool encaja(Evento e) {
    if (ref.dia != null && !mismoDia(e, ref.dia!)) return false;
    if (ref.palabras.isEmpty) return true;
    final texto = fechas.normFecha('${e.titulo} ${e.ubicacion ?? ''}');
    return ref.palabras.every(texto.contains);
  }

  if (ref.vacia) {
    if (ultimoId == null) return const [];
    final mios = [
      for (final e in ocurrencias)
        if (e.id == ultimoId || e.serie?.id == ultimoId) e,
    ];
    mios.sort((a, b) => a.iniciaEn.compareTo(b.iniciaEn));
    final futuros = mios.where((e) => !e.iniciaEn.isBefore(ahoraI)).toList();
    return futuros.isNotEmpty ? [futuros.first] : mios.take(1).toList();
  }
  final todos = ocurrencias.where(encaja).toList()
    ..sort((a, b) => a.iniciaEn.compareTo(b.iniciaEn));
  final vienen = todos.where((e) => !e.iniciaEn.isBefore(ahoraI));
  final pasaron = todos
      .where((e) => e.iniciaEn.isBefore(ahoraI))
      .toList()
      .reversed;
  // De una serie, solo su próxima vez (no 50 lunes iguales).
  final vistos = <String>{};
  return [
    for (final e in [...vienen, ...pasaron])
      if (vistos.add(e.serie?.id ?? e.id)) e,
  ];
}

// ── Mover, duración, cancelar ───────────────────────────────────────────────

enum AccionEvento { mover, duracion, cancelar }

class OrdenEvento {
  const OrdenEvento({
    required this.accion,
    required this.ref,
    this.nuevoDia,
    this.nuevaHora,
    this.desplazamientoMin,
    this.duracionMin,
    this.horaDudosa,
    this.explicito = false,
  });

  final AccionEvento accion;
  final RefEvento ref;

  /// Mover: día nuevo (solo fecha) y/o hora nueva [h, m], en pared de Lima.
  final DateTime? nuevoDia;
  final List<int>? nuevaHora;

  /// Mover: "una hora más tarde" (+60), "30 min antes" (-30).
  final int? desplazamientoMin;

  /// Duración nueva en minutos.
  final int? duracionMin;
  final String? horaDudosa;

  /// La frase dice "evento", "reunión", "cita"...: es seguro de la Agenda (si
  /// no se encuentra, se dice; si no, se deja pasar a Tareas).
  final bool explicito;
}

final _palabraEvento = RegExp(
  r'\b(?:evento|reunion|cita|junta|clase|examen|almuerzo|cena|calendario|'
  r'agenda)\b',
);

final _moverRe = RegExp(
  r'^(?:(?:oye\s+)?matix\s*[,:]?\s+)?'
  r'(muevelo|muevela|mueve|cambialo|cambiala|cambia|pasalo|pasala|pasa|'
  r'reprogramalo|reprogramala|reprograma|postergalo|postergala|posterga|'
  r'adelantalo|adelantala|adelanta|atrasalo|atrasala|atrasa|corre|correlo|'
  r'mejor)\b\s*',
);

final _cancelarRe = RegExp(
  r'^(?:(?:oye\s+)?matix\s*[,:]?\s+)?'
  r'(?:cancela(?:lo|la|me)?|cancelar|borra(?:lo|la)?|elimina(?:lo|la)?|'
  r'quita(?:lo|la)?|suspende(?:lo|la)?|anula(?:lo|la)?)\b\s*',
);

final _duracionRe = RegExp(
  '(?:^|\\s)(?:que\\s+)?(?:dure|dura|durara|alargalo|alargala|alarga|'
  'acortalo|acortala|acorta|hazlo\\s+de|hazla\\s+de|ponle)\\s+'
  '(?:(?:una\\s+)?hora\\s+y\\s+media|$_numRe\\s*$_unidadRe(\\s+y\\s+media)?)',
);

/// "mueve la reunión con Juan al viernes a las 4pm", "muévelo a las 6",
/// "pásalo una hora más tarde", "cancela lo de mañana", "que la cita dure 2
/// horas". null si no es una orden sobre un evento.
OrdenEvento? detectarOrdenEvento(String mensaje, DateTime ahora) {
  final t = _Texto(mensaje.trim());
  final explicito = _palabraEvento.hasMatch(t.norm);

  final dur = _duracionRe.firstMatch(t.norm);
  if (dur != null) {
    final min = dur.group(0)!.contains('hora y media')
        ? 90
        : _minutos(dur.group(1)!, dur.group(2)!, yMedia: dur.group(3) != null);
    if (min == null || min <= 0) return null;
    final ref = t.norm.replaceRange(dur.start, dur.end, ' ');
    return OrdenEvento(
      accion: AccionEvento.duracion,
      ref: refDe(ref, ahora),
      duracionMin: min,
      explicito: explicito,
    );
  }

  final c = _cancelarRe.firstMatch(t.norm);
  if (c != null) {
    final resto = t.norm.substring(c.end);
    // "borra la tarea X", "borra el gasto": de otras áreas.
    if (RegExp(
      r'^(?:la\s+|el\s+|mi\s+)?(?:tarea|pendiente|gasto|ingreso|'
      r'apunte|nota|comida|movimiento)\b',
    ).hasMatch(resto)) {
      return null;
    }
    return OrdenEvento(
      accion: AccionEvento.cancelar,
      ref: refDe(resto, ahora),
      explicito: explicito,
    );
  }

  final m = _moverRe.firstMatch(t.norm);
  if (m == null) return null;
  t.reemplazar(0, m.end, '');
  if (RegExp(
    r'^(?:la\s+|el\s+|mi\s+)?(?:tarea|pendiente)\b',
  ).hasMatch(t.norm)) {
    return null;
  }
  final verbo = m.group(1)!;

  // "una hora más tarde", "30 minutos antes", "adelántalo media hora".
  final delta = RegExp(
    '\\b$_numRe\\s*$_unidadRe(?:\\s+y\\s+media)?\\s*(mas\\s+tarde|despues|'
    'antes|mas\\s+temprano)?\\s*\$',
  ).firstMatch(t.norm);
  if (delta != null) {
    final yMedia = delta.group(0)!.contains('y media');
    final min = _minutos(delta.group(1)!, delta.group(2)!, yMedia: yMedia);
    final dir = delta.group(3);
    final antes =
        (dir != null &&
            (dir.startsWith('antes') || dir.contains('temprano'))) ||
        (dir == null && verbo.startsWith('adelanta'));
    final despues =
        dir != null ||
        verbo.startsWith('atrasa') ||
        // "corre la reunión una hora": en Perú, para más tarde.
        verbo.startsWith('corre') ||
        verbo.startsWith('posterga');
    if (min != null && (antes || despues)) {
      return OrdenEvento(
        accion: AccionEvento.mover,
        ref: refDe(t.norm.substring(0, delta.start), ahora),
        desplazamientoMin: antes ? -min : min,
        explicito: explicito,
      );
    }
  }

  // Lo nuevo va tras el último "a", "al" o "para" que abre una fecha u hora.
  final corte = RegExp(
    '\\b(?:para|a|al)\\s+(?=(?:la?s?\\s+\\d|el\\s+(?:\\d|$_diasRe|proximo)|'
    'la\\s+(?:manana|tarde|noche)|hoy|manana|pasado|$_diasRe|\\d|'
    'medio\\s?dia))',
  ).firstMatch(t.norm);
  if (corte == null) return null;
  final k = corte;
  final refTxt = t.norm.substring(0, k.start);
  final dest = _Texto(t.orig.substring(k.start));
  // "al viernes" = "el viernes" para el parser.
  final al = RegExp(r'^al\s+').firstMatch(dest.norm);
  if (al != null) dest.reemplazar(0, al.end, 'el ');
  // "para las 4" = "a las 4" (así se lee la hora y su meridiano).
  final para = RegExp(r'^para\s+(?=la?s?\s+\d)').firstMatch(dest.norm);
  if (para != null) dest.reemplazar(0, para.end, 'a ');
  final dudosa = _suponerMeridiano(dest);
  final conHora = _tieneHora(dest.norm);
  final diaNuevo =
      _diaDe(dest.norm, ahora) ??
      () {
        // "el 18", "el 20 de enero": el parser estricto da el día (si hay
        // hora, se le quita para que no la confunda con el día).
        final f = fechas.parsear(
          conHora
              ? dest.orig.replaceAll(
                  RegExp(
                    r'\ba\s+la?s?\s+\d{1,2}(?::\d{2})?\s*(?:[ap]\.?\s?m\.?)?|'
                    r'\b\d{1,2}(?::\d{2})?\s*[ap]\.?\s?m\.?',
                    caseSensitive: false,
                  ),
                  '',
                )
              : dest.orig,
          ahora,
        );
        if (f == null) return null;
        if (conHora && !RegExp(r'\bel\s+\d|\bde\s+[a-z]').hasMatch(dest.norm)) {
          return null;
        }
        return DateTime.utc(f.fecha.year, f.fecha.month, f.fecha.day);
      }();
  List<int>? hora;
  if (conHora) {
    // Hora sobre un día cualquiera futuro: solo interesa [h, m].
    final f = fechas.parsear(
      dest.orig.replaceAll(
        RegExp(r'\b(?:hoy|mañana|manana|pasado)\b', caseSensitive: false),
        '',
      ),
      DateTime.utc(2000, 1, 1),
    );
    if (f == null) return null;
    hora = [f.fecha.hour, f.fecha.minute];
  }
  if (diaNuevo == null && hora == null) return null;
  return OrdenEvento(
    accion: AccionEvento.mover,
    ref: refDe(refTxt, ahora),
    nuevoDia: diaNuevo,
    nuevaHora: hora,
    horaDudosa: dudosa,
    explicito: explicito,
  );
}

/// Inicio nuevo de un evento movido (pared de Lima): cambia solo lo que se
/// dijo (el día, la hora o los dos) o lo corre [OrdenEvento.desplazamientoMin].
DateTime nuevoInicio(DateTime actual, OrdenEvento o) {
  if (o.desplazamientoMin != null) {
    return actual.add(Duration(minutes: o.desplazamientoMin!));
  }
  final d = o.nuevoDia ?? actual;
  final h = o.nuevaHora ?? [actual.hour, actual.minute];
  return DateTime.utc(d.year, d.month, d.day, h[0], h[1]);
}
