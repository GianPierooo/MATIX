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

  String _diaHabito(DateTime? d, DateTime ahora) {
    if (d == null) return 'hoy';
    final dif = DateTime.utc(ahora.year, ahora.month, ahora.day).difference(d).inDays;
    return switch (dif) {
      0 => 'hoy',
      1 => 'ayer',
      2 => 'anteayer',
      _ => 'el ${const ['lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo'][d.weekday - 1]}',
    };
  }

  String _horaMinuto(int m) => horaMatix(DateTime.utc(2026, 1, 1, m ~/ 60, m % 60));

  ChatTurno _preguntarHabito(AccionHabito a, List<HabitoSuyo> hs, DateTime ahora) {
    final suyos = [for (final h in hs) if (h.id.isNotEmpty) h];
    _espera = _EsperaHabito(a, suyos);
    final h = a.habito, m = a.minuto;
    final hora = a.que == QueHabito.dudaHora;
    final String q;
    var ops = const ['Sí', 'No'];
    if (h == null) {
      q = hora ? '¿A cuál hábito le cambio la hora?' : '¿Cuál hiciste ${_diaHabito(a.dia, ahora)}?';
      ops = [for (final x in suyos) x.nombre, if (!hora && suyos.length > 1) 'Todos'];
    } else if (hora && m == null) {
      _espera = _EsperaHabito(a, suyos);
      return _turno('¿A qué hora te aviso de «${h.nombre}»?');
    } else if (hora) {
      q = '¿Te aviso de «${h.nombre}» todos los días a las ${_horaMinuto(m!)}?';
    } else if (a.que == QueHabito.no) {
      q = '«${h.nombre}» ya está marcado ${_diaHabito(a.dia, ahora)}. ¿Lo quito?';
    } else {
      q = '¿Te marco «${h.nombre}» como hecho ${_diaHabito(a.dia, ahora)}?';
    }
    return _turno(
      q,
      opciones: BloqueOpciones(pregunta: q, opciones: ops, tipo: 'seleccion_unica'),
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
    String? abre;
    void hecho(String s, AccionHabito a, [DeshacerAccion? u]) {
      dichos.add(s);
      if (u != null) deshacer.add(u);
      nuevos.add((accion: a, deshacer: u, cuando: ahora));
    }

    for (final a in as) {
      final h = a.habito;
      final dia = _diaHabito(a.dia, ahora);
      if (h == null) {
        if (a.que == QueHabito.no) {
          dichos.add('Tranquilo, no pasa nada. No marco nada $dia.');
        } else {
          pregunta ??= a;
        }
        continue;
      }
      if (h.id.isEmpty) {
        if (a.que == QueHabito.no || a.que == QueHabito.luego) continue;
        abre = 'ingles';
        dichos.add(
          a.que == QueHabito.abrir
              ? 'Vamos, te abro Inglés.'
              : 'Todavía no empiezas tu plan de inglés, así que no tengo dónde marcarlo. Te lo abro.',
        );
        continue;
      }
      switch (a.que) {
        case QueHabito.hecho:
          if (voz.avanceDe(h, a.dia!) != null) {
            hecho('«${h.nombre}» ya estaba marcado $dia.', a);
            continue;
          }
          final id = await voz.marcar(h, a.dia!, minimo: a.minimo);
          hecho(
            a.minimo
                ? 'Listo, marqué «${h.nombre}» $dia con lo mínimo. También cuenta.'
                : 'Listo, marqué «${h.nombre}» $dia.',
            a,
            DeshacerAccion(
              ejecutar: () async {
                await voz.quitar(id);
                return 'Quité la marca de «${h.nombre}».';
              },
            ),
          );
        case QueHabito.no:
          if (voz.avanceDe(h, a.dia!) != null) {
            pregunta ??= a;
          } else {
            hecho('Tranquilo, «${h.nombre}» queda sin marcar $dia.', a);
          }
        case QueHabito.hora:
          final previo = h.avisoMinuto;
          await voz.cambiarHora(h, a.minuto);
          hecho(
            'Listo, te aviso de «${h.nombre}» todos los días a las ${_horaMinuto(a.minuto!)}.',
            a,
            DeshacerAccion(
              ejecutar: () async {
                await voz.cambiarHora(h, previo);
                return 'El aviso de «${h.nombre}» volvió a su hora de antes.';
              },
            ),
          );
        case QueHabito.abrir:
          abre = 'ingles';
          dichos.add('Vamos, te abro Inglés.');
        case QueHabito.luego:
          hecho('Dale. Cuando hagas «${h.nombre}» me dices y lo marco.', AccionHabito(QueHabito.no, h, dia: DateTime.utc(ahora.year, ahora.month, ahora.day)));
        case QueHabito.duda || QueHabito.dudaHora:
          pregunta ??= a;
      }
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
      navegacion: abre,
      deshacer: u,
    );
    if (pregunta == null) return base;
    final q = _preguntarHabito(pregunta, hs, ahora);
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
      return _hacerHabitos(
        voz,
        [
          a.con(
            habito: h,
            que: hora && a.minuto != null ? QueHabito.hora : null,
            minuto: hora && a.minuto != null ? minutoDicho('a las ${a.minuto! ~/ 60 > 12 ? a.minuto! ~/ 60 - 12 : a.minuto! ~/ 60}:${(a.minuto! % 60).toString().padLeft(2, '0')}', antes: h.avisoMinuto) : null,
          ),
        ],
        hs,
        ahora,
      );
    }
    final si = RegExp(r'^(?:si+|ya|dale|claro|ok|oki|okey|bueno|correcto|exacto|eso|asi\s+es|marcalo|quitalo|de\s+una|obvio)(?:\s+(?:si|por\s+favor|porfa|marcalo|quitalo|pues|claro|dale|ponlo))*$').hasMatch(n);
    if (hora) {
      final m = si ? a.minuto : minutoDicho(fechas.normFecha(horasDichas(respuesta)), antes: a.habito!.avisoMinuto) ??
          minutoDicho('a las ${fechas.normFecha(horasDichas(respuesta)).trim()}', antes: a.habito!.avisoMinuto);
      if (m == null || n.split(' ').length > 7) return null;
      return _hacerHabitos(voz, [a.con(que: QueHabito.hora, minuto: m)], hs, ahora);
    }
    if (!si) return null;
    if (a.que == QueHabito.no) {
      final id = voz.avanceDe(a.habito!, a.dia!);
      if (id != null) await voz.quitar(id);
      return ChatTurno(
        respuesta: 'Listo, «${a.habito!.nombre}» quedó sin marcar.',
        toolsUsadas: const [],
        tablasCambiadas: const ['metas'],
      );
    }
    return _hacerHabitos(voz, [a.con(que: QueHabito.hecho)], hs, ahora);
  }
}
