/// Ruta rápida: entiende las frases LIMPIAS sin IA ("crea tarea X mañana a las
/// 5pm", "anota X", "qué tareas tengo hoy", "hola").
///
/// Port 1:1 de `cerebro/app/matix/clasificador_rapido.py` (Plan_Sin_Servidor,
/// Fase 1.4). La paridad se prueba con `docs/fixtures/ruta_rapida.json`, que
/// corre igual en pytest y en `flutter test`.
///
/// Es PURO (sin BD, sin red, sin reloj): recibe el texto y devuelve una
/// [IntencionRapida] o `null`. Ante la MÍNIMA duda devuelve `null`: un falso
/// positivo (guardar "cita mañana 10am" como apunte sin fecha) es lo peor.
/// Quien llama decide qué hacer con un `null` (sin cerebro: preguntar o abrir
/// el formulario, nunca inventar).
library;

import 'fechas_es.dart' as fechas;

/// Lo que se ejecuta sin IA.
///
/// - [tipo] `tool` → ejecutar el comando [nombre] con [args].
/// - [tipo] `saludo` → solo responder [mensaje].
class IntencionRapida {
  const IntencionRapida({
    required this.tipo,
    this.nombre,
    this.args,
    this.mensaje,
    this.etiquetaMotivo = '',
  });

  final String tipo;
  final String? nombre;
  final Map<String, dynamic>? args;
  final String? mensaje;
  final String etiquetaMotivo;

  @override
  String toString() =>
      'IntencionRapida($tipo, $nombre, $args, $mensaje, $etiquetaMotivo)';
}

// ── Normalización ────────────────────────────────────────────────────────────

const Map<String, String> _sinTilde = {
  'á': 'a',
  'à': 'a',
  'â': 'a',
  'ä': 'a',
  'ã': 'a',
  'é': 'e',
  'è': 'e',
  'ê': 'e',
  'ë': 'e',
  'í': 'i',
  'ì': 'i',
  'î': 'i',
  'ï': 'i',
  'ó': 'o',
  'ò': 'o',
  'ô': 'o',
  'ö': 'o',
  'õ': 'o',
  'ú': 'u',
  'ù': 'u',
  'û': 'u',
  'ü': 'u',
  'ñ': 'n',
  'ç': 'c',
};

/// Minúsculas + sin tildes (como el NFD del Python). CONSERVA la puntuación.
String normRuta(String texto) {
  final low = texto.toLowerCase().trim();
  final b = StringBuffer();
  for (final r in low.runes) {
    final c = String.fromCharCode(r);
    b.write(_sinTilde[c] ?? c);
  }
  return b.toString();
}

int _largo(String s) => s.runes.length;

// ── Saludos ──────────────────────────────────────────────────────────────────

const Map<String, String> _saludos = {
  'hola': '¡Hola, Gian Piero! ¿En qué te ayudo?',
  'buenas': '¡Buenas! ¿Qué necesitas?',
  'buenos dias': '¡Buenos días! ¿Por dónde arrancamos?',
  'buenas tardes': '¡Buenas tardes! ¿Qué necesitas?',
  'buenas noches': '¡Buenas noches! ¿Qué necesitas?',
  'hey': '¡Hey! Cuéntame.',
  'ey': '¡Ey! Cuéntame.',
  'ola': '¡Hola! ¿Qué necesitas?',
};
const Set<String> _agradecimientos = {
  'gracias',
  'muchas gracias',
  'mil gracias',
  'buenisimo',
  'buenazo',
  'perfecto',
  'ok gracias',
  'ok, gracias',
};
const Set<String> _afirmacionesVacias = {
  'ok',
  'okey',
  'ya',
  'dale',
  'listo',
  'bacan',
  'chevere',
  'genial',
  'si',
  'no',
};

IntencionRapida? _detectarSaludo(String textoNorm) {
  final nucleo = fechas.recortar(textoNorm, ' .!?¡¿"\'·-—\n\t');
  if (nucleo.isEmpty || _largo(nucleo) > 32) return null;
  final s = _saludos[nucleo];
  if (s != null) {
    return IntencionRapida(
      tipo: 'saludo',
      mensaje: s,
      etiquetaMotivo: 'saludo',
    );
  }
  if (_agradecimientos.contains(nucleo)) {
    return const IntencionRapida(
      tipo: 'saludo',
      mensaje: '¡De nada! Cualquier cosa, acá estoy.',
      etiquetaMotivo: 'agradecimiento',
    );
  }
  if (_afirmacionesVacias.contains(nucleo)) {
    return const IntencionRapida(
      tipo: 'saludo',
      mensaje: 'Va.',
      etiquetaMotivo: 'afirmacion',
    );
  }
  return null;
}

