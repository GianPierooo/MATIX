part of 'matix_chat_local.dart';

/// Pipeline del asistente sin IA (docs/Asistente_Sin_IA.md, fase 2) dentro del
/// chat local: pedidos compuestos, empates entre áreas, referencias
/// ("muévelo", "bórralo", "lo de mañana", "el de Juan"), búsqueda difusa,
/// confirmación de lo consecuente y Deshacer de lo seguro.
extension _Asistente on MatixChatLocal {
  // ── Compuestos y empates ─────────────────────────────────────────────────

  /// Entiende la frase entera o, si es un pedido compuesto y cada parte se
  /// entiende sola, cada parte en orden.
  Future<ChatTurno?> _entenderTodo(String m, DateTime ahora) async {
    final partes = separarCompuesto(m);
    if (partes.length > 1 &&
        partes.every((p) => registro.mejor(p, ahora) != null)) {
      return _varios(partes, ahora);
    }
    return _uno(m, ahora);
  }

  Future<ChatTurno?> _uno(String m, DateTime ahora) async {
    final e = registro.empate(m, ahora);
    if (e != null) {
      // Si ya eligió antes para esta frase, no se le vuelve a preguntar.
      final elegido = await _aliasSeguro(TipoAlias.empate, m);
      final (a, b) = e;
      for (final c in [a, b]) {
        if (c.comando.nombre == elegido) {
          final t = await registro.ejecutar(c, m, ahora, memoria: memoria);
          if (t != null) return t;
        }
      }
      return _preguntarEmpate(m, e);
    }
    return registro.despachar(m, ahora, memoria: memoria);
  }

  ChatTurno _preguntarEmpate(String m, (Candidato, Candidato) e) {
    final (a, b) = e;
    _espera = _EsperaEmpate(m, [a, b]);
    final opciones = [a.comando.descripcion, b.comando.descripcion];
    return _turno(
      'Lo puedo entender de dos formas. ¿Cuál quieres?',
      opciones: BloqueOpciones(
        pregunta: '¿Cuál quieres?',
        opciones: opciones,
        tipo: 'seleccion_unica',
      ),
    );
  }

  Future<ChatTurno?> _resolverEmpate(
    _EsperaEmpate e,
    String respuesta,
    DateTime ahora,
  ) async {
    final r = ruta.normRuta(respuesta).trim();
    final n = int.tryParse(r);
    Candidato? elegido;
    if (n != null && n >= 1 && n <= e.opciones.length) {
      elegido = e.opciones[n - 1];
    } else {
      for (final c in e.opciones) {
        if (ruta.normRuta(c.comando.descripcion) == r) elegido = c;
      }
    }
    if (elegido == null) return null;
    _aprender(TipoAlias.empate, e.mensaje, elegido.comando.nombre);
    return registro.ejecutar(elegido, e.mensaje, ahora, memoria: memoria);
  }

  /// Ejecuta cada parte en orden y junta las respuestas. Si una parte deja
  /// una pregunta abierta, se para ahí y avisa qué falta.
  Future<ChatTurno> _varios(List<String> partes, DateTime ahora) async {
    final turnos = <ChatTurno>[];
    for (var i = 0; i < partes.length; i++) {
      final t =
          await _uno(partes[i], ahora) ??
          _turno('Lo de «${partes[i]}» no lo entendí.');
      turnos.add(t);
      if (t.opciones != null && i < partes.length - 1) {
        final resto = partes.sublist(i + 1).join(' y ');
        turnos.add(_turno('Cuando me respondas, dime de nuevo: «$resto».'));
        break;
      }
    }
    return _unir(turnos);
  }

