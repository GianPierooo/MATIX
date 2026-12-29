part of 'matix_chat_local.dart';

/// Falta un "sí", cuál hábito o a qué hora.
class _EsperaHabito extends _Espera {
  const _EsperaHabito(this.accion, this.opciones);
  final AccionHabito accion;
  final List<HabitoSuyo> opciones;
}

typedef _HabitoReciente = ({
  AccionHabito accion,
  DeshacerAccion? deshacer,
  DateTime cuando,
});

/// Hábitos diarios por voz: marcarlos, dejarlos pasar, moverles la hora y
/// abrir Inglés. Lo que la frase traiga de más sigue el camino de siempre.
extension _Habitos on MatixChatLocal {
  Future<ChatTurno?> _porHabitos(String mensaje, DateTime ahora) async {
    final voz = _habitosVoz;
    final antes = _habitosRecientes;
    _habitosRecientes = const [];
    if (voz == null ||
        _chips.contains(mensaje) ||
        RegExp(r'^(?:crea|crear|nueva)\s+tarea').hasMatch(fechas.normFecha(mensaje))) {
      return null;
    }
    final hs = await voz.listar();
    if (hs.isEmpty) return null;
    if (antes.isNotEmpty && ahora.difference(antes.last.cuando).inMinutes.abs() <= 10) {
      final t = await _corregirHabito(voz, mensaje, antes, hs, ahora);
      if (t != null) return t;
    }
    final charla = _conversador;
    final abierta = charla?.abierta ?? false;
    final l = leerHabitos(mensaje, ahora, hs);
    if (l == null) {
      if (abierta ||
          _porConfirmar.actual != null ||
          _ultima != null ||
          memoria.ultimo(ahora: ahora) != null ||
          hs.every((h) => h.id.isEmpty)) {
        return null;
      }
      final a = habitoSinNombre(mensaje, ahora) ?? horaSinNombre(mensaje);
      return a == null ? null : _hacerHabitos(voz, [a], hs, ahora);
    }
    final t = await _hacerHabitos(voz, l.acciones, hs, ahora);
    if (l.resto.isEmpty) return abierta ? charla!.volver(t, ahora) : t;
    final espera = _espera;
    _espera = null;
    final recientes = _habitosRecientes;
    _sinHabitos = true;
    final ChatTurno otro;
    try {
      otro = await _enviar(l.resto, const [], null);
    } finally {
      _sinHabitos = false;
    }
    _habitosRecientes = recientes;
    _espera ??= espera;
    final junto = _unir([t, otro]);
    final u = junto.deshacer;
    if (u != null) {
      _deshacible = (deshacer: u, tablas: junto.tablasCambiadas, cuando: ahora);
    }
    return junto;
  }

  ChatTurno _preguntarHabito(HabitosVoz voz, AccionHabito a, List<HabitoSuyo> hs, DateTime ahora) {
    final suyos = [for (final h in hs) if (h.id.isNotEmpty) h];
    _espera = _EsperaHabito(a, suyos);
    final p = voz.preguntaDe(a, suyos, ahora);
    return _turno(
      p.pregunta,
      opciones: p.opciones.isEmpty
          ? null
          : BloqueOpciones(pregunta: p.pregunta, opciones: p.opciones, tipo: 'seleccion_unica'),
    );
  }

  Future<ChatTurno> _hacerHabitos(
    HabitosVoz voz,
    List<AccionHabito> as,
    List<HabitoSuyo> hs,
    DateTime ahora,
  ) async {
    final dichos = <String>[];
    final deshacer = <DeshacerAccion>[];
    final nuevos = <_HabitoReciente>[];
    AccionHabito? pregunta;
    var abre = false;
    for (final a in as) {
      if (voz.falta(a)) {
        pregunta ??= a;
        continue;
      }
      final r = await voz.hacer(a, ahora);
      if (r == null) continue;
      dichos.add(r.dice);
      abre = abre || r.abre;
      final u = r.deshacer == null ? null : DeshacerAccion(ejecutar: r.deshacer!);
      if (u != null) deshacer.add(u);
      if (r.queda case final q?) nuevos.add((accion: q, deshacer: u, cuando: ahora));
    }
    _ultima = null;
    _habitosRecientes = nuevos;
    final u = deshacer.isEmpty
        ? null
        : deshacer.length == 1
        ? deshacer.single
        : _deshacerTodo(deshacer);
    final tablas = [if (u != null) 'metas'];
    if (u != null) _deshacible = (deshacer: u, tablas: tablas, cuando: ahora);
    final base = ChatTurno(
      respuesta: dichos.isEmpty && pregunta == null ? 'Dale, sin problema.' : dichos.join(' '),
      toolsUsadas: [if (u != null) 'marcar_habito'],
      tablasCambiadas: tablas,
      navegacion: abre ? 'ingles' : null,
      deshacer: u,
    );
    if (pregunta == null) return base;
    final q = _preguntarHabito(voz, pregunta, hs, ahora);
    return dichos.isEmpty ? q : _unir([base, q]);
  }

