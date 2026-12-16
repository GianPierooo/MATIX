/// Comandos de la Agenda para el asistente SIN IA (docs/Asistente_Sin_IA.md
/// §8, CALENDARIO parte B): agendar, mover o cambiar la hora, cambiar la
/// duración y cancelar eventos desde el chat.
///
/// Las frases las entiende `orden_evento.dart` (puro); aquí se busca el
/// evento, se guarda con el repositorio de eventos (que avisa a Google solo,
/// vía `alCambiar`) y se arma la respuesta: tarjeta del evento, Deshacer y,
/// si la hora era dudosa, chips para corregirla.
///
/// Recuerda el último evento del que se habló ("muévelo a las 6") y, cuando
/// pregunta algo (¿cuál de estos?, ¿lo cancelo?, ¿para cuándo?), la respuesta
/// del siguiente turno. Cancelar es consecuente: siempre pide confirmación.
library;

import '../../../core/comandos/fechas_es.dart' as fechas;
import '../../asistente/nlu/difuso.dart';
import '../../asistente/nlu/memoria.dart';
import '../../asistente/registro/comando_matix.dart';
import '../../eventos/data/eventos_repository.dart';
import '../../eventos/domain/borrador_evento.dart';
import '../../eventos/domain/evento.dart';
import '../../eventos/domain/recordatorio_evento.dart';
import '../../eventos/domain/recurrencia.dart';
import '../../matix/data/matix_chat_repository.dart';
import '../../matix/domain/respuesta_asistente.dart';
import '../../tareas/domain/ordenes_tareas.dart' show fraseFecha;
import '../domain/orden_evento.dart';

class ComandosAgenda {
  ComandosAgenda({required EventosRepository eventos}) : _eventos = eventos;

  final EventosRepository _eventos;

  /// Prioridad base: por encima de Tareas (100) y por debajo de Plata y
  /// Comida (1000, 990). La respuesta a una pregunta pendiente va primero.
  static const prioridad = 500;
  static const prioridadRespuesta = 980;

  /// Cuánto vale una pregunta pendiente. Pasado esto, un «sí» suelto ya no
  /// cancela nada.
  static const vigencia = Duration(minutes: 3);

  /// Hasta cuándo se buscan eventos ("lo de mañana", "el de Juan").
  static const ventanaBusqueda = Duration(days: 60);

  String? _ultimoId;

  /// Memoria corta compartida con los demás comandos (SIN-IA, §9): llega en
  /// cada `ContextoComando`. Sin ella (tests viejos) se usa [_ultimoId].
  MemoriaConversacion? _memoria;

  /// La serie que se acaba de crear: el chip de la hora la cambia entera.
  String? _serieNueva;
  _Espera? _espera;

  /// El último evento creado o tocado por el chat (para "muévelo").
  String? get ultimoId => _ultimoId;

  List<ComandoMatix> comandos() => [
    ComandoMatix(
      nombre: 'responder_agenda',
      dominio: 'agenda',
      descripcion: 'Respuesta a lo que la Agenda acaba de preguntar.',
      riesgo: Riesgo.consecuente,
      reconocer: _reconocerRespuesta,
      handler: (r, c) {
        _memoria = c.memoria ?? _memoria;
        return _responder(r.dato! as _Respuesta, c.ahora);
      },
      verbos: const ['si', 'no', 'dale'],
      tablas: const ['eventos'],
      prioridad: prioridadRespuesta,
    ),
    ComandoMatix(
      nombre: 'agendar_evento',
      dominio: 'agenda',
      descripcion:
          'Agenda un evento con día, hora o rango, lugar, persona, '
          'repetición y aviso.',
      riesgo: Riesgo.segura,
      reconocer: (m, a) {
        final o = detectarAgendar(m, a);
        if (o == null) return null;
        return Reconocimiento(
          'agendar_evento',
          entidades: {'titulo': o.titulo, 'inicio': o.inicio, 'lugar': o.lugar},
          dato: o,
        );
      },
      handler: (r, c) {
        _memoria = c.memoria ?? _memoria;
        return _agendar(r.dato! as OrdenAgendar, c.ahora);
      },
      verbos: const ['agenda', 'agendame', 'programa', 'tengo'],
      sustantivos: const ['evento', 'reunion', 'cita', 'calendario'],
      entidades: const ['titulo', 'inicio', 'fin', 'lugar', 'persona'],
      tablas: const ['eventos'],
      ejemplos: const [
        'agéndame dentista mañana a las 4pm',
        'agenda reunión con Juan el viernes de 3 a 5pm en la oficina',
        'pon en mi calendario yoga todos los lunes a las 7am',
      ],
      prioridad: prioridad,
    ),
    _orden(
      AccionEvento.mover,
      'mover_evento',
      'Mueve un evento de día u hora.',
      const ['mueve', 'cambia', 'pasa', 'posterga', 'adelanta'],
      const [
        'mueve la reunión con Juan al viernes a las 4pm',
        'muévelo a las 6pm',
      ],
    ),
    _orden(
      AccionEvento.duracion,
      'duracion_evento',
      'Cambia cuánto dura un evento.',
      const ['dure', 'alarga', 'acorta'],
      const ['que la reunión dure 2 horas'],
    ),
    _orden(
      AccionEvento.cancelar,
      'cancelar_evento',
      'Cancela un evento (pide confirmación).',
      const ['cancela', 'borra', 'quita'],
      const ['cancela lo de mañana', 'cancela el dentista'],
      riesgo: Riesgo.consecuente,
    ),
  ];