  ChatTurno _unir(List<ChatTurno> ts) {
    if (ts.length == 1) return ts.single;
    final deshaceres = [
      for (final t in ts)
        if (t.deshacer != null) t.deshacer!,
    ];
    GuardadoChat? guardado;
    BloqueOpciones? opciones;
    String? navegacion;
    for (final t in ts) {
      navegacion = t.navegacion ?? navegacion;
      guardado = t.guardado ?? guardado;
      opciones = t.opciones ?? opciones;
    }
    return ChatTurno(
      respuesta: ts.map((t) => t.respuesta.trim()).join(' '),
      enPantalla: !ts.last.conTarjeta
          ? null
          : ts.map((t) => (t.enPantalla ?? t.respuesta).trim()).join(' '),
      toolsUsadas: [for (final t in ts) ...t.toolsUsadas],
      tablasCambiadas: {for (final t in ts) ...t.tablasCambiadas}.toList(),
      opciones: opciones,
      guardado: guardado,
      navegacion: navegacion,
      tarjetas: [for (final t in ts) ...t.tarjetas],
      correcciones: [for (final t in ts) ...t.correcciones],
      deshacer: deshaceres.isEmpty
          ? null
          : deshaceres.length == 1
          ? deshaceres.single
          : _deshacerTodo(deshaceres),
    );
  }

  /// Deshace todo junto o cada cosa por su lado, sin repetir ninguna.
  DeshacerAccion _deshacerTodo(List<DeshacerAccion> ds) {
    final hechos = <int>{};
    Future<String> uno(int i) async {
      if (hechos.contains(i)) return '';
      final r = await ds[i].ejecutar();
      hechos.add(i);
      return r;
    }

    return DeshacerAccion(
      etiqueta: 'Deshacer todo',
      partes: [
        for (final (i, d) in ds.indexed)
          DeshacerAccion(etiqueta: d.etiqueta, ejecutar: () => uno(i)),
      ],
      ejecutar: () async {
        final frases = <String>[];
        for (var i = ds.length - 1; i >= 0; i--) {
          frases.add(await uno(i));
        }
        return frases.where((f) => f.isNotEmpty).join(' ');
      },
    );
  }

  // ── Referencias: "muévelo", "bórralo", "lo de mañana" ───────────────────

  static final _rePronombre = <AccionTarea, RegExp>{
    AccionTarea.mover: RegExp(
      r'^(?:muevelo|muevela|pasalo|pasala|cambialo|cambiala|reprogramalo|'
      r'reprogramala|posponlo|posponla)\b\s*(.*)$',
    ),
    AccionTarea.borrar: RegExp(
      r'^(?:borralo|borrala|eliminalo|eliminala|quitalo|quitala|cancelalo|'
      r'cancelala|sacalo|sacala)$',
    ),
    AccionTarea.completar: RegExp(
      r'^(?:completalo|completala|ya\s+lo\s+hice|ya\s+la\s+hice|'
      r'marcalo(?:\s+como\s+hecho)?|marcala(?:\s+como\s+hecha)?|'
      r'tachalo|tachala)$',
    ),
    AccionTarea.reabrir: RegExp(
      r'^(?:reabrelo|reabrela|desmarcalo|desmarcala)$',
    ),
  };

  static final _reLoDe = RegExp(
    r'^(completa|marca|termina|tacha|ya\s+hice|borra|elimina|cancela|quita|'
    r'saca|reabre)\s+(?:todo\s+)?(?:lo|la|el|los|las)\s+de(?:l)?\s+(.+)$',
  );

  static String _limpia(String m) =>
      fechas.recortar(ruta.normRuta(m), ' .!?¡¿"\'');

  static AccionTarea _accionDeVerbo(String v) => switch (v.split(' ').last) {
    'completa' ||
    'marca' ||
    'termina' ||
    'tacha' ||
    'hice' => AccionTarea.completar,
    'reabre' => AccionTarea.reabrir,
    _ => AccionTarea.borrar,
  };

