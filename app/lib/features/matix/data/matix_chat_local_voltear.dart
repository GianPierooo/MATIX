part of 'matix_chat_local.dart';

/// Una deuda que el chat acaba de guardar, por si estaba al revés.
class _DeudaReciente {
  _DeudaReciente(this.cosa, this.orden, this.cuando);
  final Cosa cosa;
  final OrdenDeuda orden;
  final DateTime cuando;
  late final DeshacerAccion deshacer;
  bool quitada = false;
}

/// Una de las que pudo querer voltear: en la tarjeta ([i]) o ya guardada.
typedef _Volteable = ({Cosa cosa, OrdenDeuda orden, int? i, _DeudaReciente? guardada});

/// Falta un "sí" o cuál de las deudas está al revés.
class _EsperaVoltear extends _Espera {
  const _EsperaVoltear(this.lado, this.cuales);
  final LadoDicho lado;
  final List<_Volteable> cuales;
}

/// "Es al revés, ella me debe a mí" sobre lo recién anotado.
extension _Voltear on MatixChatLocal {
  static String _diceDeuda(OrdenDeuda o) {
    final m = montoSoles(o.monto ?? 0);
    return o.direccion == DireccionDeuda.debo
        ? 'le debes $m a ${o.persona}'
        : '${o.persona} te debe $m';
  }

  /// Recuerda la deuda recién guardada; si la deshacen, la olvida.
  ChatTurno _recordarDeuda(Cosa c, ChatTurno t) {
    final o = c.orden(), u = t.deshacer;
    if (u == null ||
        o == null ||
        o.accion != AccionDeuda.prestamo ||
        o.direccion == null ||
        o.persona.isEmpty ||
        o.monto == null ||
        // Solo le puso el día a una que ya estaba.
        t.respuesta.startsWith('Ya la tenía')) {
      return t;
    }
    final r = _DeudaReciente(c, o, _reloj());
    r.deshacer = DeshacerAccion(
      etiqueta: u.etiqueta,
      partes: u.partes,
      ejecutar: () async {
        if (r.quitada) return 'Esa ya la había quitado.';
        final dice = await u.ejecutar();
        r.quitada = true;
        return dice;
      },
    );
    _deudasRecientes = [..._deudasRecientes, r];
    return ChatTurno(
      respuesta: t.respuesta,
      toolsUsadas: t.toolsUsadas,
      tablasCambiadas: t.tablasCambiadas,
      opciones: t.opciones,
      guardado: t.guardado,
      navegacion: t.navegacion,
      tarjetas: t.tarjetas,
      correcciones: t.correcciones,
      deshacer: r.deshacer,
    );
  }

  /// null = no es eso, que siga su camino.
  Future<ChatTurno?> _voltearDeudas(String dicho, DateTime ahora) async {
    if (_guardador == null) return null;
    final frase = prepararDicho(dicho, ahora);
    final enTarjeta = <_Volteable>[
      for (final (i, c) in (_porConfirmar.actual?.cosas ?? const <Cosa>[]).indexed)
        if (c.tipo == TipoCosa.deuda && c.reparto == null)
          if (c.orden() case final o?
              when o.accion == AccionDeuda.prestamo && o.direccion != null && o.persona.isNotEmpty)
            (cosa: c, orden: o, i: i, guardada: null),
    ];
    _deudasRecientes = [
      for (final r in _deudasRecientes)
        if (!r.quitada && ahora.difference(r.cuando).inMinutes.abs() <= 10) r,
    ];
    final guardadas = <_Volteable>[
      for (final r in _deudasRecientes) (cosa: r.cosa, orden: r.orden, i: null, guardada: r),
    ];
    final todas = [...enTarjeta, ...guardadas];
    final personas = <String>[];
    for (final v in todas) {
      if (!personas.any((p) => clavePersona(p) == clavePersona(v.orden.persona))) {
        personas.add(v.orden.persona);
      }
    }
    final ls = leerLados(frase, personas);
    if (ls == null) return null;
    if (todas.isEmpty) {
      final l = ls.first;
      return _porConfirmar.actual != null ||
              (_conversador?.abierta ?? false) ||
              !l.alReves && (l.solo || l.niega)
          ? null
          : _turno(
              'No tengo ninguna deuda recién anotada aquí. Si es una nueva, dime '
              'quién le debe a quién y cuánto.',
            );
    }
    final cambios = <(LadoDicho, _Volteable)>[];
    for (final l in ls) {
      final cual = l.cual;
      bool es(_Volteable v) =>
          cual == null || clavePersona(v.orden.persona) == clavePersona(personas[cual]);
      final suyas = enTarjeta.any(es) ? enTarjeta.where(es) : guardadas.where(es);
      final cuales = suyas.toList();
      if (l.solo) {
        // Sin "no" ni "al revés": con nombre y monto es otra deuda, y si dice
        // lo mismo no corrige nada.
        if (l.monto == null &&
            cuales.length == 1 &&
            cuales.single.orden.direccion == l.lado) {
          final dice = 'Así lo tengo: ${_diceDeuda(cuales.single.orden)}.';
          return cuales.single.i == null ? _turno(dice) : _preguntarTarjeta(dice);
        }
        if (cual != null && l.monto != null ||
            cuales.every((v) => v.orden.direccion == l.lado && (l.monto ?? v.orden.monto) == v.orden.monto)) {
          return null;
        }
      }
      if (cuales.length > 1) {
        return _preguntarVoltear(l, cuales, '¿Cuál es la que está al revés?');
      }
      final v = cuales.single, ya = l.lado == v.orden.direccion;
      if (ya && (l.alReves || l.niega)) {
        return _preguntarVoltear(
          l,
          cuales,
          l.niega
              ? 'Tengo que ${_diceDeuda(v.orden)}. ¿Es al revés?'
              : 'Así lo tengo ahora: ${_diceDeuda(v.orden)}. ¿Lo volteo?',
        );
      }
      if (ya && (l.monto ?? v.orden.monto) == v.orden.monto) {
        // "No, Rosa me debe a mí": eso ya dice.
        final dice = 'Así lo tengo: ${_diceDeuda(v.orden)}.';
        return v.i == null ? _turno(dice) : _preguntarTarjeta(dice);
      }
      cambios.add((l, v));
    }
    ChatTurno? t;
    for (final (l, v) in cambios) {
      final otro = await _voltearUna(v, l.lado, l.monto, ahora);
      t = t == null ? otro : _unir([t, otro]);
    }
    return t;
  }