  ComandoMatix _orden(
    AccionEvento accion,
    String nombre,
    String descripcion,
    List<String> verbos,
    List<String> ejemplos, {
    Riesgo riesgo = Riesgo.segura,
  }) => ComandoMatix(
    nombre: nombre,
    dominio: 'agenda',
    descripcion: descripcion,
    riesgo: riesgo,
    reconocer: (m, a) {
      final o = detectarOrdenEvento(m, a);
      if (o == null || o.accion != accion) return null;
      return Reconocimiento(
        nombre,
        entidades: {'evento': o.ref.palabras.join(' '), 'dia': o.ref.dia},
        // Sin "evento", "reunión"... puede ser de Tareas: puntaje menor.
        puntaje: o.explicito ? 1 : 0.5,
        dato: o,
      );
    },
    handler: (r, c) {
      _memoria = c.memoria ?? _memoria;
      return _ordenar(r.dato! as OrdenEvento, c.ahora);
    },
    verbos: verbos,
    sustantivos: const ['evento', 'reunion', 'cita'],
    entidades: const ['evento', 'dia', 'hora'],
    tablas: const ['eventos'],
    ejemplos: ejemplos,
    prioridad: prioridad,
  );

  // ── Respuestas a lo que se preguntó ─────────────────────────────────────

  /// Se llama UNA vez por mensaje (el registro prueba todos los
  /// reconocedores): si el mensaje no responde la pregunta pendiente, la
  /// pregunta se olvida. Así un «sí» dicho más tarde nunca cancela nada.
  Reconocimiento? _reconocerRespuesta(String mensaje, DateTime ahora) {
    final e = _espera;
    if (e == null) return null;
    final r = _leerRespuesta(e, mensaje, ahora);
    if (r == null || ahora.difference(e.creada) > vigencia) {
      _espera = null;
      return null;
    }
    return Reconocimiento('responder_agenda', dato: r);
  }