  List<ComandoMatix> _comandosReferencia() => [
    ComandoMatix(
      nombre: 'tarea_por_referencia',
      dominio: 'tareas',
      descripcion:
          'Actúa sobre la última tarea nombrada («muévelo», '
          '«bórralo», «complétalo»).',
      riesgo: Riesgo.consecuente,
      reconocer: (m, a) {
        final n = _limpia(m);
        // Solo si de lo último que se habló es una tarea (si fue un evento,
        // lo toma la agenda).
        final ultimo = memoria.ultimo(ahora: a);
        if (ultimo != null && ultimo.tipo != 'tarea') return null;
        for (final e in _rePronombre.entries) {
          final x = e.value.firstMatch(n);
          if (x == null) continue;
          return Reconocimiento(
            'tarea_por_referencia',
            entidades: {'accion': e.key.name},
            dato: (e.key, x.groupCount >= 1 ? (x.group(1) ?? '') : ''),
          );
        }
        return null;
      },
      handler: (r, c) {
        final (accion, resto) = r.dato! as (AccionTarea, String);
        return _porPronombre(accion, resto, c.ahora);
      },
      verbos: const ['muevelo', 'borralo', 'completalo', 'reabrelo'],
      entidades: const ['referencia', 'fecha'],
      tablas: const ['tareas'],
      ejemplos: const [],
      prioridad: MatixChatLocal.prioridadReferencias,
    ),
    ComandoMatix(
      nombre: 'tareas_de',
      dominio: 'tareas',
      descripcion: 'Actúa sobre «lo de mañana» o «lo de Juan».',
      riesgo: Riesgo.consecuente,
      reconocer: (m, a) {
        final x = _reLoDe.firstMatch(_limpia(m));
        if (x == null) return null;
        final accion = _accionDeVerbo(x.group(1)!);
        return Reconocimiento(
          'tareas_de',
          entidades: {'accion': accion.name, 'filtro': x.group(2)},
          dato: (accion, x.group(2)!),
        );
      },
      handler: (r, c) {
        final (accion, filtro) = r.dato! as (AccionTarea, String);
        return _loDe(accion, filtro, c.ahora);
      },
      verbos: const ['completa', 'borra', 'cancela'],
      entidades: const ['fecha', 'persona'],
      tablas: const ['tareas'],
      ejemplos: const ['cancela lo de mañana', 'completa lo de Juan'],
      prioridad: MatixChatLocal.prioridadReferencias,
    ),
  ];

  Future<Iterable<Tarea>> _universo(AccionTarea accion) async =>
      accion == AccionTarea.restaurar
      ? await _tareas.listarPapelera()
      : (await _tareas.listar()).where(
          (t) => switch (accion) {
            AccionTarea.completar || AccionTarea.mover => !t.completada,
            AccionTarea.reabrir => t.completada,
            _ => true,
          },
        );

  Future<ChatTurno> _porPronombre(
    AccionTarea accion,
    String resto,
    DateTime ahora,
  ) async {
    final ref = memoria.ultimo(tipo: 'tarea', ahora: ahora);
    if (ref == null) {
      return _turno(
        '¿Cuál tarea? Dímela por su título, por ejemplo «completa la tarea '
        'pagar la luz».',
      );
    }
    final t = (await _universo(accion)).where((x) => x.id == ref.id);
    if (t.isEmpty) {
      return _turno('Ya no encuentro «${ref.titulo}» para eso.');
    }
    final tarea = t.first;
    if (accion != AccionTarea.mover) {
      final o = OrdenTarea(accion, tarea.titulo);
      return accion == AccionTarea.borrar
          ? _confirmar(o, tarea)
          : _aplicar(o, tarea, ahora);
    }
    final frase = 'mueve la tarea ${tarea.titulo} $resto'.trim();
    final o = detectarOrdenTarea(frase, ahora);
    if (o != null && o.nuevaFecha != null && !o.fechaAmbigua) {
      return _aplicar(
        OrdenTarea(accion, tarea.titulo, nuevaFecha: o.nuevaFecha),
        tarea,
        ahora,
      );
    }
    // "muévelo a las 5", "pásalo al finde": fecha ampliada + chip.
    final l = interpretarFecha(resto, ahora);
    if (l != null) {
      final hecho = await _aplicar(
        OrdenTarea(accion, tarea.titulo, nuevaFecha: l.inicio),
        tarea,
        ahora,
      );
      return _conLectura(hecho, l, ahora);
    }
    final mer = MatixChatLocal._meridianoAmbiguo(frase, ahora);
    if (mer != null) return _preguntarMeridiano(mer);
    return _turno(
      '¿Para cuándo muevo «${tarea.titulo}»? Dímelo con día y hora clara, '
      'por ejemplo «para el viernes a las 4pm».',
    );
  }

