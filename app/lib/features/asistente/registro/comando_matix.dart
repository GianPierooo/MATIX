import '../../matix/data/matix_chat_repository.dart';
import '../nlu/memoria.dart';

/// Registro único de comandos del asistente SIN IA (docs/Asistente_Sin_IA.md,
/// fase 1). Port a Dart del registro de Python (`cerebro/app/comandos/
/// registro.py`): cada capacidad es UN comando que declara qué lo dispara
/// (verbos, sustantivos del dominio, entidades), su riesgo y UN handler.
///
/// Cómo se decide qué comando atiende una frase:
/// 1. Cada comando tiene un [Reconocedor] PURO (sin red ni base): mira la
///    frase y devuelve un [Reconocimiento] con lo que entendió, o null.
/// 2. Los candidatos se ordenan por [ComandoMatix.prioridad] y luego por
///    [Reconocimiento.puntaje] (en empate, gana el que se registró antes).
/// 3. Se llama al handler del primero; si devuelve null ("no era para mí",
///    p. ej. no encontró el alimento), se prueba el siguiente. Los comandos
///    de un mismo [ComandoMatix.grupo] comparten handler: si uno declina, el
///    resto del grupo no se vuelve a intentar.
///
/// Cómo conecta su sección cada área (CALENDARIO, APP...): declara sus
/// comandos con reconocedor y handler y los pasa al chat
/// (`MatixChatLocal(comandos: [...])`), o los registra en el [RegistroComandos]
/// del chat. El handler recibe el [Reconocimiento] (con lo ya extraído) y el
/// [ContextoComando] (mensaje original y hora de Lima), y devuelve el turno.
///
/// Riesgo: segura (consultar, crear), consecuente (borrar, cancelar, cambios
/// masivos: el handler pide confirmar) y prohibida (nunca se ejecuta por el
/// chat; el registro responde que no lo puede hacer).
enum Riesgo { segura, consecuente, prohibida }

/// Lo que un reconocedor entendió de la frase.
class Reconocimiento {
  const Reconocimiento(
    this.comando, {
    this.entidades = const {},
    this.puntaje = 1,
    this.dato,
  });

  final String comando;

  /// Entidades extraídas ("titulo", "fecha", "monto"...), para el handler y
  /// para medir el banco de frases.
  final Map<String, Object?> entidades;

  /// Qué tan seguro está (0..1). Desempata entre comandos de igual prioridad.
  final double puntaje;

  /// El objeto ya parseado por el parser del área (p. ej. una `OrdenTarea`),
  /// para que el handler no vuelva a parsear.
  final Object? dato;
}

/// Lo que el handler necesita además del reconocimiento.
class ContextoComando {
  const ContextoComando({
    required this.mensaje,
    required this.ahora,
    this.memoria,
  });

  /// La frase tal como llegó.
  final String mensaje;

  /// Hora de pared en Lima (`fechas_es.ahoraLima`).
  final DateTime ahora;

  /// Memoria corta de la conversación: lo último creado o nombrado. El
  /// handler [MemoriaConversacion.recordar]a lo que crea, mueve o encuentra,
  /// para que después "muévelo" o "bórralo" sepan de qué se habla.
  final MemoriaConversacion? memoria;
}

typedef Reconocedor = Reconocimiento? Function(String mensaje, DateTime ahora);

/// Ejecuta el comando. null = "no era para mí" (prueba el siguiente).
typedef HandlerComando =
    Future<ChatTurno?> Function(Reconocimiento r, ContextoComando ctx);

class ComandoMatix {
  const ComandoMatix({
    required this.nombre,
    required this.dominio,
    required this.descripcion,
    required this.riesgo,
    required this.reconocer,
    this.handler,
    this.verbos = const [],
    this.sustantivos = const [],
    this.entidades = const [],
    this.tablas = const [],
    this.ejemplos = const [],
    this.prioridad = 0,
    this.grupo,
  });

  /// Único en el registro, como en Python (`crear_tarea`, `plata_registrar`).
  final String nombre;

  /// Área dueña: tareas, apuntes, plata, comida, agenda, charla...
  final String dominio;
  final String descripcion;
  final Riesgo riesgo;
  final Reconocedor reconocer;
  final HandlerComando? handler;

  /// Verbos que lo disparan (normalizados, sin tildes). Documentan el comando
  /// y los usa el puntaje de intención (fase 2).
  final List<String> verbos;

  /// Sustantivos del dominio ("tarea", "gasto", "agua").
  final List<String> sustantivos;

  /// Entidades que usa ("titulo", "fecha", "monto"...).
  final List<String> entidades;

  /// Tablas que cambia (para refrescar la app).
  final List<String> tablas;

  /// Frases de ejemplo (ayuda y pruebas).
  final List<String> ejemplos;
  final int prioridad;
  final String? grupo;

  ComandoMatix conHandler(HandlerComando h) => ComandoMatix(
    nombre: nombre,
    dominio: dominio,
    descripcion: descripcion,
    riesgo: riesgo,
    reconocer: reconocer,
    handler: h,
    verbos: verbos,
    sustantivos: sustantivos,
    entidades: entidades,
    tablas: tablas,
    ejemplos: ejemplos,
    prioridad: prioridad,
    grupo: grupo,
  );
}

/// Un comando que reconoció la frase.
class Candidato {
  const Candidato(this.comando, this.reconocimiento);
  final ComandoMatix comando;
  final Reconocimiento reconocimiento;
}