  _Respuesta? _leerRespuesta(_Espera e, String mensaje, DateTime ahora) {
    final n = fechas
        .normFecha(mensaje.trim())
        .replaceAll(RegExp(r'[¡!¿?.,]'), '');
    final no = RegExp(
      r'^(?:no|nop|nel|mejor no|no gracias|dejalo|olvidalo|nada|no lo canceles|'
      r'no dejalo|ninguno|ninguna)\b',
    ).hasMatch(n);
    switch (e) {
      case _EsperaConfirmar():
        if (no) return const _Respuesta.no();
        if (RegExp(
          r'\btoda\s+la\s+serie\b|\btodos?\b|\bsiempre\b',
        ).hasMatch(n)) {
          return e.evento.esOcurrencia
              ? const _Respuesta.si(serie: true)
              : null;
        }
        if (RegExp(
          r'^(?:si|sip|dale|ya|ok|okey|claro|confirmo|cancelalo|'
          r'cancelala|hazlo|de una|solo esta(?: vez)?|esta vez)\b',
        ).hasMatch(n)) {
          return const _Respuesta.si();
        }
        return null;
      case _EsperaEleccion():
        if (no) return const _Respuesta.no();
        final k = int.tryParse(n.trim());
        if (k != null && k >= 1 && k <= e.opciones.length) {
          return _Respuesta.elige(e.opciones[k - 1]);
        }
        for (var i = 0; i < e.opciones.length; i++) {
          if (fechas.normFecha(e.etiquetas[i]) == n.trim()) {
            return _Respuesta.elige(e.opciones[i]);
          }
        }
        final m = buscarEventos(e.opciones, refDe(n, ahora), ahora);
        return m.length == 1 ? _Respuesta.elige(m.single) : null;
      case _EsperaParecido():
        if (no) return const _Respuesta.no();
        if (RegExp(
          r'^(?:si|sip|dale|ya|ok|okey|claro|eso|ese|esa|exacto)\b',
        ).hasMatch(n)) {
          return _Respuesta.elige(e.evento);
        }
        return null;
      case _EsperaCuando():
        if (no) return const _Respuesta.no();
        final o = detectarAgendar('agenda ${e.titulo} $mensaje', ahora);
        if (o == null || o.sinFecha) return null;
        return _Respuesta.agenda(o);
    }
  }

  Future<ChatTurno?> _responder(_Respuesta r, DateTime ahora) async {
    final e = _espera;
    _espera = null;
    if (e == null) return null;
    if (r.no) return _turno('Listo, lo dejo como estaba.');
    switch (e) {
      case _EsperaConfirmar():
        return _cancelar(e.evento, ahora, serie: r.serie);
      case _EsperaEleccion():
        return _aplicar(e.orden, r.elegido!, ahora);
      case _EsperaParecido():
        return _aplicar(e.orden, r.elegido!, ahora);
      case _EsperaCuando():
        return _agendar(r.agenda!, ahora);
    }
  }

  // ── Agendar ─────────────────────────────────────────────────────────────

  Future<ChatTurno> _agendar(OrdenAgendar o, DateTime ahora) async {
    _espera = null;
    if (o.sinFecha) {
      _espera = _EsperaCuando(o.titulo, ahora);
      return _turno(
        '¿Para cuándo agendo «${o.titulo}»? Dímelo así: «mañana a las '
        '4pm», «el viernes de 3 a 5pm» o «el 20 todo el día».',
      );
    }
    final inicio = o.inicio!;
    final aviso = o.sinAviso
        ? null
        : o.avisoMin ?? (o.todoElDia ? null : recordatorioPorDefectoMin);
    final e = await _eventos.crear(
      titulo: o.titulo,
      iniciaEn: fechas.limaAInstante(inicio),
      terminaEn: o.fin == null ? null : fechas.limaAInstante(o.fin!),
      todoElDia: o.todoElDia,
      ubicacion: o.lugar,
      recordatorioOffsetMin: aviso,
      regla: o.regla,
    );
    _recordar(e, inicio, ahora);
    final partes = StringBuffer('Listo, agendé «${o.titulo}» ')
      ..write(
        o.repeticion != null
            ? _fraseSerie(o.repeticion!, inicio, o)
            : _cuando(inicio, o.fin, o.todoElDia, ahora),
      );
    if (o.lugar != null) partes.write(' en ${o.lugar}');
    partes.write(_punto(partes.toString()));
    if (aviso != null && o.avisoMin != null) {
      partes.write(' Te aviso ${_duracion(aviso)} antes.');
    }
    if (o.alternativa != null) {
      partes.write(' ¿Era otra hora? Toca la corrección de abajo.');
    }
    if (o.soloPrimeraVez != null) {
      partes.write(
        ' Todavía no guardo eventos que se repiten ${o.soloPrimeraVez}: '
        'lo agendé solo esa primera vez.',
      );
    }
    if (o.regla != null) _serieNueva = e.id;
    return ChatTurno(
      respuesta: partes.toString(),
      toolsUsadas: const ['crear_evento'],
      tablasCambiadas: const ['eventos'],
      tarjetas: [_tarjeta(e, inicio: inicio, fin: o.fin)],
      correcciones: _chipAlternativa(
        o.alternativa,
        inicio,
        serie: o.regla != null,
      ),
      deshacer: DeshacerAccion(
        ejecutar: () async {
          await _eventos.borrar(e.id);
          _olvidar(e.id);
          return 'Listo, quité «${o.titulo}» de tu agenda.';
        },
      ),
    );
  }