  /// El día de "lo de hoy / mañana / del viernes", o null si no es un día.
  DateTime? _diaDe(String filtro, DateTime ahora) {
    final f = filtro.trim();
    if (f == 'hoy') return DateTime.utc(ahora.year, ahora.month, ahora.day);
    final r = fechas.parsear(f, ahora);
    if (r == null || r.textoLimpio.trim().isNotEmpty) return null;
    return DateTime.utc(r.fecha.year, r.fecha.month, r.fecha.day);
  }

  Future<ChatTurno> _loDe(
    AccionTarea accion,
    String filtro,
    DateTime ahora,
  ) async {
    final universo = (await _universo(accion)).toList();
    final dia = _diaDe(filtro, ahora);
    List<Tarea> cands;
    if (dia != null) {
      cands = universo.where((t) {
        final v = t.venceEn;
        if (v == null) return false;
        final l = fechas.ahoraLima(v);
        return l.year == dia.year && l.month == dia.month && l.day == dia.day;
      }).toList();
      memoria.recordarDia(dia);
    } else {
      cands = buscarTareas(universo, filtro);
      if (cands.isEmpty) {
        cands = buscarDifuso(universo, filtro, (t) => t.titulo);
      }
    }
    if (cands.isEmpty) {
      return _turno('No encontré tareas de «$filtro».');
    }
    if (cands.length > 1) {
      final opciones = cands.take(5).toList();
      _espera = _EsperaEleccion(OrdenTarea(accion, filtro), opciones);
      return _turno(
        'Hay ${cands.length} de «$filtro». ¿Cuál?',
        opciones: BloqueOpciones(
          pregunta: '¿Cuál?',
          opciones: [for (final t in opciones) t.titulo],
          tipo: 'seleccion_unica',
        ),
      );
    }
    final o = OrdenTarea(accion, cands.single.titulo);
    return accion == AccionTarea.borrar
        ? _confirmar(o, cands.single)
        : _aplicar(o, cands.single, ahora);
  }

  // ── Confirmar lo consecuente ─────────────────────────────────────────────

  /// Pide un toque antes de algo consecuente (borrar) o cuando la tarea se
  /// encontró por parecido ([porParecido]).
  ChatTurno _confirmar(OrdenTarea o, Tarea t, {String? porParecido}) {
    _espera = _EsperaConfirmar(o, t, porParecido: porParecido);
    final pregunta = o.accion == AccionTarea.borrar
        ? '¿Mando «${t.titulo}» a la papelera?'
        : '¿Te refieres a «${t.titulo}»?';
    final intro = porParecido == null
        ? ''
        : 'No encontré «$porParecido» tal cual. ';
    return _turno(
      '$intro$pregunta',
      opciones: BloqueOpciones(
        pregunta: pregunta,
        opciones: const ['Sí', 'No'],
        tipo: 'seleccion_unica',
      ),
    );
  }