  Future<ChatTurno?> _corregirHabito(
    HabitosVoz voz,
    String mensaje,
    List<_HabitoReciente> antes,
    List<HabitoSuyo> hs,
    DateTime ahora,
  ) async {
    final nombrado = habitoNombrado(mensaje, hs);
    final r = antes.where((x) => x.accion.habito?.id == nombrado?.id).firstOrNull ?? antes.last;
    final c = corregirHabito(mensaje, r.accion, ahora, hs);
    if (c == null) return null;
    final u = r.deshacer;
    if (u != null) {
      await u.ejecutar();
      _deshacible = null;
    } else if (r.accion.que == QueHabito.hecho && c.quitar) {
      return _hacerHabitos(voz, [r.accion.con(que: QueHabito.no)], hs, ahora);
    }
    final a = c.accion;
    if (a == null) {
      _ultima = null;
      _habitosRecientes = [
        if (r.accion.que == QueHabito.hecho)
          (accion: r.accion.con(que: QueHabito.no), deshacer: null, cuando: ahora),
      ];
      return ChatTurno(
        respuesta: r.accion.que == QueHabito.hora
            ? 'Listo, dejé el aviso como estaba.'
            : 'Listo, «${r.accion.habito!.nombre}» quedó sin marcar.',
        toolsUsadas: const [],
        tablasCambiadas: const ['metas'],
      );
    }
    // Se vuelve a leer: la marca de antes ya no está.
    final frescos = await voz.listar();
    final h = frescos.where((x) => x.id == a.habito?.id).firstOrNull ?? a.habito;
    final t = await _hacerHabitos(voz, [a.con(habito: h)], frescos, ahora);
    return ChatTurno(
      respuesta: 'Corregido. ${t.respuesta}',
      toolsUsadas: t.toolsUsadas,
      tablasCambiadas: {...t.tablasCambiadas, 'metas'}.toList(),
      navegacion: t.navegacion,
      opciones: t.opciones,
      deshacer: t.deshacer,
    );
  }

  Future<ChatTurno?> _responderHabito(_EsperaHabito e, String respuesta, DateTime ahora) async {
    final voz = _habitosVoz!;
    final hs = await voz.listar();
    final n = fechas.normFecha(respuesta).replaceAll(RegExp(r'[.,!¿?]'), '').trim();
    final a = e.accion;
    if (RegExp(r'^(?:no|nada|ninguno|dejalo|olvidalo|no\s+gracias)(?:\s+(?:dejalo|gracias|nada|ninguno))?$').hasMatch(n)) {
      return _turno('Listo, lo dejo como está.');
    }
    final hora = a.que == QueHabito.dudaHora;
    if (a.habito == null) {
      final h = habitoNombrado(respuesta, e.opciones);
      if (h == null) {
        if (!hora && RegExp(r'^(?:todos?|los\s+(?:dos|2|3|tres|4|cuatro))$').hasMatch(n)) {
          return _hacerHabitos(voz, [for (final x in e.opciones) a.con(habito: x)], hs, ahora);
        }
        // Dijo una hora o un día, pero no cuál: es otra cosa.
        return null;
      }
      if (n.split(' ').length > 5) return null;
      return _hacerHabitos(voz, [a.conCual(h)], hs, ahora);
    }
    final si = RegExp(r'^(?:si+|ya|dale|claro|ok|oki|okey|bueno|correcto|exacto|eso|asi\s+es|marcalo|quitalo|de\s+una|obvio)(?:\s+(?:si|por\s+favor|porfa|marcalo|quitalo|pues|claro|dale|ponlo))*$').hasMatch(n);
    if (hora) {
      final m = si ? a.minuto : minutoDicho(fechas.normFecha(horasDichas(respuesta)), antes: a.habito!.avisoMinuto) ??
          minutoDicho('a las ${fechas.normFecha(horasDichas(respuesta)).trim()}', antes: a.habito!.avisoMinuto);
      if (m == null || n.split(' ').length > 7) return null;
      return _hacerHabitos(voz, [a.con(que: QueHabito.hora, minuto: m)], hs, ahora);
    }
    if (!si) return null;
    return _hacerHabitos(voz, [voz.siDijo(a)], hs, ahora);
  }
}