  /// La otra lectura de "a las 5": el chip manda la frase que mueve el
  /// evento (o la serie recién creada) a esa hora.
  List<ChipCorreccion> _chipAlternativa(
    DateTime? alt,
    DateTime inicio, {
    bool serie = false,
  }) {
    if (alt == null) return const [];
    final mismoDia =
        serie ||
        (alt.year == inicio.year &&
            alt.month == inicio.month &&
            alt.day == inicio.day);
    final mm = alt.minute == 0
        ? ''
        : ':${alt.minute.toString().padLeft(2, '0')}';
    final h12 = alt.hour % 12 == 0 ? 12 : alt.hour % 12;
    final hora = '$h12$mm${alt.hour < 12 ? 'am' : 'pm'}';
    return [
      ChipCorreccion(
        etiqueta: mismoDia ? _hora(alt) : '${_diaCorto(alt)}, ${_hora(alt)}',
        mensaje: mismoDia
            ? 'muévelo a las $hora'
            : 'muévelo para el ${alt.day} a las $hora',
      ),
    ];
  }

  // ── Mover, duración, cancelar ───────────────────────────────────────────

  Future<ChatTurno?> _ordenar(OrdenEvento o, DateTime ahora) async {
    final todos = await _eventos.listar();
    final ocurrencias = ocurrenciasPara(todos, ahora);
    final lista = buscarEventos(
      ocurrencias,
      o.ref,
      ahora,
      ultimoId: _ultimoEvento(ahora),
    );
    if (o.ref.dia != null) _memoria?.recordarDia(o.ref.dia!);
    if (lista.isEmpty && o.ref.palabras.isNotEmpty) {
      // No calza tal cual: el más parecido, si se parece bastante. Sin
      // "evento", "reunión"... se exige más (puede ser una tarea).
      final parecido = _parecido(ocurrencias, o, ahora);
      if (parecido != null) {
        _espera = _EsperaParecido(o, parecido, ahora);
        final p =
            '¿Te refieres a «${parecido.titulo}» de '
            '${_cuando(fechas.ahoraLima(parecido.iniciaEn), null, parecido.todoElDia, ahora)}?';
        return ChatTurno(
          respuesta: 'No encontré «${o.ref.palabras.join(' ')}» tal cual. $p',
          toolsUsadas: const [],
          tablasCambiadas: const [],
          opciones: BloqueOpciones(
            pregunta: p,
            opciones: const ['Sí', 'No'],
            tipo: 'seleccion_unica',
          ),
        );
      }
    }
    if (lista.isEmpty) {
      // Sin "evento", "reunión"...: puede ser una tarea. Que siga Tareas.
      if (!o.explicito) return null;
      _espera = null;
      return _turno(
        'No encontré ese evento en tu agenda. Dime cómo se llama, por '
        'ejemplo «mueve el dentista al viernes a las 4pm».',
      );
    }
    _espera = null;
    if (lista.length > 1) {
      final opciones = lista.take(5).toList();
      final etiquetas = [
        for (final e in opciones)
          '${e.titulo} · ${_cuando(fechas.ahoraLima(e.iniciaEn), null, e.todoElDia, ahora)}',
      ];
      _espera = _EsperaEleccion(o, opciones, etiquetas, ahora);
      return ChatTurno(
        respuesta: 'Encontré varios. ¿Cuál?',
        toolsUsadas: const [],
        tablasCambiadas: const [],
        opciones: BloqueOpciones(
          pregunta: '¿Cuál?',
          opciones: etiquetas,
          tipo: 'seleccion_unica',
        ),
      );
    }
    return _aplicar(o, lista.single, ahora);
  }

  Future<ChatTurno> _aplicar(OrdenEvento o, Evento e, DateTime ahora) async {
    _recordar(e, fechas.ahoraLima(e.iniciaEn), ahora);
    switch (o.accion) {
      case AccionEvento.mover:
        return _mover(o, e, ahora);
      case AccionEvento.duracion:
        return _cambiarDuracion(o, e, ahora);
      case AccionEvento.cancelar:
        return _preguntarCancelar(e, ahora);
    }
  }