  Future<ChatTurno?> _resolverConfirmar(
    _EsperaConfirmar e,
    String respuesta,
    DateTime ahora,
  ) async {
    final r = _limpia(respuesta);
    if (RegExp(
      r'^(?:si|sip|sii+|dale|ok|okey|ya|claro|correcto|eso|esa|ese|confirmo|'
      r'hazlo|si,?\s.*|1)$',
    ).hasMatch(r)) {
      // "Sí" a «¿Te refieres a X?»: la próxima vez ya no pregunta.
      final dicho = e.porParecido;
      if (dicho != null) _aprender(TipoAlias.termino, dicho, e.tarea.titulo);
      return _aplicar(e.orden, e.tarea, ahora);
    }
    if (RegExp(
      r'^(?:no|nop|nada|mejor\s+no|deja|dejalo|cancela|2)\b',
    ).hasMatch(r)) {
      return _turno('Listo, no toco nada.');
    }
    return null;
  }

  // ── Aprender de las correcciones (fase 6) ────────────────────────────────

  /// Lo aprendido para ([tipo], [clave]); null sin repo o si la copia local
  /// falla (aprender nunca deja mudo al chat).
  Future<String?> _aliasSeguro(TipoAlias tipo, String clave) async {
    final repo = _aprendizaje;
    if (repo == null) return null;
    try {
      return await repo.alias(tipo, clave);
    } catch (_) {
      return null;
    }
  }

  /// Guarda sin esperar (offline-first: si no hay red, queda en cola).
  void _aprender(TipoAlias tipo, String clave, String valor) {
    _aprendizaje?.aprender(tipo, clave, valor).catchError((_) {});
  }

  /// Eligió [hora] para una hora dicha sin a. m./p. m.
  void _aprenderHora(DateTime hora) => _aprender(
    TipoAlias.hora,
    claveHora(hora.hour),
    hora.hour < 12 ? 'am' : 'pm',
  );

  /// Si para esa hora ya eligió la otra lectura antes ("a las 5" es de la
  /// mañana para él), se usa esa y el chip ofrece la de siempre.
  Future<LecturaFecha> _segunLoAprendido(LecturaFecha l) async {
    final alt = l.alternativa;
    if (!l.horaSupuesta || alt == null) return l;
    final pref = await _aliasSeguro(TipoAlias.hora, claveHora(l.inicio.hour));
    final altEs = alt.hour < 12 ? 'am' : 'pm';
    return pref == altEs ? l.conLaOtra() : l;
  }

  // ── Fechas ampliadas (fase 3) ────────────────────────────────────────────

  /// «recuérdame X a las 5», «X el finde», «X cada lunes», «X en 2 horas»:
  /// lo que el parser estricto no toma. Va antes de `crear_tarea` (101) pero
  /// solo reclama lo que trae algo ampliado.
  List<ComandoMatix> _comandosFechas() => [
    ComandoMatix(
      nombre: 'crear_tarea_fecha_ampliada',
      dominio: 'tareas',
      descripcion:
          'Crea una tarea con hora sin a. m./p. m., «en 2 horas», «el '
          'finde», rangos o repetición.',
      riesgo: Riesgo.segura,
      reconocer: (m, a) {
        final contenido = ruta.contenidoCrearTarea(m);
        if (contenido == null) return null;
        final l = interpretarFecha(contenido, a);
        // Sin título ("crea una tarea para mañana a las 7") no se adivina.
        if (l == null || l.textoLimpio.isEmpty) return null;
        if (!l.esAmpliada && fechas.parsear(contenido, a) != null) return null;
        final titulo = ruta.tituloDeTarea(l.textoLimpio);
        if (titulo.isEmpty) return null;
        return Reconocimiento(
          'crear_tarea_fecha_ampliada',
          entidades: {'titulo': titulo, 'fecha': fechas.isoPared(l.inicio)},
          dato: (titulo, l),
        );
      },
      handler: (r, c) async {
        final (titulo, dicha) = r.dato! as (String, LecturaFecha);
        final l = await _segunLoAprendido(dicha);
        final hecho = await _crearTarea(
          titulo,
          fechas.isoLima(l.inicio),
          c.ahora,
          repeticion: _repeticionDe(l.recurrencia),
          repeticionDia: l.recurrencia?.diaMes,
        );
        return _conLectura(hecho, l, c.ahora);
      },
      verbos: const ['recuerdame', 'crea', 'agrega', 'pon'],
      sustantivos: const ['tarea', 'recordatorio'],
      entidades: const ['titulo', 'fecha'],
      tablas: const ['tareas'],
      ejemplos: const [
        'recuérdame sacar la basura en 2 horas',
        'crea tarea lavar el carro el finde',
      ],
      prioridad: MatixChatLocal.prioridadFechasAmpliadas,
    ),
  ];

