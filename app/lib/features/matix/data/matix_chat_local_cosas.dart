part of 'matix_chat_local.dart';

final _preguntaDeVerdad = RegExp(
  r'[?¿]|(?<![a-z])(?:cuanto|cuanta|cuantos|cuantas|cual|cuando|dime|muestrame|como\s+voy|que\s+(?:tengo|hay|toca|me\s+falta))(?![a-z])',
);

/// El motor que separa por significado (`asistente/entender`) dentro del chat:
/// "gasté 25 en taxi, reunión el viernes 4pm y comprar pan" son tres cosas y
/// las tres se guardan. Lo que no queda claro se dice y se ofrece como tarea;
/// nada se pierde en silencio.
extension _Cosas on MatixChatLocal {
  /// Comandos del registro que crean lo mismo que cada tipo de cosa. Si el
  /// que ganaría es otro, se equivocó de cosa.
  static const _crean = <TipoCosa, Set<String>>{
    TipoCosa.tarea: {'crear_tarea', 'crear_tarea_fecha_ampliada'},
    TipoCosa.evento: {'agendar_evento'},
    TipoCosa.gasto: {'plata_registrar'},
    TipoCosa.ingreso: {'plata_registrar'},
    TipoCosa.transferencia: {'plata_registrar'},
    TipoCosa.deuda: {'plata_deuda'},
    TipoCosa.comida: {'comida_registrar'},
    TipoCosa.agua: {'comida_agua'},
    TipoCosa.peso: {'comida_peso'},
    TipoCosa.apunte: {'crear_apunte'},
  };

  static bool _conversa(Cosa c) =>
      c.tipo == TipoCosa.pregunta ||
      c.tipo == TipoCosa.orden ||
      c.tipo == TipoCosa.charla;

  static const _enReloj = 'Reloj';
  static const _alarmaSigue =
      'Esa alarma ya está en el Reloj del teléfono y desde aquí no la puedo quitar: apágala ahí.';

  static final _reCorrige = RegExp(
    r'^(?:(?:no|ay|uy|perdon|espera|digo|miento|me\s+equivoque)[,\s]+)*(?:mejor|digo|perdon|era|eran|fue|fueron|en\s+realidad|que\s+sea|ponl[oa]|cambial[oa]|no)(?![a-z])',
  );

  /// "no a las 7", "no 40", "eran tres": solo un dato, nada nuevo.
  static final _soloUnDato = RegExp(
    r'^no,?\s+(?:(?:mejor|eran?|fue|fueron|son)\s+)?(?:a\s+las?\s+)?[\w:.]+(?:\s+(?:minutos|horas|vasos|soles|kilos|[ap]m|de\s+la\s+(?:manana|tarde|noche)))?$',
  );

  void _recordarUltima(String frase, ChatTurno t, DateTime ahora) {
    _ultima = null;
    if (_guardador != null &&
        t.deshacer == null &&
        t.toolsUsadas.length == 1 &&
        t.toolsUsadas.single == 'poner_alarma') {
      // La alarma ya está en el Reloj: se puede poner otra, no quitar esa.
      final cs = entender(frase, ahora);
      if (cs.length == 1 && cs.single.tipo == TipoCosa.alarma) {
        _ultima = (
          frase: frase,
          cosa: cs.single,
          deshacer: DeshacerAccion(etiqueta: _enReloj, ejecutar: () async => _alarmaSigue),
          cuando: ahora,
        );
      }
      return;
    }
    if (_guardador == null || t.deshacer == null) return;
    _deshacible = (
      deshacer: t.deshacer!,
      tablas: t.tablasCambiadas,
      cuando: ahora,
    );
    final cs = entender(frase, ahora);
    if (cs.length != 1 || _conversa(cs.single)) return;
    _ultima = (
      frase: frase,
      cosa: cs.single,
      deshacer: t.deshacer!,
      cuando: ahora,
    );
  }

  /// "no, mejor a las 6" justo después de guardar: cambia lo recién guardado
  /// en vez de crear otra cosa. Usa la misma regla que cuando se corrige en
  /// la misma frase; si con eso no cambia nada, no era una corrección.
  Future<ChatTurno?> _corregirUltima(String mensaje, DateTime ahora) async {
    final u = _ultima, g = _guardador;
    if (u == null ||
        g == null ||
        ahora.difference(u.cuando).inMinutes.abs() > 10)
      return null;
    final n = fechas.normFecha(mensaje).trim();
    final m = _reCorrige.firstMatch(n);
    if (m == null || n.length != mensaje.trim().length) return null;
    final resto = mensaje
        .trim()
        .substring(m.end)
        .replaceFirst(RegExp(r'^[,\s]+'), '');
    if (resto.isEmpty ||
        !RegExp(r'\d').hasMatch(prepararDicho(resto, ahora)) &&
            fechas.normFecha(resto).split(' ').length > 5)
      return null;
    // "no, a las 7" tras "dormí de 11 a 6": la hora a la que despertó.
    final horaSola = RegExp(
      r'^(?:me\s+(?:desperte|levante|pare)\s+)?a\s+las?\s+(\d{1,2}(?::\d\d)?)$',
    ).firstMatch(fechas.normFecha(prepararDicho(resto, ahora)).trim());
    final horas = u.cosa.tipo != TipoCosa.sueno || horaSola == null
        ? const <RegExpMatch>[]
        : RegExp(r'\d{1,2}(?::\d\d)?').allMatches(u.frase).toList();
    // "no, de 1 a 7": el rango entero.
    final rango = u.cosa.tipo == TipoCosa.sueno &&
        RegExp(r'^(?:fue\s+)?(?:de|desde)\s+(?:las?\s+)?\d.*\s(?:a|hasta)\s+(?:las?\s+)?\d')
            .hasMatch(fechas.normFecha(prepararDicho(horasDeSueno(resto, siempre: true), ahora)));
    // "no, fue ayer" donde no dijo el día.
    final soloDia = RegExp(r'^(?:fue\s+)?(?:el\s+)?(?:ayer|anteayer|antier|anoche|hoy|lunes|martes|miercoles|jueves|viernes|sabado|domingo)(?:\s+pasado)?$')
            .hasMatch(fechas.normFecha(resto).trim()) &&
        u.cosa.monto != null &&
        !tiemposDe(fechas.normFecha(u.frase)).any((t) => t.dia);
    // "un vaso de agua", "eran dos": cambia cuántos.
    final cuantos = u.cosa.tipo != TipoCosa.agua
        ? null
        : RegExp(r'^(?:eran?\s+|fueron\s+)?(\d{1,2})(?:\s+vasos?)?$')
              .firstMatch(fechas.normFecha(prepararDicho(resto, ahora)).trim())?[1];
    final frase = cuantos != null
        ? prepararDicho(u.frase, ahora).replaceFirst(
            RegExp(r'\b(?:\d+|una?)\b(?=\s+(?:vaso|botella|taza|litro))'),
            cuantos,
          )
        : rango
        ? '${fechas.normFecha(u.frase).contains('ayer') ? 'ayer ' : ''}dormí ${resto.replaceFirst(RegExp(r'^fue\s+', caseSensitive: false), '')}'
        : soloDia
        ? '${resto.replaceFirst(RegExp(r'^fue\s+', caseSensitive: false), '')} ${u.frase}'
        : horas.length < 2
        ? '${u.frase}, no, mejor $resto'
        : u.frase.replaceRange(horas.last.start, horas.last.end, horaSola![1]!);
    final cs = entender(frase, ahora);
    // "no a las 7" no es un evento llamado «No».
    final ChatTurno? nada = _soloUnDato.hasMatch(n)
        ? _turno(
            'No supe qué corregir de «${_corto(u.frase)}». Tócalo en su '
            'pantalla o dímelo completo.',
          )
        : null;
    if (cs.length != 1) return nada;
    final c = cs.single;
    // Lo que cambia no siempre es el monto o la hora de inicio.
    final porTexto =
        c.segura &&
        c.tipo == u.cosa.tipo &&
        const {
          TipoCosa.agua,
          TipoCosa.sueno,
          TipoCosa.entreno,
          TipoCosa.peso,
        }.contains(c.tipo) &&
        (c.texto != u.cosa.texto || c.fin != u.cosa.fin);
    if (porTexto) {
      // sigue
    } else if (c.tipo != u.cosa.tipo ||
        !c.segura ||
        c.inicio == u.cosa.inicio &&
            c.dia == u.cosa.dia &&
            c.monto == u.cosa.monto &&
            c.conHora == u.cosa.conHora ||
        c.titulo != u.cosa.titulo && c.monto == u.cosa.monto) {
      return nada;
    }
    final d = await _leerDatos();
    if (g.leer(c, d).falta != null) return nada;
    await u.deshacer.ejecutar();
    final t = await _conLoDeHoy(c, await _guardarCosa(g, c, d, ahora), ahora);
    // "deshaz eso" quita lo corregido, no lo que ya se cambió.
    _paraDeshacer(t, ahora);
    _ultima = t.deshacer == null
        ? null
        : (frase: frase, cosa: c, deshacer: t.deshacer!, cuando: ahora);
    return ChatTurno(
      respuesta: u.deshacer.etiqueta == _enReloj
          ? '${t.respuesta} La de antes sigue puesta: apágala en el Reloj.'
          : 'Corregido. ${t.respuesta}',
      toolsUsadas: t.toolsUsadas,
      tablasCambiadas: t.tablasCambiadas,
      correcciones: t.correcciones,
      deshacer: t.deshacer,
    );
  }