  Future<ChatTurno> _mover(OrdenEvento o, Evento e, DateTime ahora) async {
    final ancla = e.serie;
    if (ancla != null &&
        ancla.id == _serieNueva &&
        o.nuevaHora != null &&
        o.nuevoDia == null) {
      return _moverHoraSerie(o, ancla, ahora);
    }
    final inicio = fechas.ahoraLima(e.iniciaEn);
    var nuevo = nuevoInicio(inicio, o);
    var todoElDia = e.todoElDia;
    var minutos = e.terminaEn?.difference(e.iniciaEn).inMinutes;
    if (e.todoElDia && o.nuevaHora != null) {
      // Le pone hora a un evento de todo el día: queda de una hora.
      todoElDia = false;
      minutos = 60;
    }
    if (todoElDia) nuevo = DateTime.utc(nuevo.year, nuevo.month, nuevo.day);
    if (!todoElDia && !nuevo.isAfter(ahora)) {
      return _turno(
        'Esa hora ya pasó. Dime un día y hora que vengan, por ejemplo '
        '«muévelo para mañana a las 5pm».',
      );
    }
    final fin = minutos == null ? null : nuevo.add(Duration(minutes: minutos));
    final iniI = fechas.limaAInstante(nuevo);
    final antes = _foto(e);
    final serie = e.esOcurrencia;
    await _eventos.actualizar(
      e.id,
      {
        'inicia_en': iniI.toIso8601String(),
        'termina_en': fin == null
            ? null
            : fechas.limaAInstante(fin).toIso8601String(),
        'todo_el_dia': todoElDia,
        'recordar_en': momentoRecordatorio(
          iniI,
          e.recordatorioOffsetMin,
        )?.toUtc().toIso8601String(),
      },
      alcance: serie ? AlcanceSerie.soloEsta : AlcanceSerie.todaSerie,
      fecha: serie ? e.iniciaEn : null,
    );
    final cuando = _cuando(nuevo, fin, todoElDia, ahora);
    return ChatTurno(
      respuesta: _conPunto(
        'Listo, moví «${e.titulo}» para $cuando'
        '${serie ? ' (solo esa vez; la serie sigue igual)' : ''}',
      ),
      toolsUsadas: const ['editar_evento'],
      tablasCambiadas: const ['eventos'],
      tarjetas: [_tarjeta(e, inicio: nuevo, fin: fin, todoElDia: todoElDia)],
      correcciones: o.horaDudosa == null
          ? const []
          : _chipAlternativa(
              nuevo.add(Duration(hours: nuevo.hour < 12 ? 12 : -12)),
              nuevo,
            ),
      deshacer: serie ? null : _deshacerEdicion(e, antes),
    );
  }

  /// "muévelo a las 5am" justo después de crear una serie (el chip): la
  /// hora cambia en toda la serie, no solo en una vez.
  Future<ChatTurno> _moverHoraSerie(
    OrdenEvento o,
    Evento ancla,
    DateTime ahora,
  ) async {
    final ini = fechas.ahoraLima(ancla.iniciaEn);
    final nuevo = DateTime.utc(
      ini.year,
      ini.month,
      ini.day,
      o.nuevaHora![0],
      o.nuevaHora![1],
    );
    final minutos = ancla.terminaEn?.difference(ancla.iniciaEn).inMinutes;
    final fin = minutos == null ? null : nuevo.add(Duration(minutes: minutos));
    final iniI = fechas.limaAInstante(nuevo);
    final antes = _foto(ancla);
    await _eventos.actualizar(ancla.id, {
      'inicia_en': iniI.toIso8601String(),
      'termina_en': fin == null
          ? null
          : fechas.limaAInstante(fin).toIso8601String(),
      'todo_el_dia': false,
      'recordar_en': momentoRecordatorio(
        iniI,
        ancla.recordatorioOffsetMin,
      )?.toUtc().toIso8601String(),
    });
    return ChatTurno(
      respuesta:
          'Listo, «${ancla.titulo}» ahora es a las ${_hora(nuevo)}, '
          'todas las veces.',
      toolsUsadas: const ['editar_evento'],
      tablasCambiadas: const ['eventos'],
      tarjetas: [_tarjeta(ancla, inicio: nuevo, fin: fin)],
      deshacer: _deshacerEdicion(ancla, antes),
    );
  }