class RegistroComandos {
  final _cmds = <String, ComandoMatix>{};

  /// Mensaje para lo prohibido: nunca se ejecuta por el chat.
  static const textoProhibido =
      'Eso no lo hago desde el chat. Hazlo tú desde la sección, con calma.';

  void registrar(ComandoMatix c) {
    if (_cmds.containsKey(c.nombre)) {
      throw ArgumentError('comando duplicado: ${c.nombre}');
    }
    _cmds[c.nombre] = c;
  }

  void registrarTodos(Iterable<ComandoMatix> cs) => cs.forEach(registrar);

  /// Conecta (o reemplaza) el handler de un comando ya registrado.
  void conectar(String nombre, HandlerComando h) {
    final c = _cmds[nombre];
    if (c == null) throw ArgumentError('no existe el comando: $nombre');
    _cmds[nombre] = c.conHandler(h);
  }

  ComandoMatix? get(String nombre) => _cmds[nombre];
  bool existe(String nombre) => _cmds.containsKey(nombre);

  /// En orden de registro.
  List<ComandoMatix> get comandos => List.unmodifiable(_cmds.values);
  List<String> get nombres => List.unmodifiable(_cmds.keys);

  /// Todos los que reconocen la frase, del mejor al peor. Un reconocedor que
  /// revienta cuenta como "no reconoce" (nunca tumba al chat).
  List<Candidato> candidatos(String mensaje, DateTime ahora) {
    final out = <(int, Candidato)>[];
    var i = 0;
    for (final c in _cmds.values) {
      Reconocimiento? r;
      try {
        r = c.reconocer(mensaje, ahora);
      } catch (_) {
        r = null;
      }
      if (r != null) out.add((i, Candidato(c, r)));
      i++;
    }
    out.sort((a, b) {
      final p = b.$2.comando.prioridad.compareTo(a.$2.comando.prioridad);
      if (p != 0) return p;
      final s = b.$2.reconocimiento.puntaje.compareTo(
        a.$2.reconocimiento.puntaje,
      );
      return s != 0 ? s : a.$1.compareTo(b.$1);
    });
    return [for (final x in out) x.$2];
  }

  /// El mejor candidato, sin ejecutar nada (para el banco de frases).
  Candidato? mejor(String mensaje, DateTime ahora) {
    final cs = candidatos(mensaje, ahora);
    return cs.isEmpty ? null : cs.first;
  }

  /// Empate real entre dos áreas: los dos mejores candidatos son de distinto
  /// dominio, con la misma prioridad y casi el mismo puntaje (≤ [margen]).
  /// Entonces no se adivina: el chat pregunta con opciones.
  (Candidato, Candidato)? empate(
    String mensaje,
    DateTime ahora, {
    double margen = 0.05,
  }) {
    final cs = [
      for (final c in candidatos(mensaje, ahora))
        if (c.comando.handler != null && c.comando.riesgo != Riesgo.prohibida)
          c,
    ];
    if (cs.length < 2) return null;
    final a = cs[0];
    final b = cs.firstWhere(
      (c) => c.comando.dominio != a.comando.dominio,
      orElse: () => a,
    );
    if (identical(a, b)) return null;
    if (a.comando.prioridad != b.comando.prioridad) return null;
    final d = a.reconocimiento.puntaje - b.reconocimiento.puntaje;
    return d.abs() <= margen ? (a, b) : null;
  }

  /// Ejecuta un candidato ya elegido (p. ej. tras resolver un empate).
  /// Los comandos que respondieron, en orden (los últimos 50). Sirve para
  /// medir el banco de frases (`asistente_es.json`): qué comando atendió
  /// cada pedido. No guarda el texto, solo el nombre del comando.
  final List<String> despachados = [];

  void _anotar(String nombre) {
    despachados.add(nombre);
    if (despachados.length > 50) despachados.removeAt(0);
  }

  Future<ChatTurno?> ejecutar(
    Candidato c,
    String mensaje,
    DateTime ahora, {
    MemoriaConversacion? memoria,
  }) async {
    if (c.comando.riesgo == Riesgo.prohibida) {
      return const ChatTurno(
        respuesta: textoProhibido,
        toolsUsadas: [],
        tablasCambiadas: [],
      );
    }
    final h = c.comando.handler;
    if (h == null) return null;
    final t = await h(
      c.reconocimiento,
      ContextoComando(mensaje: mensaje, ahora: ahora, memoria: memoria),
    );
    if (t != null) _anotar(c.comando.nombre);
    return t;
  }

  /// Ejecuta el primer candidato que acepte la frase. null si nadie la tomó.
  Future<ChatTurno?> despachar(
    String mensaje,
    DateTime ahora, {
    MemoriaConversacion? memoria,
  }) async {
    final ctx = ContextoComando(
      mensaje: mensaje,
      ahora: ahora,
      memoria: memoria,
    );
    final declinados = <String>{};
    for (final cand in candidatos(mensaje, ahora)) {
      final c = cand.comando;
      final g = c.grupo;
      if (g != null && declinados.contains(g)) continue;
      if (c.riesgo == Riesgo.prohibida) {
        return const ChatTurno(
          respuesta: textoProhibido,
          toolsUsadas: [],
          tablasCambiadas: [],
        );
      }
      final h = c.handler;
      if (h == null) continue;
      final t = await h(cand.reconocimiento, ctx);
      if (t != null) {
        _anotar(c.nombre);
        return t;
      }
      if (g != null) declinados.add(g);
    }
    return null;
  }
}