  /// null = que siga el camino de siempre.
  Future<ChatTurno?> _porCosas(
    String dicho,
    String limpio,
    DateTime ahora,
  ) async {
    final g = _guardador;
    if (g == null || _hayPreguntaAbierta(limpio, ahora)) return null;
    await _aprendizaje?.preparar().catchError((_) {});
    // "tanbora" es su proyecto Tambora: se corrige con lo que ya tiene.
    final original = corregirNombres(
      dicho,
      (await _leerDatos()).propios,
      parejos: (oida, cuales) => _parejos ??= (oida: oida, cuales: cuales),
    );
    final cosas = segunLoAprendido(entender(original, ahora), _aprendizaje);
    if (cosas.isEmpty) return null;
    final suelta = cosas.every((c) => !_conversa(c) && !c.segura && c.inicio == null);
    if ((esRelato(original) || porPartesClaro(original, cosas, ahora) != null) &&
        !cosas.every(_conversa)) {
      return _contado(original, cosas, ahora);
    }
    // Un resto sin plata ya se dice ("no supe qué hacer con…"): la duda es
    // sobre lo demás.
    final sinResto = [
      for (final c in cosas)
        if (c.segura || c.inicio != null || montosDichos(c.texto).isNotEmpty) c,
    ];
    final entera = confianzaDe(original, cosas, ahora);
    final duda = sinResto.isEmpty || sinResto.length == cosas.length
        ? entera
        : entera.sin(const {'pedazo', 'sin clasificar'}).peor(confianzaDe(original, sinResto, ahora));
    // "estoy libre el lunes": un comando lo contesta o actúa, no guarda nada.
    final gana = cosas.length == 1 ? registro.mejor(limpio, ahora) : null;
    final atiende =
        gana != null &&
        duda.pesos.keys.every(const {'sin cubrir', 'pedazo', 'sin clasificar'}.contains) &&
        (_soloLee(gana.comando.nombre) ||
            _actuaSobreAlgo.contains(gana.comando.nombre));
    // Entre varios: siempre se ve, y sin reparto dicho se pregunta.
    final entreVarios = cosas.any((c) => c.reparto != null);
    final revisar =
        entreVarios ||
        // Lo que no se sabe qué es ya se pregunta o queda por revisar.
        !suelta && !atiende && !duda.alta ||
        _palabrasCambiadas &&
            cosas.any(
              (c) => const {
                TipoCosa.deuda,
                TipoCosa.pago,
                TipoCosa.meta,
              }.contains(c.tipo),
            );
    if (revisar || await _confirma()) {
      final d = await _leerDatos();
      // Una pregunta suelta se contesta ya; lo demás espera en la tarjeta.
      final suyas = [for (final c in cosas) if (!_conversa(c)) c];
      final ls = [
        for (final c in suyas) (g.segunTusDeudas(c, d), g.leer(c, d)),
      ];
      final sola = suyas.length == 1;
      // A lo único que dijo le falta algo: primero se pregunta.
      final pregunta =
          sola &&
          !entreVarios &&
          // Dijo dos montos: la pregunta sola perdería lo demás.
          !duda.pesos.containsKey('varios montos') &&
          suyas.single.deuda == null &&
          ls.single.$2.falta != null;
      if (revisar && !pregunta ||
          ls.any(
            (x) =>
                pideTarjeta(x.$1, x.$2, ahora) &&
                // A lo único que dijo le falta algo: primero se pregunta.
                (!sola || x.$1.deuda != null || x.$2.falta == null),
          )) {
        // Un resto que no se entendió se muestra y se ofrece, no se cuela en
        // la tarjeta como una tarea más.
        bool resto(Cosa c) => !c.segura && c.inicio == null;
        final claras = [for (final c in suyas) if (!resto(c)) c];
        return _unir([
          for (final c in cosas)
            if (_conversa(c))
              await _conversar(c, ahora)
            else if (claras.isNotEmpty && resto(c))
              _noGuardada(c, 'No supe qué hacer con «${c.titulo}».'),
          await _mostrarTarjeta(
            original,
            claras.isNotEmpty
                ? claras
                : suyas.isEmpty
                ? cosas
                : suyas,
          ),
        ]);
      }
    }
    if (cosas.length > 1) return _variasCosas(g, cosas, ahora);
    var c = cosas.single;
    if (_conversa(c)) return _conversarSola(c, limpio, ahora);
    if (c.tipo == TipoCosa.pago || c.tipo == TipoCosa.meta) {
      return _atender([c], ahora);
    }
    // "reunión con mi asesor": se sabe qué es; el día se lo pregunta.
    if (_conversador != null &&
        !c.segura &&
        c.tipo == TipoCosa.tarea &&
        c.titulo.trim().split(' ').length <= 8 &&
        asuntoDe(c.titulo, dicho: c.texto) != Asunto.general) {
      c = c.copyWith(segura: true);
    }
    // "ponme alarma": se sabe qué es, falta la hora.
    if (c.tipo == TipoCosa.alarma &&
        !c.conHora &&
        c.texto.trim().split(RegExp(r'\s+')).length <= 7) {
      c = c.copyWith(segura: true);
    }
    // Sin fecha y sin saber qué es: se pregunta qué quiso decir.
    if (!c.segura && c.inicio == null || c.titulo.trim().isEmpty) return null;
    if (gana != null) {
      if (_actuaSobreAlgo.contains(gana.comando.nombre) ||
          gana.comando.nombre == 'mover_tarea' &&
              RegExp(
                r'^(?:pasa|cambia)\s',
                caseSensitive: false,
              ).hasMatch(limpio)) {
        // "ya compré el pan": si no hay tal tarea, declina y es un gasto.
        final t = await registro.ejecutar(
          gana,
          limpio,
          ahora,
          memoria: memoria,
        );
        if (t != null) return t;
      } else if (_soloLee(gana.comando.nombre)) {
        // "tareas de hoy", "100 dólares a soles": preguntas sin forma de
        // pregunta. Contestar nunca guarda nada que él no pidió.
        return null;
      } else if (!soloMencionaPlata(original, ahora) &&
          _loHaceBien(c, gana, limpio, ahora, await _leerDatos()) &&
          // "Luis me pagó 50" con deuda: baja la deuda.
          !g.leer(c, await _leerDatos()).abono &&
          c.noVa == null &&
          !(c.tipo == TipoCosa.tarea && reConQue.hasMatch(fechas.normFecha(c.texto))) &&
          !(c.fin != null && !c.conHora) &&
          // "pagué 92 de luz": el comando no da por hecho el pago fijo.
          (c.tipo != TipoCosa.gasto ||
              g.leer(c, await _leerDatos()).fijo == null)) {
        final t = await _entender(limpio, ahora);
        if (t != null) return t;
      }
    }
    if (c.noVa != null) {
      // Está en el calendario: pregunta si la cancela, no guarda una nota.
      try {
        final orden = await g.ordenCancelar(c);
        final t = orden == null ? null : await _entender(orden, ahora);
        if (t != null && t.respuesta.contains('¿')) return t;
      } catch (_) {
        // Sin poder ver la agenda, queda como apunte.
      }
    }
    final d = await _leerDatos();
    final l = g.leer(c, d);
    if (c.tipo == TipoCosa.deuda || l.abono) return _anotarDeuda(c);
    if ((c.tipo == TipoCosa.gasto || c.tipo == TipoCosa.ingreso) &&
        l.falta != null) {
      // "¿Cuánto fue?" ya lo lleva Plata, con su espera.
      final t = await _uno(prepararFrase(c.texto), ahora);
      if (t != null) return t;
    }
    if (l.elegirComida) return _elegirComida(c, l, ahora);
    return _conLoDeHoy(c, await _guardarCosa(g, c, d, ahora), ahora);
  }