  Future<ChatTurno> _cambiarDuracion(
    OrdenEvento o,
    Evento e,
    DateTime ahora,
  ) async {
    if (e.todoElDia) {
      return _turno(
        '«${e.titulo}» es de todo el día. Dime a qué hora empieza, por '
        'ejemplo «muévelo a las 3pm», y luego le cambio la duración.',
      );
    }
    final inicio = fechas.ahoraLima(e.iniciaEn);
    final fin = inicio.add(Duration(minutes: o.duracionMin!));
    final antes = _foto(e);
    final serie = e.esOcurrencia;
    await _eventos.actualizar(
      e.id,
      {'termina_en': fechas.limaAInstante(fin).toIso8601String()},
      alcance: serie ? AlcanceSerie.soloEsta : AlcanceSerie.todaSerie,
      fecha: serie ? e.iniciaEn : null,
    );
    return ChatTurno(
      respuesta: _conPunto(
        'Listo, «${e.titulo}» ahora dura ${_duracion(o.duracionMin!)}: '
        'de ${_hora(inicio)} a ${_hora(fin)}'
        '${serie ? ' (solo esa vez)' : ''}',
      ),
      toolsUsadas: const ['editar_evento'],
      tablasCambiadas: const ['eventos'],
      tarjetas: [_tarjeta(e, inicio: inicio, fin: fin)],
      deshacer: serie ? null : _deshacerEdicion(e, antes),
    );
  }

  ChatTurno _preguntarCancelar(Evento e, DateTime ahora) {
    final inicio = fechas.ahoraLima(e.iniciaEn);
    final cuando = _cuando(inicio, null, e.todoElDia, ahora);
    _espera = _EsperaConfirmar(e, ahora);
    if (e.esOcurrencia) {
      final p =
          '«${e.titulo}» se repite. ¿Cancelo solo la de $cuando o '
          'toda la serie?';
      return ChatTurno(
        respuesta: p,
        toolsUsadas: const [],
        tablasCambiadas: const [],
        opciones: BloqueOpciones(
          pregunta: p,
          opciones: const ['Solo esta vez', 'Toda la serie', 'No'],
          tipo: 'seleccion_unica',
        ),
      );
    }
    final p = '¿Cancelo «${e.titulo}» de $cuando?';
    return ChatTurno(
      respuesta: p,
      toolsUsadas: const [],
      tablasCambiadas: const [],
      tarjetas: [_tarjeta(e, inicio: inicio)],
      opciones: BloqueOpciones(
        pregunta: p,
        opciones: const ['Sí', 'No'],
        tipo: 'seleccion_unica',
      ),
    );
  }

  Future<ChatTurno> _cancelar(
    Evento e,
    DateTime ahora, {
    bool serie = false,
  }) async {
    final soloEsta = e.esOcurrencia && !serie;
    final id = e.serie?.id ?? e.id;
    await _eventos.borrar(
      id,
      alcance: soloEsta ? AlcanceSerie.soloEsta : AlcanceSerie.todaSerie,
      fecha: soloEsta ? e.iniciaEn : null,
    );
    _olvidar(id);
    final que = soloEsta
        ? '«${e.titulo}» de ${_cuando(fechas.ahoraLima(e.iniciaEn), null, e.todoElDia, ahora)}'
        : serie
        ? 'toda la serie de «${e.titulo}»'
        : '«${e.titulo}»';
    return ChatTurno(
      respuesta: 'Listo, cancelé $que.',
      toolsUsadas: const ['eliminar_evento'],
      tablasCambiadas: const ['eventos'],
      // Lo que fue a la papelera se recupera; una sola vez de una serie no.
      deshacer: soloEsta
          ? null
          : DeshacerAccion(
              ejecutar: () async {
                await _eventos.restaurar(id);
                return 'Listo, «${e.titulo}» volvió a tu agenda.';
              },
            ),
    );
  }

  // ── Ayudas ──────────────────────────────────────────────────────────────

