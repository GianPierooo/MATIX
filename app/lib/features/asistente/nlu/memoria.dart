/// Memoria corta de la conversación (docs/Asistente_Sin_IA.md §4.5): de qué
/// se habló último, para entender "muévelo a las 6", "bórralo", "lo de
/// mañana". Vive solo mientras dura el chat (nada se guarda ni se loggea).
///
/// La comparten todos los comandos (vía `ContextoComando.memoria`): tareas,
/// agenda, plata... cada handler [recordar]a lo que creó o nombró, y los
/// comandos de referencia leen [ultimo] filtrando por su [Referente.tipo].
class MemoriaConversacion {
  MemoriaConversacion({this.vigencia = const Duration(minutes: 30)});

  /// Pasado este tiempo sin hablar de algo, "eso" ya no se refiere a nada.
  final Duration vigencia;

  final List<Referente> _pila = [];
  DateTime? _ultimoDia;

  /// El último día del que se habló ("el viernes"), para "y a qué hora?".
  DateTime? get ultimoDia => _ultimoDia;

  void recordar(Referente r) {
    _pila
      ..removeWhere((x) => x.tipo == r.tipo && x.id == r.id)
      ..add(r);
    if (_pila.length > 10) _pila.removeAt(0);
    if (r.fecha != null) _ultimoDia = r.fecha;
  }

  void recordarDia(DateTime dia) => _ultimoDia = dia;

  /// Lo último nombrado (de [tipo], si se da) todavía vigente a [ahora].
  Referente? ultimo({String? tipo, DateTime? ahora}) {
    for (final r in _pila.reversed) {
      if (tipo != null && r.tipo != tipo) continue;
      if (ahora != null && ahora.difference(r.cuando) > vigencia) return null;
      return r;
    }
    return null;
  }

  /// Saca algo que ya no existe (se borró).
  void olvidar(String tipo, String id) =>
      _pila.removeWhere((x) => x.tipo == tipo && x.id == id);

  void limpiar() {
    _pila.clear();
    _ultimoDia = null;
  }
}

/// Algo de lo que se habló: una tarea, un evento, un gasto...
class Referente {
  const Referente({
    required this.tipo,
    required this.id,
    required this.titulo,
    required this.cuando,
    this.fecha,
  });

  /// 'tarea', 'evento', 'movimiento', 'apunte'...
  final String tipo;
  final String id;
  final String titulo;

  /// Cuándo se nombró (hora de pared de Lima), para la vigencia.
  final DateTime cuando;

  /// Su fecha (vence / empieza), si tiene.
  final DateTime? fecha;
}