  /// "Hoy vas 662 de 2400 kcal", "Hoy llevas 500 de 2200 ml": como siempre.
  Future<ChatTurno> _conLoDeHoy(Cosa c, ChatTurno t, DateTime ahora) async {
    final agua = c.tipo == TipoCosa.agua;
    if (t.deshacer == null ||
        !agua && c.tipo != TipoCosa.comida ||
        c.dia != null && !_mismoDia(c.dia!, ahora)) {
      return t;
    }
    String? hoy;
    try {
      var r = '';
      for (final e in _extensiones) {
        r = (await e.intentar('cuánto llevo hoy'))?.respuesta ?? '';
        if (r.startsWith('Hoy ')) break;
      }
      final i = r.indexOf(' Agua: ');
      final ml = i < 0 ? null : r.substring(i + 7);
      hoy = agua
          ? (ml == null ? null : 'Hoy llevas $ml')
          : r.startsWith('Hoy vas')
          ? r.substring(0, i < 0 ? r.length : i)
          : null;
    } catch (_) {}
    if (hoy == null) return t;
    return ChatTurno(
      respuesta: '${t.respuesta} $hoy',
      toolsUsadas: t.toolsUsadas,
      tablasCambiadas: t.tablasCambiadas,
      correcciones: t.correcciones,
      deshacer: t.deshacer,
    );
  }

  /// Contó algo largo: una lista corta con lo seguro ya marcado, lo dudoso sin
  /// marcar y lo que no se entendió, señalado.
  Future<ChatTurno> _contado(
    String original,
    List<Cosa> cosas,
    DateTime ahora,
  ) async {
    final r = leerRelato(original, ahora);
    if (r.cosas.isEmpty) return _porRevisarLuego(original);
    final charla = [
      for (final c in cosas)
        // En medio de una historia solo se contesta lo que de verdad pregunta.
        if (c.tipo == TipoCosa.pregunta && _preguntaDeVerdad.hasMatch(fechas.normFecha(c.texto)))
          await _conversar(c, ahora),
    ];
    return _unir([...charla, await _mostrarTarjeta(original, r.cosas, relato: r)]);
  }

  /// No se entendió, pero trae algo: queda tal cual en Apuntes y se dice.
  Future<ChatTurno> _porRevisarLuego(String dicho) async {
    final g = _guardador;
    final s = dicho.trim();
    try {
      final r = await g!.guardar(
        cosaPorRevisar(s),
        const DatosAreas(),
      );
      return ChatTurno(
        respuesta:
            'Eso no lo entendí bien y prefiero no inventar. Lo guardé tal '
            'cual en Apuntes, como «Por revisar».',
        toolsUsadas: [r.herramienta],
        tablasCambiadas: r.tablas,
        correcciones: [
          ChipCorreccion(
            etiqueta: 'Tarea: ${_corto(s)}',
            mensaje: 'crea tarea $s',
          ),
        ],
        deshacer: r.deshacer == null
            ? null
            : DeshacerAccion(
                etiqueta: 'Deshacer',
                ejecutar: () async {
                  await r.deshacer!();
                  return 'Listo, quité ese apunte.';
                },
              ),
      );
    } catch (_) {
      return _turno(
        'Eso no lo entendí y tampoco pude guardarlo. Sigue escrito aquí: '
        '«$s».',
        noEntendido: true,
      );
    }
  }

  /// Se ve antes de guardar: lo de plata y lo que no cuadra. Lo que ya
  /// esperaba y lo nuevo van en la misma tarjeta.
  Future<ChatTurno> _mostrarTarjeta(
    String original,
    List<Cosa> cosas, {
    Relato? relato,
  }) async {
    final g = _guardador;
    if (g == null) return _turno('Todavía no puedo guardar eso desde aquí.');
    final d = await _leerDatos();
    final habia = _porConfirmar.actual != null;
    await _porConfirmar.sumar(
      PorConfirmar(
        original,
        [for (final c in cosas) paraTarjeta(c, g, d)],
        fuera: relato?.fuera ?? const {},
        sueltos: relato?.sueltos ?? const [],
        relato: relato != null,
      ),
    );
    _tarjetaRecordada = false;
    return _preguntarTarjeta(
      habia ? 'Lo sumé a lo que faltaba guardar.' : 'Todavía no guardé nada.',
    );
  }

  Future<ChatTurno> _preguntarTarjeta(String entrada) async {
    final g = _guardador!;
    final d = await _leerDatos();
    final ahora = _reloj();
    final p = _porConfirmar.actual!;
    final cosas = p.cosas;
    String linea(Cosa c) => lineaDe(c, g.leer(c, d), ahora).dicha;
    final lineas = p.marcadas.map(linea);
    final dudosas = [for (final i in p.fuera) linea(cosas[i])];
    final sola = cosas.length == 1;
    final (pendiente, _) = _porCompletar(p);
    final reparto = pendiente?.reparto;
    final q = p.marcadas.isEmpty
        ? '¿Marcas lo que sí va?'
        : reparto != null
        ? preguntaReparto(reparto)
        : pendiente != null
        ? _preguntaQuien(p, pendiente)
        : sola
        ? '¿Lo guardo así?'
        : dudosas.isEmpty
        ? '¿Guardo todo así?'
        : '¿Guardo lo marcado?';
    return ChatTurno(
      respuesta: [
        if (lineas.isEmpty) entrada else '$entrada Entendí esto:',
        ...lineas,
        if (dudosas.isNotEmpty) 'Sin marcar, porque no estoy seguro:',
        ...dudosas,
        if (p.sueltos.isNotEmpty) 'No entendí: ${p.sueltos.map((s) => '«$s»').join(', ')}.',
        q,
      ].join('\n'),
      enPantalla: '$entrada $q',
      toolsUsadas: const [],
      tablasCambiadas: const [],
      correcciones: [
        if (sola &&
            (cosas.single.tipo == TipoCosa.pago ||
                cosas.single.tipo == TipoCosa.meta))
          const ChipCorreccion(
            etiqueta: 'Es una tarea',
            mensaje: 'es una tarea',
          ),
      ],
    );
  }

  static bool _sinQuien(Cosa c) =>
      c.reparto == null && (c.deuda?.persona.isEmpty ?? false);

  /// La primera marcada a la que le falta el reparto o de quién es.
  static (Cosa?, int) _porCompletar(PorConfirmar p) {
    for (final (i, c) in p.cosas.indexed) {
      if (!p.fuera.contains(i) && (c.reparto != null || _sinQuien(c))) {
        return (c, i);
      }
    }
    return (null, -1);
  }

  static String _preguntaQuien(PorConfirmar p, Cosa c) {
    final o = c.deuda!;
    final m = o.monto == null ? '' : ' ${montoSoles(o.monto!)}';
    return o.direccion == DireccionDeuda.debo
        ? '¿A quién le debes$m?'
        : p.marcadas.where(_sinQuien).length > 1
        ? '¿Quiénes te deben$m cada uno?'
        : '¿Quién te debe$m?';
  }

  /// "50 cada uno", "a medias", "Luis y Ana": lo que faltaba saber.
  Future<ChatTurno?> _completarTarjeta(String respuesta, DateTime ahora) async {
    final p = _porConfirmar.actual!;
    final (c, i) = _porCompletar(p);
    if (c == null) return null;
    final r = c.reparto;
    if (r != null) {
      final partes = respuestaReparto(prepararDicho(respuesta, ahora), r);
      if (partes == null) return null;
      await _porConfirmar.repartida(i, partes);
      return _preguntarTarjeta('Ya lo repartí, falta guardarlo.');
    }
    final n = fechas.normFecha(respuesta).trim();
    if (_reSi.hasMatch(n) || _reNo.hasMatch(n) || _reTarea.hasMatch(n)) return null;
    final nombres = nombresDichos(respuesta, ahora);
    if (nombres.isEmpty) return null;
    final hoy = DateTime.utc(ahora.year, ahora.month, ahora.day);
    final vacias = [
      for (final (k, x) in p.cosas.indexed)
        if (_sinQuien(x) && !p.fuera.contains(k)) k,
    ];
    if (nombres.length > vacias.length) {
      final o = c.deuda!;
      if (vacias.length > 1 || o.monto == null) return null;
      // Una sola suma y varios nombres: falta saber cuánto cada uno.
      await _porConfirmar.cambiarPor(i, [
        Cosa(
          tipo: TipoCosa.deuda,
          texto: c.texto,
          titulo: c.titulo,
          reparto: Reparto(
            total: o.dolares ?? o.monto!,
            dolares: o.dolares != null,
            abono: o.accion == AccionDeuda.abono,
            personas: nombres,
            debo: o.direccion == DireccionDeuda.debo,
            entre: nombres.length,
            nota: o.nota.replaceFirst(RegExp(r'^US\$ [\d.,]+(?:, )?'), ''),
            dia: o.dia,
            plazo: o.plazo,
          ),
          deuda: OrdenDeuda(o.accion, o.direccion, nombres.join(' y '), null),
        ),
      ]);
    } else {
      for (final (k, quien) in nombres.indexed) {
        final x = p.cosas[vacias[k]], o = x.deuda!;
        final d = o.corregida(
          direccion: o.direccion!,
          persona: quien,
          monto: o.monto,
          vence: o.vence(hoy),
          desde: o.dia == null ? null : o.fecha(hoy),
        );
        final t = o.monto == null ? x.texto : d.conPersona(quien, hoy);
        await _porConfirmar.cambiar(
          vacias[k],
          x.copyWith(texto: t, titulo: t, deuda: d),
        );
      }
    }
    return _preguntarTarjeta('Lo cambié, falta guardarlo.');
  }