  /// La repetición de tareas es simple (una vez al día, a la semana o al
  /// mes, contando desde la fecha). Lo que no entra ahí devuelve null.
  static Repeticion? _repeticionDe(RecurrenciaLeida? r) {
    if (r == null || r.intervalo != 1) return null;
    return switch (r.frecuencia) {
      FrecuenciaLeida.diaria => Repeticion.diaria,
      FrecuenciaLeida.semanal =>
        r.diasSemana.length <= 1 ? Repeticion.semanal : null,
      FrecuenciaLeida.mensual => Repeticion.mensual,
    };
  }

  /// Agrega al turno el chip con la otra lectura y dice cómo quedó la
  /// repetición (o, si la tarea no puede repetirse así, lo dice claro).
  ChatTurno _conLectura(ChatTurno hecho, LecturaFecha l, DateTime ahora) {
    final movio =
        hecho.toolsUsadas.contains('crear_tarea') ||
        hecho.toolsUsadas.contains('editar_tarea');
    if (!movio) return hecho;
    var respuesta = hecho.respuesta;
    final rec = l.recurrencia;
    if (rec != null && hecho.toolsUsadas.contains('crear_tarea')) {
      respuesta = _repeticionDe(rec) != null
          ? '$respuesta Se repite ${rec.describir()}.'
          : '$respuesta Ojo: una tarea solo se repite una vez al día, a la '
                'semana o al mes, así que anoté la primera '
                '(${rec.describir()}). Si quieres todas, agéndalo como '
                'evento.';
    }
    final alt = l.alternativa;
    final mensajeAlt = alt == null
        ? null
        : 'muévelo para el ${alt.day} de ${_mes[alt.month - 1]} '
              'a las ${_horaDicha(alt)}';
    // "de la mañana" / "p. m." justo después corrige sin tocar el chip.
    if (alt != null && mensajeAlt != null && l.horaSupuesta) {
      _espera = _EsperaHora(mensajeAlt, alt, l.inicio);
    }
    final chips = <ChipCorreccion>[
      ...hecho.correcciones,
      if (alt != null && mensajeAlt != null)
        ChipCorreccion(
          etiqueta: _mismoDia(alt, l.inicio)
              ? horaCorta(alt)
              : fraseFecha(alt, ahora),
          mensaje: mensajeAlt,
        ),
    ];
    return ChatTurno(
      respuesta: respuesta,
      toolsUsadas: hecho.toolsUsadas,
      tablasCambiadas: hecho.tablasCambiadas,
      opciones: hecho.opciones,
      guardado: hecho.guardado,
      tarjetas: hecho.tarjetas,
      correcciones: chips,
      deshacer: hecho.deshacer,
      noEntendido: hecho.noEntendido,
    );
  }