  ChatTurno _preguntarVoltear(LadoDicho l, List<_Volteable> cuales, String q) {
    _espera = _EsperaVoltear(l, cuales);
    return _turno(
      q,
      opciones: BloqueOpciones(
        pregunta: q,
        opciones: cuales.length == 1
            ? const ['Sí, al revés', 'No, está bien']
            : [
                for (final v in cuales) _opcion(v),
                'Ninguna',
              ],
        tipo: 'seleccion_unica',
      ),
    );
  }

  static String _opcion(_Volteable v) {
    final d = _diceDeuda(v.orden);
    return '${d[0].toUpperCase()}${d.substring(1)}';
  }

  Future<ChatTurno?> _responderVoltear(_EsperaVoltear e, String respuesta, DateTime ahora) async {
    final n = fechas.normFecha(respuesta).replaceAll(RegExp(r'[.,!¿?]'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
    if (RegExp(r'^(?:no(?:\s+(?:esta|asi)\s+(?:esta\s+)?bien)?|ninguna|nada|dejal[oa](?:\s+asi)?|esta\s+bien(?:\s+asi)?|asi\s+esta\s+bien)$').hasMatch(n)) {
      return _porConfirmar.actual == null
          ? _turno('Listo, lo dejo como está.')
          : _preguntarTarjeta('Listo, lo dejo como está.');
    }
    _Volteable? v;
    if (e.cuales.length == 1) {
      if (RegExp(r'^(?:si|dale|ya|claro|correcto|exacto|aja|ok)?(?:\s*(?:es|esta|voltea(?:lo|la)?|al\s+reves|por\s+favor|porfa))*$').hasMatch(n)) {
        v = e.cuales.single;
      }
    } else {
      final de = [
        for (final x in e.cuales)
          if (n == fechas.normFecha(_opcion(x))) x,
      ];
      final nombradas = [
        for (final x in e.cuales)
          if (RegExp('(?<![a-z])${RegExp.escape(clavePersona(x.orden.persona))}(?![a-z])').hasMatch(n)) x,
      ];
      if (de.length == 1) {
        v = de.single;
      } else if (nombradas.length == 1 && n.split(' ').length <= 8) {
        v = nombradas.single;
      }
    }
    if (v == null) return null;
    final otro = elOtroLado(v.orden.direccion!);
    return _voltearUna(v, otro, e.lado.monto, ahora);
  }

  Future<ChatTurno> _voltearUna(_Volteable v, DireccionDeuda? lado, double? monto, DateTime ahora) async {
    final hoy = DateTime.utc(ahora.year, ahora.month, ahora.day);
    final c = voltear(v.cosa, v.orden, hoy, lado: lado, monto: monto);
    final g = v.guardada;
    if (g == null) {
      final i = _porConfirmar.actual?.cosas.indexWhere((x) => identical(x, v.cosa)) ?? -1;
      if (i < 0) return _turno('Esa ya no está en la tarjeta, así que no cambié nada.');
      await _porConfirmar.cambiar(i, c);
      return _preguntarTarjeta('Lo cambié, falta guardarlo.');
    }
    if (g.quitada) return _turno('Esa ya la había quitado, así que no cambié nada.');
    try {
      await g.deshacer.ejecutar();
    } catch (_) {}
    if (!g.quitada) {
      return _turno('No pude cambiarla ahorita (¿sin internet?). Quedó como estaba.');
    }
    _ultima = null;
    _deshacible = null;
    final ChatTurno t;
    if (await _confirma()) {
      t = await _mostrarTarjeta(c.texto, [c]);
    } else {
      t = await _anotarDeuda(c);
      _paraDeshacer(t, ahora);
    }
    return ChatTurno(
      respuesta: 'Quité la que estaba al revés. ${t.respuesta}',
      enPantalla: t.enPantalla == null ? null : 'Quité la que estaba al revés. ${t.enPantalla}',
      toolsUsadas: t.toolsUsadas,
      tablasCambiadas: {'fin_deudas', ...t.tablasCambiadas}.toList(),
      correcciones: t.correcciones,
      deshacer: t.deshacer,
    );
  }

  // ── Alarmas ──────────────────────────────────────────────────────────────

  static const _despierta = r'(?:me\s+)?(?:levantes|despiertes)(?:\s+mas)?';
  static const _alarma =
      r'(?:(?:que|suene|todas|toda|la|las|el|los|esa|esas|ese|esta|mi|mis|otra|de)\s+)*(?:alarmas?|despertador(?:es)?)(?![a-z])';

  /// "[porque…] quita la alarma [de las 6]". 1: lo de antes; 2: lo de después.
  static final _quitaAlarma = RegExp(
    r'^(.*?)(?<![a-z])(?:(?:quita|borra|elimina|cancela|apaga|desactiva|saca|anula|deshaz|deten|para|desprograma)(?:r|me|la|las|mela|melas|rme|rla|rlas)?'
    r'|olvidate\s+de|deshazte\s+de|olvida|sin|(?:ya\s+)?no\s+suene|(?:ya\s+)?no\s+(?:quiero|necesito|va|pongas|hace\s+falta))\s+'
    '$_alarma(.*)\$',
  );

  /// "La alarma de las 6 ya no la necesito", "esa alarma ya no va, bórrala".
  static final _alarmaYaNo = RegExp(
    '^(.*?)$_alarma(.*?)'
    r'(?:ya\s+no\s+(?:(?:la|lo|las)\s+)?(?:quiero|necesito|va|hace\s+falta|me\s+sirve)|(?:quita|borra|elimina|cancela|apaga|desactiva|saca|anula)(?:me)?l[ao]s?)(?![a-z])(?:\s+(?:ya|quitala|borrala|apagala|cancelala|sacala|porfa|por\s+favor|gracias|nomas))*$',
  );

  /// Solo tras pedir una alarma: "cancelaron el vuelo así que apágala".
  static final _quitala = RegExp(
    r'^(?:(?:[a-z]+\s+){0,8})(?:(?:quita|borra|cancela|apaga|desactiva|elimina|anula|saca)(?:me)?l[ao]|(?:quita|borra|cancela|apaga|desactiva|elimina|anula|saca)\s+la\s+de\s+las?\s+[\d:]+|ya\s+no\s+la\s+(?:quiero|necesito))(?:\s+(?:ya|no|porfa|por\s+favor|nomas|mejor|gracias))*$',
  );
  static final _yPonOtra = RegExp(
    r'(?<![a-z])(?:y|pero|mejor)\s+(?:pon|ponme|ponla|dejame)\s+(?:(?:otra|una|la)\s+)?((?:para\s+|manana\s+)*a\s+las?\s+\d.*)$',
  );
  static final _noDespiertes = RegExp(
    r'^(?:(?:ay|ah|oye|ya|mejor|porfa|pero|bueno|pucha|que|matix|no)\s+)*no\s+me\s+(?:levantes|despiertes)(?:\s+(?:ya|mas|porfa|por\s+favor|nomas|mejor|gracias|manana|hoy|temprano))*$',
  );

  /// Lo que puede ir antes de pedirlo: llamados y el porqué ("ya no viajo").
  static final _antesDeQuitar = RegExp(
    r'^(?:(?:ay|ah|oye|matix|pucha|ya|mejor|por\s+favor|porfa|porfis|entonces|bueno|pero|que|ok|eh|este|perdon|sabes|mira|me|puedes|podrias|ayudame\s+a|me\s+arrepenti|al\s+final|dejal[oa]|quiero|necesito|y|asi\s+que'
    '|(?:no\\s+hace\\s+falta\\s+que\\s+|(?:ya\\s+)?no\\s+)$_despierta'
    r'|cambie\s+de\s+(?:idea|opinion|planes)|(?:manana|hoy|pasado\s+manana|el\s+[a-z]+)?\s*(?:ya\s+)?no\s+(?:viajo|madrugo|trabajo|salgo|voy|hay\s+clases?|tengo\s+(?:clases?|trabajo|que\s+(?:madrugar|viajar|levantarme(?:\s+temprano)?))|voy\s+a\s+(?:madrugar|viajar|levantarme(?:\s+temprano)?|dormir(?:\s+siesta)?|ir))'
    r'|(?:manana|hoy)\s+(?:es\s+(?:feriado|mi\s+dia\s+libre)|descanso)|manana|no)(?![a-z])\s*)*$',
  );
  static final _otraAlarma = RegExp(
    r'(?<![a-z])(?:carro|auto|moto|casa|tienda|local|oficina|vecin[oa]s?|incendios?|humo|cocina|recuerdame|recordar|compr[aeo]r?|gaste|pague|anota|tengo|(?:y|pero|mejor)\s+(?!\d|media|cuarto|ya|no|gracias|listo)[a-z]+|mejor\s+\d)(?![a-z])',
  );

  /// "Quita la alarma": el Reloj no deja saber cuál se apagó, así que se abre
  /// y se dice. null = no es eso.
  Future<ChatTurno?> _quitarAlarma(String dicho, DateTime ahora) async {
    if (_guardador == null) return null;
    final n = fechas.normFecha(prepararDicho(dicho, ahora))
        .replaceAll(RegExp(r'[.,!¿?;]+(?!\d)'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    final m = _quitaAlarma.firstMatch(n) ?? _alarmaYaNo.firstMatch(n);
    // "…y pon otra a las 7": la nueva sí se pone.
    final otra = m == null || !_antesDeQuitar.hasMatch(m[1]!.trim()) ? null : _yPonOtra.firstMatch(m[2]!);
    if (otra != null) {
      final nueva = await _enviar('pon alarma ${otra[1]}', const [], null);
      return _unir([nueva, await _abrirReloj()]);
    }
    final u = _ultima;
    final reciente = u != null &&
        u.cosa.tipo == TipoCosa.alarma &&
        ahora.difference(u.cuando).inMinutes.abs() <= 10;
    if (m == null) {
      final pide = _noDespiertes.hasMatch(n) ||
          reciente && _quitala.hasMatch(n) && !_otraAlarma.hasMatch(n);
      if (!pide) return null;
    } else if (dicho.contains(RegExp('[¿?]')) && !n.contains(RegExp('pued|podr')) ||
        !_antesDeQuitar.hasMatch(m[1]!.trim()) ||
        _otraAlarma.hasMatch(m[2]!) ||
        // "…la alarma comprar pan": lo demás no se pierde callado.
        !RegExp(r'^(?:$|de|del|que|ya|por|porfa|porfis|para|manana|hoy|no|nomas|esa|a|gracias|mejor|me|temprano|porque|pues|causa|oe|ahora|ahorita|matix|todas|todos|es|mia|mio)(?![a-z])').hasMatch(m[2]!.trim()) ||
        m[2]!.trim().split(' ').length > 12) {
      return null;
    }
    // Era para otro día y quedó como aviso de Matix: ese sí se quita.
    if (reciente &&
        u.deshacer.etiqueta != _Cosas._enReloj &&
        !RegExp(r'\d|lunes|martes|miercoles|jueves|viernes|sabado|domingo|todas').hasMatch(m?[2] ?? '')) {
      final dice = await u.deshacer.ejecutar();
      _ultima = null;
      _deshacible = null;
      return ChatTurno(respuesta: dice, toolsUsadas: const [], tablasCambiadas: const ['tareas']);
    }
    return _abrirReloj();
  }

  Future<ChatTurno> _abrirReloj({String y = ''}) async {
    final abrio = await _guardador?.abrirReloj?.call() ?? false;
    var aviso = false;
    try {
      aviso = (await _tareas.listar()).any((t) => !t.completada && t.titulo == 'Levantarme');
    } catch (_) {}
    return ChatTurno(
      respuesta: [
        abrio
            ? 'No puedo quitar alarmas desde aquí, así que te abrí el Reloj: apágala ahí.'
            : 'No puedo quitar alarmas desde aquí: sigue puesta. Apágala en el Reloj del teléfono.',
        'Si es la de Sueño, se apaga en Sueño.',
        if (aviso) 'También tienes un aviso mío para levantarte, en Tareas.',
        if (y.isNotEmpty) y,
      ].join(' '),
      toolsUsadas: [if (abrio) 'abrir_reloj'],
      tablasCambiadas: const [],
      correcciones: [
        if (aviso)
          const ChipCorreccion(
            etiqueta: 'Quitar el aviso',
            mensaje: 'borra la tarea Levantarme',
          ),
      ],
    );
  }
}