// ── "Anota X" → crear_apunte ─────────────────────────────────────────────────

const String _la = '[aá]', _le = '[eé]', _lu = '[uú]', _ln = '[nñ]';

final RegExp _reAnota = RegExp(
  '^(?:anot$_la(?:me)?|ap${_lu}nt$_la(?:me)?|toma\\s+nota(?:\\s+de)?|'
  'guarda\\s+(?:esto|esta\\s+idea)|nota(?:\\s+r${_la}pida)?)'
  r'\s*[:,\-]?\s+(.+)$',
  caseSensitive: false,
  dotAll: true,
);

final RegExp _verbosDeAccion = RegExp(
  r'\b(llamar|pagar|comprar|enviar|mandar|terminar|entregar|estudiar|leer|'
  r'revisar|hacer|completar|escribir|preparar|presentar|recoger|sacar)\b',
  caseSensitive: false,
);

final RegExp _marcadoresFecha = RegExp(
  r'\b(hoy|manana|tarde|noche|ayer|lunes|martes|miercoles|jueves|viernes|'
  r'sabado|domingo|enero|febrero|marzo|abril|mayo|junio|julio|agosto|'
  r'septiembre|octubre|noviembre|diciembre|a\.m\.|p\.m\.)\b'
  r'|\d{1,2}\s*(?:am|pm)\b'
  r'|\b\d{1,2}\s*(?::|h)\s*\d{0,2}\b'
  r'|\bel\s+\d{1,2}\b',
  caseSensitive: false,
);

IntencionRapida? _detectarAnota(String textoOriginal) {
  final m = _reAnota.firstMatch(textoOriginal.trim());
  if (m == null) return null;
  final contenido = m.group(1)!.trim();
  if (contenido.isEmpty || _largo(contenido) > 200) return null;
  final contenidoNorm = normRuta(contenido);
  if (_verbosDeAccion.hasMatch(contenidoNorm)) return null;
  if (_marcadoresFecha.hasMatch(contenidoNorm)) return null;
  return IntencionRapida(
    tipo: 'tool',
    nombre: 'crear_apunte',
    args: {'titulo': primerRenglon(contenido, maxChars: 80)},
    etiquetaMotivo: 'anota',
  );
}

/// Primera oración del texto, capada a [maxChars] (en caracteres reales).
String primerRenglon(String texto, {required int maxChars}) {
  var candidato = texto.split(RegExp(r'[.!?\n]')).first.trim();
  if (candidato.isEmpty) candidato = texto.trim();
  if (_largo(candidato) > maxChars) {
    candidato =
        '${String.fromCharCodes(candidato.runes.take(maxChars)).trimRight()}…';
  }
  return candidato;
}

// ── "Crea tarea X" / "recuérdame X" → crear_tarea ────────────────────────────

final RegExp _reCreaTarea = RegExp(
  '^(?:cr${_le}a(?:me)?|agrega(?:me)?|a${_ln}ade(?:me)?|pon(?:me)?|nueva|'
  'agend${_la}me|agenda)\\s+(?:una\\s+)?(?:tarea|pendiente|tarea\\s+nueva)'
  r'\s*[:,\-]?\s+(.+)$',
  caseSensitive: false,
  dotAll: true,
);

final RegExp _reRecuerdame = RegExp(
  '^recu${_le}rda(?:me)?\\s+(?:que\\s+)?(.+)\$',
  caseSensitive: false,
  dotAll: true,
);

final RegExp _articuloInicial = RegExp(
  r'^(?:que\s+|de\s+|a\s+)',
  caseSensitive: false,
);

/// Contenido de una orden de crear tarea («recuérdame X», «crea tarea X»)
/// SIN interpretar la fecha, o null. Lo usan las fechas ampliadas del chat
/// (`core/comandos/fechas_ampliadas.dart`); no cambia [detectar].
String? contenidoCrearTarea(String texto) {
  final t = texto.trim();
  final m = _reCreaTarea.firstMatch(t) ?? _reRecuerdame.firstMatch(t);
  final c = m?.group(1)?.trim();
  if (c == null || c.isEmpty || _largo(c) > 160) return null;
  return c;
}

/// El título de tarea tal como lo arma `crear_tarea`.
String tituloDeTarea(String fuente) => primerRenglon(
  fuente,
  maxChars: 80,
).replaceFirst(_articuloInicial, '').trim();