  /// El evento más parecido a lo que se nombró (búsqueda difusa de SIN-IA),
  /// del día pedido si lo hay; uno por serie y primero los que vienen.
  Evento? _parecido(List<Evento> ocurrencias, OrdenEvento o, DateTime ahora) {
    final dia = o.ref.dia;
    final base = buscarEventos(
      ocurrencias,
      RefEvento(dia: dia, palabras: const ['']),
      ahora,
    );
    final hallados = buscarDifuso(
      base,
      o.ref.palabras.join(' '),
      (e) => e.titulo,
      umbral: o.explicito ? 0.6 : 0.85,
    );
    return hallados.isEmpty ? null : hallados.first;
  }

  /// Deja el evento en la memoria corta: "muévelo", "lo de mañana".
  void _recordar(Evento e, DateTime inicioPared, DateTime ahora) {
    final id = e.serie?.id ?? e.id;
    _ultimoId = id;
    _memoria?.recordar(
      Referente(
        tipo: 'evento',
        id: id,
        titulo: e.titulo,
        cuando: ahora,
        fecha: DateTime.utc(
          inicioPared.year,
          inicioPared.month,
          inicioPared.day,
        ),
      ),
    );
  }

  void _olvidar(String id) {
    if (_ultimoId == id) _ultimoId = null;
    _memoria?.olvidar('evento', id);
  }

  /// El evento de "muévelo": solo si lo último de lo que se habló es un
  /// evento (si fue una tarea, "muévelo" es de Tareas).
  String? _ultimoEvento(DateTime ahora) {
    final m = _memoria;
    if (m == null) return _ultimoId;
    final u = m.ultimo(ahora: ahora);
    return u?.tipo == 'evento' ? u!.id : null;
  }

  Map<String, dynamic> _foto(Evento e) => {
    'inicia_en': e.iniciaEn.toUtc().toIso8601String(),
    'termina_en': e.terminaEn?.toUtc().toIso8601String(),
    'todo_el_dia': e.todoElDia,
    'recordar_en': e.recordarEn?.toUtc().toIso8601String(),
  };

  DeshacerAccion _deshacerEdicion(Evento e, Map<String, dynamic> antes) =>
      DeshacerAccion(
        ejecutar: () async {
          await _eventos.actualizar(e.id, antes);
          return 'Listo, «${e.titulo}» quedó como estaba.';
        },
      );

  TarjetaEvento _tarjeta(
    Evento e, {
    required DateTime inicio,
    DateTime? fin,
    bool? todoElDia,
  }) => TarjetaEvento(
    id: e.serie?.id ?? e.id,
    titulo: e.titulo,
    inicio: inicio,
    fin: fin,
    todoElDia: todoElDia ?? e.todoElDia,
    lugar: e.ubicacion,
    enGoogle: e.estaSincronizado,
  );

  ChatTurno _turno(String respuesta) => ChatTurno(
    respuesta: respuesta,
    toolsUsadas: const [],
    tablasCambiadas: const [],
  );
}

/// Una ocurrencia por cada vez que pasa cada evento entre ayer y
/// [ComandosAgenda.ventanaBusqueda] (las series se expanden). Pura; trabaja
/// en hora de Lima sin depender de la zona del teléfono.
List<Evento> ocurrenciasPara(List<Evento> todos, DateTime ahora) {
  final desde = DateTime.utc(ahora.year, ahora.month, ahora.day - 1);
  final hasta = desde.add(ComandosAgenda.ventanaBusqueda);
  final desdeI = fechas.limaAInstante(desde);
  final hastaI = fechas.limaAInstante(hasta);
  final out = <Evento>[];
  for (final e in todos) {
    if (e.eliminadoEn != null) continue;
    final regla = e.regla;
    if (regla == null) {
      final fin = e.terminaEn ?? e.iniciaEn;
      if (!fin.isBefore(desdeI) && e.iniciaEn.isBefore(hastaI)) out.add(e);
      continue;
    }
    for (final occ in ocurrenciasEntre(
      regla: regla,
      inicioSerie: fechas.ahoraLima(e.iniciaEn),
      desde: desde,
      hasta: hasta,
    )) {
      out.add(e.copyConInicio(fechas.limaAInstante(occ)));
    }
  }
  return out;
}

// ── Frases ────────────────────────────────────────────────────────────────