  /// "sí", "no", "es una tarea", "son 60\", "es para el sábado". null = habló
  /// de otra cosa: sigue su camino y la tarjeta queda donde está.
  Future<ChatTurno?> _contestarTarjeta(String respuesta, DateTime ahora) async {
    final p = _porConfirmar.actual!;
    final n = fechas.normFecha(respuesta).trim();
    if (!_preguntaTarjeta) {
      // Un "ok" suelto más tarde no guarda plata sin volver a mostrarla.
      return _reSi.hasMatch(n)
          ? _preguntarTarjeta('Esto sigue sin guardar.')
          : null;
    }
    final completa = await _completarTarjeta(respuesta, ahora);
    if (completa != null) return completa;
    if (_reNo.hasMatch(n)) return _resolverTarjeta(guardar: false, ahora);
    if (_reTarea.hasMatch(n)) {
      final g = _guardador!;
      final c = p.cosas.length == 1 &&
              (p.cosas.single.tipo == TipoCosa.pago ||
                  p.cosas.single.tipo == TipoCosa.meta)
          ? comoTareaDicha(p.cosas.single)
          : Cosa(
              tipo: TipoCosa.tarea,
              texto: p.original,
              titulo:
                  '${p.original[0].toUpperCase()}${p.original.substring(1)}',
            );
      final t = await _guardarCosa(g, c, await _leerDatos(), ahora);
      if (t.tablasCambiadas.isEmpty) return t;
      await _porConfirmar.quitar();
      _paraDeshacer(t, ahora);
      final charla = _conversador;
      final r = memoria.ultimo(ahora: ahora);
      return charla == null || r == null || r.cuando != ahora
          ? t
          : charla.empezar(c, esEvento: false, id: r.id, base: t, ahora: ahora);
    }
    if (_reSi.hasMatch(n)) return _resolverTarjeta(guardar: true, ahora);
    if (p.cosas.length == 1) {
      final c = _corregidaDicha(p.cosas.single, respuesta, ahora);
      if (c != null) {
        // "no, a Carla" donde oyó «karle»: también es un oído.
        final quien = p.cosas.single.orden()?.persona;
        final ahoraEs = c.orden()?.persona;
        if (quien != null && ahoraEs != null) {
          aprenderPalabras(
            palabrasCorregidas(
              quien,
              ahoraEs,
              suyos: (await _leerDatos()).propios,
            ),
            _aprendizaje,
          );
        }
        await _porConfirmar.cambiar(0, c);
        return _preguntarTarjeta('Lo cambié, falta guardarlo.');
      }
    }
    // Quiso corregir algo y no se entendió qué: se dice corto, sin perderlo.
    if (_rePideCambio.hasMatch(n) && n.split(RegExp(r'\s+')).length <= 5) {
      return _preguntarTarjeta(
        'No supe qué cambiar. Dime el monto, el día o a quién, o toca la '
        'tarjeta.',
      );
    }
    return null;
  }

  static final _rePideCambio = RegExp(r'^(?:no|mejor|era|eran|es|son|fue|fueron)\s');

  /// "no, a Marco", "era con Ana": otra persona. "al revés", "yo le debo":
  /// el otro sentido.
  static final _reOtraPersona = RegExp(
    r'^(?:(?:es|era|fue)\s+)?(?:a|al|con|de|para)\s+((?:(?:mi|el|la|don|do[ñn]a)\s+)?(?!las?\b|los\b|fin\b|una?\b)\p{L}+(?:\s+\p{L}+)?)$',
    caseSensitive: false,
    unicode: true,
  );

  /// "no, son 60", "para el sábado": el monto o el día de lo que se ve.
  Cosa? _corregidaDicha(Cosa c, String respuesta, DateTime ahora) {
    final sin = respuesta.replaceFirst(
      RegExp(r'^\s*(?:no|mejor|perdón|perdon)[\s,]+(?:(?:eran|fueron)\s+(?=\d))?', caseSensitive: false),
      '',
    );
    if (c.tipo == TipoCosa.pago || c.tipo == TipoCosa.meta) {
      return completarDicho(c, sin, ahora);
    }
    final o = c.orden();
    if (c.tipo != TipoCosa.deuda || o == null) return null;
    final hoy = DateTime.utc(ahora.year, ahora.month, ahora.day);
    Cosa otra({DireccionDeuda? direccion, String? persona}) => c.copyWith(
      deuda: o.corregida(
        direccion: direccion ?? o.direccion!,
        persona: persona ?? o.persona,
        monto: o.monto,
        vence: o.vence(hoy),
      ),
    );
    final ns = fechas.normFecha(sin).trim();
    if (o.accion == AccionDeuda.prestamo && o.direccion != null) {
      final reves = RegExp(r'^(?:es\s+)?al\s+reves$').hasMatch(ns);
      final yo = RegExp(r'^yo\s+(?:le|les)\s+debo').hasMatch(ns);
      final aMi = RegExp(r'^(?:[a-z]+\s+){0,2}me\s+deben?$').hasMatch(ns);
      if (reves || yo || aMi) {
        return otra(
          direccion: reves
              ? (o.direccion == DireccionDeuda.debo
                    ? DireccionDeuda.meDeben
                    : DireccionDeuda.debo)
              : yo
              ? DireccionDeuda.debo
              : DireccionDeuda.meDeben,
        );
      }
      final p = _reOtraPersona.firstMatch(sin.trim())?[1];
      if (p != null &&
          tiemposDe(ns).isEmpty &&
          !RegExp(r'\d').hasMatch(ns)) {
        return otra(
          persona: p
              .split(' ')
              .map((w) => '${w[0].toUpperCase()}${w.substring(1)}')
              .join(' '),
        );
      }
    }
    final como = completarDicho(
      Cosa(
        tipo: TipoCosa.pago,
        texto: c.texto,
        titulo: 'deuda',
        monto: o.monto,
        inicio: hoy,
        pago: const PagoDicho(nombre: 'deuda'),
      ),
      sin,
      ahora,
    );
    if (como == null) return null;
    return c.copyWith(
      deuda: o.corregida(
        direccion: o.direccion!,
        persona: o.persona,
        monto: como.monto,
        vence: como.inicio == hoy ? o.vence(hoy) : como.inicio,
      ),
    );
  }

  /// Guardar o Cancelar. Lo que no se pudo guardar sigue en la tarjeta.
  Future<ChatTurno> _resolverTarjeta(
    DateTime ahora, {
    required bool guardar,
  }) async {
    final p = _porConfirmar.actual!;
    if (!guardar) {
      await _porConfirmar.quitar();
      return _turno(
        'Listo, no guardé ${p.cosas.length == 1 ? 'eso' : 'nada de eso'}. '
        'Si quieres, dímelo de otra forma.',
      );
    }
    if (p.marcadas.isEmpty) {
      return _preguntarTarjeta('No hay nada marcado, no guardé nada.');
    }
    _fallidas.clear();
    // Sin reparto o sin nombre no se guarda: espera y se vuelve a preguntar.
    bool falta(Cosa c) => c.reparto != null || _sinQuien(c);
    final listas = [for (final c in p.marcadas) if (!falta(c)) c];
    final pendientes = p.marcadas.where(falta).toList();
    if (listas.isEmpty) return _preguntarTarjeta('Todavía no lo guardé.');
    final t = await _variasCosas(_guardador!, listas, ahora, confirmadas: true);
    if (pendientes.isNotEmpty) {
      _paraDeshacer(t, ahora);
      await _porConfirmar.poner(
        PorConfirmar(
          p.original,
          [..._fallidas, ...pendientes],
          sueltos: p.sueltos,
          relato: p.relato,
        ),
      );
      return _unir([t, await _preguntarTarjeta('Falta completar esto.')]);
    }
    final quedan = [..._fallidas];
    await _porConfirmar.poner(
      quedan.isEmpty
          ? null
          : PorConfirmar(
              p.original,
              quedan,
              sueltos: p.sueltos,
              relato: p.relato,
            ),
    );
    _paraDeshacer(t, ahora);
    if (quedan.isEmpty && p.sueltos.isNotEmpty) {
      // Lo que no se entendió no se pierde al guardar lo demás.
      final resto = await _porRevisarLuego(p.sueltos.join('. '));
      if (resto.tablasCambiadas.isEmpty) return _unir([t, resto]);
      return _unir([
        t,
        ChatTurno(
          respuesta: 'Lo que no entendí quedó en Apuntes, como «Por revisar».',
          toolsUsadas: resto.toolsUsadas,
          tablasCambiadas: resto.tablasCambiadas,
          deshacer: resto.deshacer,
        ),
      ]);
    }
    if (quedan.isEmpty) return t;
    const q = 'Lo dejé en la tarjeta. ¿Pruebo otra vez?';
    return _unir([
      t,
      const ChatTurno(
        respuesta: q,
        enPantalla: q,
        toolsUsadas: [],
        tablasCambiadas: [],
      ),
    ]);
  }