IntencionRapida? _detectarCrearTarea(String textoOriginal, DateTime? ahora) {
  final texto = textoOriginal.trim();
  final m = _reCreaTarea.firstMatch(texto) ?? _reRecuerdame.firstMatch(texto);
  if (m == null) return null;
  final contenido = m.group(1)!.trim();
  if (contenido.isEmpty || _largo(contenido) > 160) return null;

  String? venceEn;
  var tituloFuente = contenido;
  if (ahora != null) {
    final r = fechas.parsear(contenido, ahora);
    if (r != null) {
      venceEn = fechas.isoLima(r.fecha);
      tituloFuente = r.textoLimpio.isEmpty ? contenido : r.textoLimpio;
    } else if (fechas.haySenalDeFecha(contenido)) {
      return null; // había fecha pero ambigua → no adivinamos
    }
  } else if (_marcadoresFecha.hasMatch(normRuta(contenido))) {
    return null;
  }

  final titulo = primerRenglon(
    tituloFuente,
    maxChars: 80,
  ).replaceFirst(_articuloInicial, '').trim();
  if (titulo.isEmpty) return null;
  return IntencionRapida(
    tipo: 'tool',
    nombre: 'crear_tarea',
    args: {'titulo': titulo, 'vence_en': ?venceEn},
    etiquetaMotivo: venceEn != null ? 'crea_tarea_fecha' : 'crea_tarea_simple',
  );
}

// ── "Qué tareas tengo hoy" → consultar_tareas (solo lectura) ─────────────────

final RegExp _reConsultaTareas = RegExp(
  r'^(?:'
  r'(?:que|q)\s+(?:tareas?|pendientes?)\s+(?:tengo|hay|me\s+quedan?)'
  r'|mis\s+(?:tareas|pendientes)'
  r'|(?:que|q)\s+tengo\s+(?:que\s+hacer|pendiente)'
  r'|tareas?(?:\s+pendientes?)?'
  r')'
  r'(?:\s+(?:de|para|d[eé]))?'
  r'\s*'
  r'(?<periodo>hoy|manana|esta\s+semana|pendientes?)?'
  r'\s*$',
);

String _isoDia(DateTime d) => fechas.isoPared(d).substring(0, 10);

IntencionRapida? _detectarConsultaTareas(String textoNorm, DateTime? ahora) {
  if (ahora == null) return null;
  final nucleo = fechas.recortar(textoNorm, ' .!?¡¿\n\t');
  final m = _reConsultaTareas.firstMatch(nucleo);
  if (m == null) return null;
  final periodo = m.namedGroup('periodo');
  final hoy = DateTime.utc(ahora.year, ahora.month, ahora.day);
  String? desde;
  String? hasta;
  var etiqueta = '';
  if (periodo == 'hoy') {
    desde = hasta = _isoDia(hoy);
    etiqueta = 'para hoy';
  } else if (periodo == 'manana') {
    desde = hasta = _isoDia(DateTime.utc(hoy.year, hoy.month, hoy.day + 1));
    etiqueta = 'para mañana';
  } else if (periodo != null && periodo.startsWith('esta')) {
    desde = _isoDia(hoy);
    hasta = _isoDia(
      DateTime.utc(hoy.year, hoy.month, hoy.day + 7 - hoy.weekday),
    );
    etiqueta = 'para esta semana';
  }
  return IntencionRapida(
    tipo: 'tool',
    nombre: 'consultar_tareas',
    args: {'estado': 'pendiente', 'vence_desde': ?desde, 'vence_hasta': ?hasta},
    mensaje: etiqueta,
    etiquetaMotivo: 'consulta_tareas',
  );
}

// ── API pública ──────────────────────────────────────────────────────────────

/// Devuelve la intención si el mensaje encaja LIMPIO en un patrón; `null` si
/// no. [ahora] es la hora de pared de Lima ([fechas.ahoraLima]); sin ella no
/// se resuelven fechas (cualquier fecha veta la ruta rápida).
IntencionRapida? detectar(
  String mensaje, {
  bool hayImagen = false,
  bool hayDocumento = false,
  String? modoActivo,
  DateTime? ahora,
}) {
  if (mensaje.trim().isEmpty) return null;
  if (hayImagen || hayDocumento) return null;
  if (modoActivo == 'tesis' || modoActivo == 'estudio') return null;
  final original = mensaje.trim();
  final norm = normRuta(original);

  return _detectarSaludo(norm) ??
      _detectarAnota(original) ??
      _detectarCrearTarea(original, ahora) ??
      _detectarConsultaTareas(norm, ahora);
}