/// El punto final, salvo que ya termine en uno ("4 p. m.").
String _punto(String s) => s.endsWith('.') ? '' : '.';

String _conPunto(String s) => '$s${_punto(s)}';

String _hora(DateTime p) {
  final h12 = p.hour % 12 == 0 ? 12 : p.hour % 12;
  final mm = p.minute == 0 ? '' : ':${p.minute.toString().padLeft(2, '0')}';
  return '$h12$mm ${p.hour < 12 ? 'a. m.' : 'p. m.'}';
}

String _dia(DateTime p, DateTime ahora) => fraseFecha(
  DateTime.utc(p.year, p.month, p.day, 12),
  ahora,
).replaceFirst(RegExp(r'\s+a\s+las?\s+.*$'), '');

/// "mañana a las 4 p. m.", "el viernes 18 de diciembre de 3 p. m. a 5 p. m.",
/// "el sábado 19 de diciembre, todo el día".
String _cuando(DateTime ini, DateTime? fin, bool todoElDia, DateTime ahora) {
  if (todoElDia) return '${_dia(ini, ahora)}, todo el día';
  final mismoDia =
      fin != null &&
      fin.year == ini.year &&
      fin.month == ini.month &&
      fin.day == ini.day;
  if (fin != null && mismoDia && fin.difference(ini).inMinutes != 60) {
    return '${_dia(ini, ahora)} de ${_hora(ini)} a ${_hora(fin)}';
  }
  return fraseFecha(ini, ahora);
}

/// "cada lunes a las 7 a. m.", "de lunes a viernes de 9 a. m. a 11 a. m.".
String _fraseSerie(String repeticion, DateTime inicio, OrdenAgendar o) {
  final hora = o.todoElDia
      ? 'todo el día'
      : o.fin != null && o.fin!.difference(inicio).inMinutes != 60
      ? 'de ${_hora(inicio)} a ${_hora(o.fin!)}'
      : inicio.hour % 12 == 1
      ? 'a la ${_hora(inicio)}'
      : 'a las ${_hora(inicio)}';
  return '$repeticion $hora';
}

/// "vie 18": para el chip de otro día.
String _diaCorto(DateTime p) =>
    '${const ['lun', 'mar', 'mié', 'jue', 'vie', 'sáb', 'dom'][p.weekday - 1]} ${p.day}';

String _duracion(int min) {
  if (min % 60 == 0) {
    final h = min ~/ 60;
    return h == 1 ? '1 hora' : '$h horas';
  }
  if (min > 60) {
    final h = min ~/ 60;
    final m = min % 60;
    if (m == 30) return h == 1 ? 'hora y media' : '$h horas y media';
    return '$h h $m min';
  }
  return '$min minutos';
}

// ── Lo que se espera del siguiente turno ──────────────────────────────────

sealed class _Espera {
  const _Espera(this.creada);
  final DateTime creada;
}

class _EsperaConfirmar extends _Espera {
  const _EsperaConfirmar(this.evento, DateTime creada) : super(creada);
  final Evento evento;
}

class _EsperaEleccion extends _Espera {
  const _EsperaEleccion(this.orden, this.opciones, this.etiquetas, DateTime c)
    : super(c);
  final OrdenEvento orden;
  final List<Evento> opciones;
  final List<String> etiquetas;
}

class _EsperaParecido extends _Espera {
  const _EsperaParecido(this.orden, this.evento, DateTime creada)
    : super(creada);
  final OrdenEvento orden;
  final Evento evento;
}

class _EsperaCuando extends _Espera {
  const _EsperaCuando(this.titulo, DateTime creada) : super(creada);
  final String titulo;
}

class _Respuesta {
  const _Respuesta.no()
    : no = true,
      serie = false,
      elegido = null,
      agenda = null;
  const _Respuesta.si({this.serie = false})
    : no = false,
      elegido = null,
      agenda = null;
  const _Respuesta.elige(Evento this.elegido)
    : no = false,
      serie = false,
      agenda = null;
  const _Respuesta.agenda(OrdenAgendar this.agenda)
    : no = false,
      serie = false,
      elegido = null;

  final bool no;
  final bool serie;
  final Evento? elegido;
  final OrdenAgendar? agenda;
}