  static bool _mismoDia(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  /// "5am", "8:30pm", "12pm": lo que el parser estricto entiende sin dudar.
  static String _horaDicha(DateTime d) {
    final h12 = d.hour % 12 == 0 ? 12 : d.hour % 12;
    final mm = d.minute == 0 ? '' : ':${d.minute.toString().padLeft(2, '0')}';
    return '$h12$mm${d.hour < 12 ? 'am' : 'pm'}';
  }

  static const List<String> _mes = [
    'enero',
    'febrero',
    'marzo',
    'abril',
    'mayo',
    'junio',
    'julio',
    'agosto',
    'septiembre',
    'octubre',
    'noviembre',
    'diciembre',
  ];
}

class _EsperaEmpate extends _Espera {
  const _EsperaEmpate(this.mensaje, this.opciones);
  final String mensaje;
  final List<Candidato> opciones;
}

class _EsperaConfirmar extends _Espera {
  const _EsperaConfirmar(this.orden, this.tarea, {this.porParecido});
  final OrdenTarea orden;
  final Tarea tarea;

  /// Cómo la nombró, si se encontró por parecido (se aprende con el "sí").
  final String? porParecido;
}

/// Recién creada o movida con hora supuesta: "de la mañana", "p. m." o "no,
/// en la tarde" eligen la otra lectura.
class _EsperaHora extends _Espera {
  const _EsperaHora(this.mensajeAlt, this.alternativa, this.elegida);
  final String mensajeAlt;
  final DateTime alternativa;
  final DateTime elegida;
}

// ── "Ya compré el pan" ─────────────────────────────────────────────────────

/// Verbo en pasado ("compré", "llamé") → raíz con la que empieza el título de
/// la tarea ("compr" de "comprar"). Solo los de tareas de todos los días.
const Map<String, String> _raicesPasado = {
  'compre': 'compr',
  'llame': 'llam',
  'pague': 'pag',
  'termine': 'termin',
  'mande': 'mand',
  'envie': 'envi',
  'hice': 'hac',
  'lave': 'lav',
  'limpie': 'limpi',
  'saque': 'sac',
  'recogi': 'recog',
  'entregue': 'entreg',
  'estudie': 'estudi',
  'lei': 'le',
  'revise': 'revis',
  'arregle': 'arregl',
  'reserve': 'reserv',
  'renove': 'renov',
};

final RegExp _reYaHice = RegExp(r'^ya\s+([a-zñ]+)\s+(.+)$');

extension _YaHice on MatixChatLocal {
  ComandoMatix _comandoYaHice() => ComandoMatix(
    nombre: 'tarea_dicha_hecha',
    dominio: 'tareas',
    descripcion:
        'Completa la tarea cuando se cuenta hecha («ya compré el pan»); '
        'si no hay una que calce, lo deja para Plata.',
    riesgo: Riesgo.segura,
    reconocer: (m, a) {
      final n = ruta.normRuta(m).replaceAll(RegExp(r'[¿?¡!.,]'), ' ').trim();
      // Con monto es un gasto ("ya pagué 120 de luz").
      if (RegExp(r'\d').hasMatch(n)) return null;
      final x = _reYaHice.firstMatch(n.replaceAll(RegExp(r'\s+'), ' '));
      final raiz = x == null ? null : _raicesPasado[x.group(1)];
      if (raiz == null) return null;
      return Reconocimiento(
        'tarea_dicha_hecha',
        entidades: {'tarea': x!.group(2)},
        dato: (raiz, x.group(2)!),
      );
    },
    handler: (r, c) async {
      final (raiz, resto) = r.dato! as (String, String);
      final pendientes = (await _tareas.listar()).where((t) => !t.completada);
      final cands = buscarTareas(
        pendientes,
        resto,
      ).where((t) => ruta.normRuta(t.titulo).startsWith(raiz)).toList();
      if (cands.length != 1) return null;
      final o = OrdenTarea(AccionTarea.completar, cands.single.titulo);
      return _aplicar(o, cands.single, c.ahora);
    },
    verbos: const ['ya'],
    entidades: const ['tarea'],
    tablas: const ['tareas'],
    ejemplos: const ['ya compré el pan', 'ya llamé al dentista'],
    prioridad: MatixChatLocal.prioridadYaHice,
  );
}