  void _paraDeshacer(ChatTurno t, DateTime ahora) {
    final u = t.deshacer;
    if (u == null) return;
    _ultima = null;
    _deshacible = (deshacer: u, tablas: t.tablasCambiadas, cuando: ahora);
  }

  /// Plata y Comida dejan preguntas abiertas: la respuesta es para ellas.
  bool _hayPreguntaAbierta(String m, DateTime ahora) {
    final n = registro.mejor(m, ahora)?.comando.nombre ?? '';
    return n.endsWith('_responder') || n.startsWith('responder_');
  }

  /// Comandos muy específicos que van antes que crear nada.
  static const _actuaSobreAlgo = {
    'tarea_dicha_hecha', 'anotar_porque', 'dar_motivacion', 'plata_corregir', //
  };

  static bool _soloLee(String n) =>
      n.startsWith('consultar_') && n != 'consultar_entreno' ||
      const {
        'cuando_es', 'estoy_libre', 'comida_consultar', 'plata_consultar',
        'plata_por_pagar', 'plata_cierre_mes', 'decir_hora', 'decir_fecha',
        'dia_cae', 'dias_faltan', 'calcular', 'convertir', 'clima',
        'tipo_cambio', 'wikipedia', //
      }.contains(n);

  /// ¿El comando de siempre lee lo mismo que el motor? Entonces que lo haga
  /// él (trae lugar, persona, tarjetas y chips).
  bool _loHaceBien(
    Cosa c,
    Candidato gana,
    String m,
    DateTime ahora,
    DatosAreas datos,
  ) {
    // Estos los guarda el guardador, que sí sabe deshacerlos y corregirlos.
    if (const {TipoCosa.agua, TipoCosa.peso, TipoCosa.apunte}
        .contains(c.tipo)) {
      return false;
    }
    if (c.tipo == TipoCosa.comida &&
        _guardador!.leer(c, datos).falta == null) {
      return false;
    }
    if (!(_crean[c.tipo]?.contains(gana.comando.nombre) ?? false)) return false;
    // Ya contestó qué es "a las 7" para este tipo de asunto: manda eso.
    if (c.alternativa != null &&
        _aprendizaje?.yaAprendido(
              TipoAlias.hora,
              claveMitad(c.inicio!, asuntoDeCosa(c)),
            ) !=
            null) {
      return false;
    }
    final r = gana.reconocimiento;
    switch (c.tipo) {
      case TipoCosa.gasto || TipoCosa.ingreso:
        final b = parsearMovimiento(
          m,
          arbol: ArbolCategorias(const []),
          cuentas: const [],
          hoy: DateTime(ahora.year, ahora.month, ahora.day),
        );
        // Sin nota se perdería lo que dijo («quincena», «el menú»).
        return b != null &&
            c.monto != null &&
            b.nota.trim().isNotEmpty &&
            b.monto == c.monto &&
            (b.tipo == TipoMovimiento.ingreso) ==
                (c.tipo == TipoCosa.ingreso) &&
            _mismoDia(
              DateTime.utc(b.fecha.year, b.fecha.month, b.fecha.day),
              c.dia ?? ahora,
            );
      case TipoCosa.tarea:
        if (c.recurrencia != null || c.franja != null || c.noAntes != null) {
          return false;
        }
        // "recuérdame X mañana": el comando pondría 9 am, una hora que él no
        // dijo y que no avisaría.
        if (c.inicio != null && !c.conHora) return false;
        final v = r.entidades['vence_en'];
        final DateTime? pared;
        if (v is String) {
          pared = fechas.ahoraLima(DateTime.parse(v));
        } else {
          pared = r.dato is LecturaFecha
              ? (r.dato! as LecturaFecha).inicio
              : null;
        }
        return _mismoCuando(pared, c);
      case TipoCosa.evento:
        final o = r.dato;
        return o is OrdenAgendar &&
            c.franja == null &&
            c.noAntes == null &&
            _mismoCuando(o.inicio, c) &&
            (o.repeticion != null) == (c.recurrencia != null);
      case TipoCosa.transferencia:
        // Si falta una cuenta, el comando lo anotaría como gasto.
        return false;
      case TipoCosa.comida:
        return c.dia == null && !c.conHora ||
            c.dia != null && _mismoDia(c.dia!, ahora) && !c.conHora;
      default:
        return true;
    }
  }

  bool _mismoDia(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  bool _mismoCuando(DateTime? p, Cosa c) => p == null || c.inicio == null
      ? p == null && c.inicio == null
      : c.conHora
      ? p.isAtSameMomentAs(c.inicio!)
      : _mismoDia(p, c.inicio!);

  /// Lo que comió no está claro en el catálogo: Comida ofrece opciones. Si
  /// fue otro día no se le pasa, porque lo anotaría hoy.
  Future<ChatTurno> _elegirComida(Cosa c, LecturaCosa l, DateTime ahora) async {
    if (c.dia == null || _mismoDia(c.dia!, ahora)) {
      final verbo = switch (l.comida) {
        Comida.desayuno => 'desayuné',
        Comida.almuerzo => 'almorcé',
        Comida.cena => 'cené',
        _ => 'comí',
      };
      final t = await _uno(
        prepararFrase('$verbo ${alimentoDicho(c.texto)}'),
        ahora,
      );
      if (t != null) return t;
    }
    return _faltaComida(c);
  }

  ChatTurno _faltaComida(Cosa c) => ChatTurno(
    respuesta:
        'No encontré «${alimentoDicho(c.texto)}» en tu catálogo, así que todavía no lo '
        'anoté. Búscalo en Registrar o guárdalo como apunte.',
    toolsUsadas: const [],
    tablasCambiadas: const [],
    correcciones: [
      ChipCorreccion(
        etiqueta: 'Apunte: ${_corto(alimentoDicho(c.texto))}',
        mensaje: 'anota: ${c.texto}',
      ),
    ],
  );

  Future<DatosAreas> _leerDatos() async {
    try {
      return await _datosAreas?.call() ?? const DatosAreas();
    } catch (_) {
      return const DatosAreas();
    }
  }

  /// "Guardar como tarea" para lo que no se pudo guardar como lo que era.
  ChipCorreccion _comoTarea(Cosa c) {
    final t = c.tipo == TipoCosa.pago || c.tipo == TipoCosa.meta
        ? comoTareaDicha(c).titulo
        : c.titulo.isEmpty
        ? c.texto
        : c.titulo;
    return ChipCorreccion(
      etiqueta: 'Tarea: ${_corto(t)}',
      mensaje: 'crea tarea $t',
    );
  }

  static String _corto(String t) =>
      t.length > 28 ? '${t.substring(0, 27).trimRight()}…' : t;

  ChatTurno _noGuardada(Cosa c, String porque) => ChatTurno(
    respuesta: porque,
    toolsUsadas: const [],
    tablasCambiadas: const [],
    correcciones: [_comoTarea(c)],
  );

  Future<ChatTurno> _guardarCosa(
    GuardadorCosas g,
    Cosa c,
    DatosAreas d,
    DateTime ahora, {
    bool varias = false,
  }) async {
    if (c.tipo == TipoCosa.sueno &&
        c.fin == null &&
        !fechas.normFecha(c.texto).contains('siest')) {
      // "dormí 7 horas": la respuesta "de 11 a 6" se completa sola.
      final ayer = fechas.normFecha(c.texto).contains('ayer');
      _espera = c.conHora
          ? _EsperaUnaHora('${c.texto} y me desperté')
          : _EsperaSueno(ayer ? 'ayer dormí' : 'dormí');
    }
    if (c.tipo == TipoCosa.alarma && !c.conHora) {
      _espera = _EsperaUnaHora(
        c.texto.replaceAll(
          RegExp(r'\s*(?:bien |muy )?temprano|\s*a la misma hora.*$', caseSensitive: false),
          '',
        ),
      );
    }
    final CosaGuardada r;
    try {
      r = await g.guardar(
        c,
        d,
        avisoMin: c.tipo == TipoCosa.evento
            ? recordatorioPorDefectoMin
            : kAvisoMinutos,
      );
    } on FaltaDato catch (e) {
      final cuentas = c.tipo == TipoCosa.transferencia
          ? _elegirCuenta(c, d)
          : const <ChipCorreccion>[];
      if (cuentas.isNotEmpty) {
        return ChatTurno(
          respuesta:
              'Todavía no guardé «${c.titulo}»: me falta una cuenta. ¿Cuál es?',
          toolsUsadas: const [],
          tablasCambiadas: const [],
          correcciones: cuentas,
        );
      }
      final q = switch (c.tipo) {
        TipoCosa.alarma when !c.conHora => '¿A qué hora te la pongo?',
        TipoCosa.sueno when _espera is _EsperaUnaHora => '¿A qué hora te despertaste?',
        TipoCosa.sueno when _espera is _EsperaSueno => '¿De qué hora a qué hora dormiste?',
        _ => '${e.que}.',
      };
      return _noGuardada(c, 'No guardé «${c.titulo}». $q');
    } catch (_) {
      _fallidas.add(c);
      return _noGuardada(
        c,
        'No pude guardar «${c.titulo}» ahorita (¿sin internet?).',
      );
    }
    String? quitar;
    try {
      quitar = await g.ordenCancelar(c);
    } catch (_) {}
    final tipo = switch (r.herramienta) {
      'crear_tarea' => 'tarea',
      'crear_evento' => 'evento',
      _ => null,
    };
    if (tipo != null && r.id != null) {
      memoria.recordar(
        Referente(
          tipo: tipo,
          id: r.id!,
          titulo: c.titulo,
          cuando: ahora,
          fecha: r.inicio ?? c.inicio,
        ),
      );
    }
    final undo = r.deshacer;
    final alt = c.conHora ? c.alternativa : null;
    return ChatTurno(
      respuesta: _punto(r.mensaje),
      toolsUsadas: [r.herramienta],
      tablasCambiadas: r.tablas,
      correcciones: [
        if (quitar != null)
          ChipCorreccion(etiqueta: 'Quitar de la agenda', mensaje: quitar),
        for (final h in r.otrasHoras)
          ChipCorreccion(
            etiqueta: varias
                ? '${_corto(c.titulo)}: ${horaCorta(h)}'
                : horaCorta(h),
            mensaje: varias
                ? 'mueve ${tipo == 'tarea' ? 'la tarea' : 'el evento'} '
                      '${c.titulo} para el ${h.day} de ${_Asistente._mes[h.month - 1]} '
                      'a las ${_Asistente._horaDicha(h)}'
                : 'mejor a las ${horaCorta(h)}',
          ),
        if (alt != null && tipo != null)
          ChipCorreccion(
            etiqueta: varias
                ? '${_corto(c.titulo)}: ${horaCorta(alt)}'
                : horaCorta(alt),
            mensaje:
                'mueve ${tipo == 'tarea' ? 'la tarea' : 'el evento'} '
                '${c.titulo} para el ${alt.day} de ${_Asistente._mes[alt.month - 1]} '
                'a las ${_Asistente._horaDicha(alt)}',
          ),
      ],
      deshacer: undo == null
          ? null
          : DeshacerAccion(
              etiqueta: 'Deshacer: ${c.titulo}',
              ejecutar: () async {
                await undo();
                if (tipo != null) memoria.olvidar(tipo, r.id!);
                return r.deshecho ?? 'Listo, quité «${c.titulo}».';
              },
            ),
    );
  }

  /// Prestado, fiado o devuelto. Si falta algo (quién, cuánto) lo pregunta y
  /// dice que aún no lo anotó.
  Future<ChatTurno> _anotarDeuda(Cosa c) async {
    final t = await _guardador!.deudaPorFrase?.call(c.texto, orden: c.deuda);
    if (t == null) {
      return _noGuardada(
        c,
        'No anoté «${c.titulo}». Las deudas van en soles y con un nombre: '
        '«le presté 50 a Ana» o «Ana me prestó 50».',
      );
    }
    if (t.tablasCambiadas.isEmpty && t.respuesta.startsWith('No pude')) {
      _fallidas.add(c);
    }
    await _esperarQuien(c.texto, t);
    return t;
  }

  /// "¿A quién le debes?": si contesta solo el nombre, se completa.
  Future<void> _esperarQuien(String frase, ChatTurno t) async {
    if (t.respuesta.startsWith('Todavía no lo anoté: ¿')) {
      final o = detectarDeuda(
        frase,
        tipoCambio: (await _leerDatos()).tipoCambio,
      );
      if (o != null &&
          o.accion == AccionDeuda.prestamo &&
          o.persona.isEmpty &&
          o.monto != null) {
        _espera = _EsperaQuien(o);
      } else if (o != null &&
          o.accion == AccionDeuda.prestamo &&
          o.persona.isNotEmpty &&
          o.monto == null &&
          o.dolares == null) {
        _espera = _EsperaCuanto(o);
      }
    }
  }

  /// "pasé 300 a ahorros": un toque para decir desde qué cuenta.
  List<ChipCorreccion> _elegirCuenta(Cosa c, DatosAreas d) {
    final monto = c.monto;
    final (de, a) = cuentasDeTransferencia(c.texto, d.cuentas);
    if (monto == null || (de == null) == (a == null)) return const [];
    final m = monto == monto.roundToDouble() ? monto.toInt() : monto;
    String nombre(String id) => d.cuentas.firstWhere((x) => x.id == id).nombre;
    return [
      for (final x in d.cuentas)
        if (!x.archivada && !x.esTarjeta && x.id != de && x.id != a)
          ChipCorreccion(
            etiqueta: de == null ? 'De ${x.nombre}' : 'A ${x.nombre}',
            mensaje: de == null
                ? 'pasé $m de ${x.nombre} a ${nombre(a!)}'
                : 'pasé $m de ${nombre(de)} a ${x.nombre}',
          ),
    ].take(4).toList();
  }

  static String _punto(String s) => RegExp(r'[.!?]$').hasMatch(s) ? s : '$s.';

  Future<ChatTurno> _variasCosas(
    GuardadorCosas g,
    List<Cosa> cosas,
    DateTime ahora, {
    bool confirmadas = false,
  }) async {
    final varias = cosas.length > 1;
    final d = await _leerDatos();
    final turnos = <ChatTurno>[];
    // Lo que Plata puede tener que preguntar (el monto, a quién).
    final sinMonto = <Cosa>[];
    // Pagos y metas que preguntan algo: van al final, de uno en uno.
    final cola = <Cosa>[];
    for (final dicha in cosas) {
      final c = g.segunTusDeudas(dicha, d);
      if (_conversa(c)) {
        turnos.add(await _conversar(c, ahora));
        continue;
      }
      if (!c.segura && c.inicio == null) {
        // No se sabe qué es: se muestra y se ofrece, no se inventa.
        turnos.add(_noGuardada(c, 'No supe qué hacer con «${c.titulo}».'));
        continue;
      }
      final l = g.leer(c, d);
      if (c.tipo == TipoCosa.meta || c.tipo == TipoCosa.pago) {
        if (l.falta == null && (confirmadas || c.tipo == TipoCosa.pago)) {
          turnos.add(
            await _guardarCosa(
              g,
              c.copyWith(meta: c.meta?.sinDuda),
              d,
              ahora,
              varias: varias,
            ),
          );
        } else {
          cola.add(c);
        }
      } else if (c.tipo == TipoCosa.deuda || l.abono) {
        turnos.add(await _anotarDeuda(c));
      } else if ((c.tipo == TipoCosa.gasto || c.tipo == TipoCosa.ingreso) &&
          l.falta != null) {
        sinMonto.add(c);
      } else if (l.elegirComida) {
        turnos.add(_faltaComida(c));
      } else {
        turnos.add(await _guardarCosa(g, c, d, ahora, varias: varias));
      }
    }
    // Una sola pregunta abierta, y al final: así no se cruza con lo demás.
    for (final (i, c) in sinMonto.indexed) {
      if (i < sinMonto.length - 1 || cola.isNotEmpty) {
        turnos.add(
          _noGuardada(c, 'Falta el monto de «${c.titulo}», dímelo después.'),
        );
        continue;
      }
      final t = await _uno(prepararFrase(c.texto), ahora);
      turnos.add(
        t == null || (t.tablasCambiadas.isEmpty && t.respuesta.isEmpty)
            ? _noGuardada(c, 'No guardé «${c.titulo}»: dime cuánto fue.')
            : t.tablasCambiadas.isNotEmpty
            ? t
            : ChatTurno(
                respuesta: 'De «${c.titulo}»: ${t.respuesta}',
                toolsUsadas: t.toolsUsadas,
                tablasCambiadas: t.tablasCambiadas,
                opciones: t.opciones,
                tarjetas: t.tarjetas,
                correcciones: t.correcciones,
                deshacer: t.deshacer,
              ),
      );
    }
    if (cola.isNotEmpty) turnos.add(await _atender(cola, ahora));
    return _unir(turnos);
  }

  /// Guarda los pagos completos y se detiene en lo primero que hay que
  /// preguntar; lo demás de la [cola] espera su turno.
  Future<ChatTurno> _atender(List<Cosa> cola, DateTime ahora) async {
    final g = _guardador!;
    final d = await _leerDatos();
    final turnos = <ChatTurno>[];
    if (await _confirma()) {
      // Primero lo que falta; con todo completo, una sola tarjeta.
      bool lista(Cosa c) => g.leer(c, d).falta == null;
      final falta = cola.where((c) => !lista(c)).firstOrNull;
      if (falta == null) {
        final pide = [
          for (final c in cola)
            if (pideTarjeta(g.segunTusDeudas(c, d), g.leer(c, d), ahora)) c,
        ];
        for (final c in cola) {
          if (!pide.contains(c)) {
            turnos.add(await _guardarCosa(g, c, d, ahora));
          }
        }
        return _unir([
          ...turnos,
          if (pide.isNotEmpty)
            await _mostrarTarjeta(pide.map((c) => c.texto).join('. '), pide),
        ]);
      }
      if (falta.tipo == TipoCosa.pago || falta.tipo == TipoCosa.meta) {
        _espera = _EsperaCosas([
          falta,
          for (final c in cola)
            if (!identical(c, falta)) c,
        ]);
        return _preguntaDe(falta, g.leer(falta, d), ahora);
      }
    }
    for (final (i, dicha) in cola.indexed) {
      final c = g.segunTusDeudas(dicha, d);
      if (c.tipo == TipoCosa.deuda) {
        turnos.add(await _anotarDeuda(c));
        continue;
      }
      final l = g.leer(c, d);
      if (c.tipo == TipoCosa.pago && l.falta == null) {
        turnos.add(await _guardarCosa(g, c, d, ahora, varias: cola.length > 1));
        continue;
      }
      _espera = _EsperaCosas(cola.sublist(i));
      turnos.add(_preguntaDe(c, l, ahora));
      break;
    }
    return _unir(turnos);
  }

  ChatTurno _preguntaDe(Cosa c, LecturaCosa l, DateTime ahora) {
    final f = c.dia;
    final cuando = f == null ? '' : ' ${fechaDePago(f, ahora)}';
    ChipCorreccion chip(String t, [String? m]) =>
        ChipCorreccion(etiqueta: t, mensaje: m ?? t);
    final String q;
    final List<ChipCorreccion> chips;
    if (c.tipo == TipoCosa.pago) {
      final rep = c.pago?.repite;
      final cada = rep == null ? '' : ' ${rep.dicho}';
      final quien = c.titulo.startsWith(RegExp('Pago al? '))
          ? 'le pagas ${c.titulo.substring(5)}'
          : 'pagas de «${c.titulo}»';
      if (c.monto == null) {
        q = '¿Cuánto $quien${cuando.isEmpty ? cada : cuando}?';
        chips = [chip('No sé cuánto')];
      } else {
        q =
            '«${c.titulo}», ${l.falta!.split('. ').first}. ¿Qué día te toca pagarlo?';
        chips = rep?.frecuencia == Frecuencia.mensual
            ? [chip('El 1'), chip('El 15'), chip('Fin de mes'), chip('Hoy')]
            : rep?.frecuencia == Frecuencia.anual
            ? const []
            : [chip('Hoy'), chip('El viernes'), chip('El sábado')];
      }
    } else if (l.falta != null) {
      q = c.meta?.clase == ClaseMeta.ahorro
          ? '¿Cuánto quieres juntar en total${c.titulo == 'Ahorro' ? '' : ' para «${c.titulo}»'}?'
          : '«${c.titulo}»: ${l.falta![0].toLowerCase()}${l.falta!.substring(1)}.';
      chips = [chip('No la guardes')];
    } else if (l.dudaMeta) {
      q =
          '«${c.titulo}»${f == null ? '' : ', hasta$cuando'}: ¿es una meta o una tarea?';
      chips = [chip('Meta', 'es una meta'), chip('Tarea', 'es una tarea')];
    } else {
      q =
          '${c.meta?.clase == ClaseMeta.ahorro ? 'Meta de ahorro' : 'Meta'}: '
          '${c.titulo == 'Ahorro' ? '' : '${c.titulo}, '}${l.detalle}. ¿La guardo?';
      chips = [
        chip('Guardar meta'),
        chip('Es una tarea', 'es una tarea'),
        chip('No'),
      ];
    }
    return ChatTurno(
      respuesta: q,
      toolsUsadas: const [],
      tablasCambiadas: const [],
      correcciones: chips,
    );
  }

  static final _reSi = RegExp(
    r'^(?:(?:si|dale|ya|ok|okey|claro|listo|bueno|perfecto|guarda(?:r|la|lo)?|crea(?:la)?|correcto|exacto|asi|esta\s+bien|es\s+una\s+meta|una\s+meta|meta|la|esa|mi|como|por\s+favor|porfa)[\s,.!]*)+$',
  );
  static final _reNo = RegExp(
    r'^(?:no|nada|dejalo|dejala|olvidalo|cancela(?:lo|la)?|mejor\s+no|no\s+(?:la|lo)\s+guardes|no\s+gracias|ninguna?)[\s.!]*(?:gracias)?$',
  );
  static final _reNoSe = RegExp(
    r'^(?:(?:aun|todavia)\s+)?(?:no\s+(?:lo\s+)?se|ni\s+idea|depende|varia|despues|luego)\b',
  );
  static final _reTarea = RegExp(
    r'^(?:(?:no|mejor|es|como|una?|guardala|ponla|solo)[\s,]+)*(?:tarea|pendiente)[\s.]*$',
  );

  /// Contestó lo que se le preguntó de un pago o una meta.
  Future<ChatTurno> _resolverCosas(
    _EsperaCosas e,
    String respuesta,
    DateTime ahora,
  ) async {
    final g = _guardador!;
    final c = e.cola.first, resto = e.cola.sublist(1);
    final n = fechas.normFecha(respuesta).trim();
    final d = await _leerDatos();
    final l = g.leer(c, d);

    Future<ChatTurno> sigue(ChatTurno t) async =>
        resto.isEmpty ? t : _unir([t, await _atender(resto, ahora)]);

    if (_reTarea.hasMatch(n) || c.tipo == TipoCosa.pago && _reNoSe.hasMatch(n)) {
      final tarea = comoTareaDicha(c);
      final t = await _guardarCosa(g, tarea, d, ahora);
      final charla = _conversador;
      final r = memoria.ultimo(ahora: ahora);
      if (resto.isEmpty &&
          charla != null &&
          c.tipo == TipoCosa.meta &&
          r != null &&
          r.cuando == ahora &&
          t.tablasCambiadas.isNotEmpty) {
        return charla.empezar(
          tarea,
          esEvento: false,
          id: r.id,
          base: t,
          ahora: ahora,
        );
      }
      return sigue(t);
    }
    if (_reNo.hasMatch(n)) {
      return sigue(_turno('Listo, no guardé «${c.titulo}».'));
    }
    if (c.tipo == TipoCosa.meta &&
        l.falta == null &&
        (_reSi.hasMatch(n))) {
      return sigue(
        await _guardarCosa(g, c.copyWith(meta: c.meta?.sinDuda), d, ahora),
      );
    }
    final completa = completarDicho(c, respuesta, ahora);
    if (completa != null) return _atender([completa, ...resto], ahora);

    // Habla de otra cosa: se hace, y se le recuerda una vez lo pendiente.
    final otro = await _otraCosa(respuesta, ahora);
    if (_espera case final _EsperaCosas nueva) {
      _espera = _EsperaCosas([...nueva.cola, ...e.cola], yaRecordado: true);
      return otro;
    }
    if (e.yaRecordado ||
        _espera != null ||
        otro.opciones != null ||
        otro.respuesta.contains('¿')) {
      return _unir([
        otro,
        _noGuardada(
          c,
          '${e.cola.length == 1 ? '«${c.titulo}» sigue' : 'Lo otro sigue'} sin guardar; dímelo de nuevo cuando quieras.',
        ),
      ]);
    }
    _espera = _EsperaCosas(e.cola, yaRecordado: true);
    return _unir([otro, _preguntaDe(c, l, ahora)]);
  }

  /// Pregunta, orden o charla dicha sola: primero lo de siempre.
  Future<ChatTurno?> _conversarSola(Cosa c, String m, DateTime ahora) async {
    final t =
        (_creaAlgo(m, ahora) || _dichaAlReves(c, m, ahora)
            ? null
            : await _entender(m, ahora)) ??
        await _otraForma(c, ahora);
    if (t != null) return t;
    return switch (c.tipo) {
      TipoCosa.charla => _charlar(c),
      TipoCosa.orden => _ordenSinComando(c),
      _ => null,
    };
  }

  /// "qué gasté ayer" no puede acabar anotando un gasto.
  bool _creaAlgo(String m, DateTime ahora) {
    final n = registro.mejor(m, ahora)?.comando.nombre;
    return _crean.values.any((s) => s.contains(n));
  }

  /// "ya pagué la luz, táchala": manda el "táchala", no el "pagué".
  bool _dichaAlReves(Cosa c, String m, DateTime ahora) =>
      c.tipo == TipoCosa.orden &&
      registro.mejor(m, ahora)?.comando.nombre == 'tarea_dicha_hecha' &&
      leerOrdenDicha(c.texto) != null;

  /// "deshaz lo que acabas de guardar".
  static final _reDeshaz = RegExp(
    r'^(?:no[,\s]+)?(?:deshaz(?:lo)?|deshacer|(?:borra|quita|elimina|cancela|olvida)\s+(?:eso(?:\s+ultimo)?|lo\s+que\s+(?:acabas|guardaste|anotaste)))(?:\s+(?:lo\s+(?:ultimo(?:\s+que\b.*)?|que\b.*)|eso|la\s+ultima.*|el\s+ultimo.*|todo))?$',
  );

  Future<ChatTurno?> _deshacerDicho(String m, DateTime ahora) async {
    final n = fechas.normFecha(m).replaceAll(RegExp(r'[.!]'), '').trim();
    if (!_reDeshaz.hasMatch(n)) return null;
    if (_ultima?.deshacer.etiqueta == _enReloj) return _turno(_alarmaSigue);
    final u = _deshacible;
    if (u == null || ahora.difference(u.cuando).inMinutes.abs() > 10) {
      return _turno('No tengo nada recién guardado que deshacer.');
    }
    _deshacible = null;
    _ultima = null;
    return ChatTurno(
      respuesta: await u.deshacer.ejecutar(),
      toolsUsadas: const [],
      tablasCambiadas: u.tablas,
    );
  }

  Future<ChatTurno?> _otraForma(Cosa c, DateTime ahora) async {
    if (c.tipo == TipoCosa.orden) return _ordenar2(c, ahora);
    if (c.tipo != TipoCosa.pregunta) return null;
    final otra =
        otraFormaDePreguntar(c.texto) ??
        otraFormaDePreguntar(prepararDicho(c.texto, ahora));
    for (final f in [
      ?otra,
      ?preguntaPorTema(c.texto),
      ?preguntaPorTema(prepararDicho(c.texto, ahora)),
    ]) {
      final p = prepararFrase(f);
      if (_creaAlgo(p, ahora)) continue;
      final t = await _uno(p, ahora);
      if (t != null) return t;
    }
    return null;
  }

  Future<ChatTurno> _conversar(Cosa c, DateTime ahora) async {
    final m = prepararFrase(c.texto);
    final t =
        (_creaAlgo(m, ahora) || _dichaAlReves(c, m, ahora)
            ? null
            : await _uno(m, ahora)) ??
        await _otraForma(c, ahora);
    if (t != null) return t;
    if (c.tipo == TipoCosa.charla) return _charlar(c);
    if (c.tipo == TipoCosa.orden) {
      final o = _ordenSinComando(c);
      if (o != null) return o;
    }
    return _noGuardada(c, 'Lo de «${c.texto.trim()}» no lo entendí.');
  }

  /// Orden dicha al revés ("ya pagué la luz, táchala"): se busca primero en
  /// las tareas y si no, en la agenda, con los comandos que ya existen.
  Future<ChatTurno?> _ordenar2(Cosa c, DateTime ahora) async {
    final o = leerOrdenDicha(c.texto);
    if (o == null || o.que.isEmpty) return null;
    if (RegExp(r'^(?:gasto|ingreso|movimiento|alarma)\b').hasMatch(o.que))
      return null;
    final ts = (await _tareas.listar()).where((t) => !t.completada).toList();
    var hallo = buscarTareas(ts, o.que);
    if (hallo.isEmpty) hallo = buscarDifuso(ts, o.que, (t) => t.titulo);
    final esTarea = hallo.isNotEmpty || o.accion == AccionDicha.completar;
    String de(DateTime d) => 'el ${d.day} de ${_Asistente._mes[d.month - 1]}';
    final String frase;
    switch (o.accion) {
      case AccionDicha.completar:
        frase = 'completa la tarea ${o.que}';
      case AccionDicha.cancelar:
        frase = esTarea
            ? 'borra la tarea ${o.que}'
            : 'cancela el evento ${o.que}';
      case AccionDicha.mover:
        frase = esTarea
            ? 'mueve la tarea ${o.que} para ${o.cuando}'
            : 'mueve el evento ${o.que} para ${o.cuando}';
      case AccionDicha.aplazar:
        DateTime? desde;
        if (esTarea) {
          final v = hallo.first.venceEn;
          desde = v == null ? null : fechas.ahoraLima(v);
        } else {
          final es = await _guardador?.eventos.listar() ?? const <Evento>[];
          final e = buscarDifuso(es, o.que, (e) => e.titulo).firstOrNull;
          desde = e == null ? null : fechas.ahoraLima(e.iniciaEn);
        }
        if (desde == null)
          return _turno('No encontré «${o.que}» con fecha para correrlo.');
        final d = desde.add(o.por!);
        final hora = o.por!.inHours % 24 == 0 && o.por!.inMinutes % 60 == 0
            ? ''
            : ' a las ${d.hour}:${d.minute.toString().padLeft(2, '0')}';
        frase =
            'mueve ${esTarea ? 'la tarea' : 'el evento'} ${o.que} para ${de(d)}$hora';
    }
    return _uno(prepararFrase(frase), ahora);
  }

  /// Órdenes que se entienden pero que todavía no se hacen por frase: se dice
  /// dónde, en vez de «no entendí».
  ChatTurno? _ordenSinComando(Cosa c) {
    final n = fechas.normFecha(c.texto);
    if (RegExp(r'\b(?:alarma|despertador|suenes)\b').hasMatch(n)) {
      const donde =
          'Las alarmas las apagas en el Reloj del teléfono o en Sueño: desde aquí solo puedo ponerlas.';
      if (RegExp(r'^(?:cambia|mueve|modifica|corrige)').hasMatch(n)) {
        _espera = const _EsperaUnaHora('alarma');
        return _turno('$donde ¿A qué hora te pongo la nueva?');
      }
      return _turno(
        donde,
      );
    }
    if (RegExp(
      r'\b(?:gasto|ingreso|movimiento)\b|\bme\s+equivoque\b.*\d|\bno\s+(?:fue|fueron|era|eran)\s+\d',
    ).hasMatch(n)) {
      return _turno(
        'Ese movimiento lo cambias o borras tocándolo en Plata. Si es el último que anotaste, dime «borra el último».',
      );
    }
    return null;
  }

  ChatTurno _charlar(Cosa c) {
    final n = fechas.normFecha(c.texto);
    final control = controlDicho(n);
    if (control != null) {
      return _turno(switch (control) {
        Control.repetir => _loQueDije ?? 'Todavía no te dije nada.',
        Control.bajar ||
        Control.subir => 'El volumen lo cambias con los botones del teléfono.',
        Control.despacio =>
          'La velocidad de mi voz la cambias en Ajustes, en la voz de Matix.',
        Control.parar => 'Listo.',
        Control.seguir => 'Te escucho.',
        Control.dormir => 'Descansa.',
      });
    }
    if (RegExp(
      r'\b(?:gracias|genial|bacan|chevere|crack|maximo|perfecto|excelente|buenazo)\b',
    ).hasMatch(n)) {
      return _turno('De nada, para eso estoy.');
    }
    if (RegExp(r'^(?:hola|buen|oye|que\s+tal|holi)').hasMatch(n)) {
      return _turno('Hola. Dime qué anotamos.');
    }
    final triste = ComandosCharla.pareceBajon(n);
    return ChatTurno(
      respuesta: triste
          ? 'Lamento que estés así. Vamos de a pocos, una cosa a la vez.'
          : 'Te leo.',
      toolsUsadas: const [],
      tablasCambiadas: const [],
      correcciones: [
        if (n.split(' ').length > 3)
          ChipCorreccion(
            etiqueta: 'Guardarlo como apunte',
            mensaje: 'anota: ${c.texto}',
          ),
      ],
    );
  }
}
