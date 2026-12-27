part of 'matix_chat_local.dart';

/// Lo último que dijo, para poder cambiarle una palabra después.
class _Dicha {
  _Dicha(this.oida, this.aplicado, this.cuando);

  /// Como llegó del teléfono.
  final String oida;

  /// Con lo aprendido encima.
  final Aplicado aplicado;
  final DateTime cuando;

  /// Lo que dejó guardado o en la tarjeta.
  DeshacerAccion? deshacer;
  List<Cosa> enTarjeta = const [];

  /// Guardó algo que no se sabe deshacer: ya no se rehace.
  bool fijo = false;
}

/// Las palabras que el teléfono le oye mal: cambiarlas, aprenderlas y
/// olvidarlas hablando (asistente/aprendizaje/palabras.dart).
extension _Palabras on MatixChatLocal {
  Future<ChatTurno> _conLoQueOye(
    String mensaje,
    List<String> imagenes,
    String? documento,
  ) async {
    final repo = _aprendizaje;
    if (repo == null ||
        imagenes.isNotEmpty ||
        (documento?.isNotEmpty ?? false) ||
        mensaje == MatixChatLocal.guardarTarjeta ||
        mensaje == MatixChatLocal.cancelarTarjeta) {
      return _seguirDicha(mensaje, imagenes, documento);
    }
    await repo.preparar().catchError((_) {});
    final ahora = _reloj();
    final suyos = (await _leerDatos()).propios;
    var antes = _dichaAntes;
    if (antes != null && ahora.difference(antes.cuando).inMinutes.abs() > 10) {
      antes = _dichaAntes = null;
    }
    final leccion = leccionDe(
      mensaje,
      anterior: antes?.aplicado.texto,
      aplicadas: antes?.aplicado.cambios ?? const [],
      sabidas: palabrasDe(repo),
      suyos: suyos,
    );
    final reciente = _recienAprendida;
    _recienAprendida = null;
    switch (leccion) {
      case Ensena(:final palabra):
        aprenderPalabras([palabra], repo, ensenada: true);
        _recienAprendida = palabra;
        // Con la pausa puesta se guarda, pero no se usa: no se dice "Listo".
        if (repo.enPausa()) {
          return _turno(
            'Guardé que «${palabra.oida}» es «${palabra.es}», pero todavía no '
            'lo uso: tienes en pausa lo que aprendo del chat. Lo usaré cuando '
            'toques Reanudar en «Lo que Matix sabe de ti».',
          );
        }
        return _turno(
          'Listo: cuando digas «${palabra.oida}», entiendo «${palabra.es}». '
          'Para quitarlo dime «olvida eso».',
        );
      case Olvida(:final cual):
        final p = cual == null
            ? reciente ??
                  (RegExp('cambi|corrij|reempl').hasMatch(mensaje)
                      ? antes?.aplicado.cambios.firstOrNull?.palabra
                      : null) ??
                  // Sin nada recién guardado, "eso" es lo que aprendió.
                  (_deshacible == null && _porConfirmar.actual == null
                      ? ultimaDe(repo)
                      : null)
            : palabrasDe(repo).where((p) => p.oida == cual).firstOrNull;
        if (p != null) {
          olvidarPalabra(p, repo);
          final listo = 'Listo, ya no cambio «${p.oida}» por «${p.es}».';
          final mal =
              antes?.aplicado.cambios.any((c) => c.palabra.oida == p.oida) ??
              false;
          if (!mal) return _turno(listo);
          final t = await _rehacer(antes!, antes.oida);
          return t == null ? _turno(listo) : _conNota(t, listo);
        }
      case Corrige(:final palabra, :final ensenada):
        final nueva = conCorreccion(antes!.aplicado.texto, leccion);
        if (nueva != antes.aplicado.texto) {
          if (palabra != null) {
            aprenderPalabras([palabra], repo, ensenada: ensenada);
            _recienAprendida = palabra;
          }
          final sabe =
              palabra != null &&
              palabrasDe(repo).any((p) => p.oida == palabra.oida && p.segura);
          final aviso = sabe
              ? 'Corregido. Desde ahora, si oigo «${palabra.oida}» entiendo '
                    '«${palabra.es}».'
              : palabra != null && ensenada && repo.enPausa()
              ? 'Corregido. Lo de «${palabra.oida}» lo usaré cuando quites la '
                    'pausa de lo que aprendo del chat.'
              : 'Corregido.';
          final t = await _rehacer(antes, nueva);
          return t == null
              ? _turno(
                  'Eso ya quedó guardado y no puedo cambiarlo desde aquí: '
                  'tócalo en su pantalla.',
                )
              : _conNota(t, aviso);
        }
      case null:
    }
    final n = fechas.normFecha(mensaje).trim();
    if (antes != null && _Cosas._reDeshaz.hasMatch(n)) {
      // Lo deshizo: quizá la palabra cambiada tuvo la culpa.
      for (final c in antes.aplicado.cambios) {
        dudarPalabra(c.palabra, repo);
      }
    }
    if (_chips.contains(mensaje) || await _buscarAtajo(mensaje) != null) {
      return _seguirDicha(mensaje, imagenes, documento);
    }
    // No le hizo caso a la sugerencia: quizá sí quiso decir eso.
    // Si empieza por "no" o "era", quizá la corrigió de un modo que no entendí.
    if (!RegExp(r'^(?:no|era|es|dije|te|se|otra|ya|si)\b').hasMatch(n)) {
      for (final p in antes?.aplicado.sugeridas ?? const <Palabra>[]) {
        dudarPalabra(p, repo);
      }
      antes?.aplicado.sugeridas.clear();
    }
    return _decir(
      mensaje,
      conPalabras(mensaje, palabrasDe(repo), suyos: suyos),
    );
  }

  /// Atiende la frase y recuerda qué dejó.
  Future<ChatTurno> _decir(String oida, Aplicado a) async {
    await _porConfirmar.cargar();
    final tenia = [...?_porConfirmar.actual?.cosas];
    final deshacia = _deshacible?.deshacer;
    final previa = _dichaAntes;
    _palabrasCambiadas = a.cambios.isNotEmpty;
    _parejos = null;
    final ChatTurno t;
    try {
      t = await _enviar(a.texto, const [], null);
    } finally {
      _palabrasCambiadas = false;
    }
    final hay = [...?_porConfirmar.actual?.cosas];
    final nuevas = [
      for (final c in hay)
        if (!tenia.any((x) => identical(x, c))) c,
    ];
    final hizo = _deshacible?.deshacer;
    final nuevo = hizo != null && !identical(hizo, deshacia);
    if (previa != null && tenia.isNotEmpty && hay.length <= tenia.length) {
      // Contestó la tarjeta ("sí", "son 60"): lo dicho sigue siendo aquello.
      previa.enTarjeta = hay;
      if (nuevo) previa.deshacer = hizo;
    } else {
      _dichaAntes = _Dicha(oida, a, _reloj())
        ..deshacer = nuevo ? hizo : null
        ..enTarjeta = nuevas
        ..fijo = !nuevo && t.tablasCambiadas.isNotEmpty;
    }
    final aviso = avisoPalabras(a.cambios);
    final quiza = a.sugeridas.firstOrNull;
    final dos = quiza == null ? _parejos : null;
    return _conNota(
      t,
      aviso,
      despues: dos != null
          ? 'Oí «${dos.oida}»: ¿era ${dos.cuales.join(' o ')}?'
          : quiza == null
          ? null
          : 'Oí «${quiza.oida}». Si era «${quiza.es}», tócalo abajo.',
      chips: [
        if (quiza != null)
          ChipCorreccion(
            etiqueta: 'Era ${quiza.es}',
            mensaje: 'quise decir ${quiza.es}',
          ),
        for (final n in dos?.cuales ?? const <String>[])
          ChipCorreccion(etiqueta: 'Era $n', mensaje: 'quise decir $n'),
      ],
    );
  }

  /// Lo mismo, dicho bien: quita lo que quedó y lo vuelve a leer.
  Future<ChatTurno?> _rehacer(_Dicha antes, String frase) async {
    if (antes.fijo) return null;
    final u = antes.deshacer;
    if (u != null) {
      if (!identical(u, _deshacible?.deshacer)) return null;
      await u.ejecutar();
      _deshacible = null;
    }
    if (antes.enTarjeta.isNotEmpty) await _porConfirmar.sacar(antes.enTarjeta);
    if (_porConfirmar.actual?.cosas.isEmpty ?? false) {
      await _porConfirmar.quitar();
    }
    await _conversador?.cerrar();
    _ultima = null;
    _espera = null;
    _dichaAntes = null;
    return _decir(
      frase,
      (texto: frase, cambios: <Cambio>[], sugeridas: <Palabra>[]),
    );
  }

  Future<ChatTurno> _seguirDicha(
    String mensaje,
    List<String> imagenes,
    String? documento,
  ) async {
    final deshacia = _deshacible?.deshacer;
    final t = await _enviar(mensaje, imagenes, documento);
    final hizo = _deshacible?.deshacer;
    if (hizo != null && !identical(hizo, deshacia)) {
      _dichaAntes
        ?..deshacer = hizo
        ..enTarjeta = const [];
    }
    return t;
  }

  ChatTurno _conNota(
    ChatTurno t,
    String? antes, {
    String? despues,
    List<ChipCorreccion> chips = const [],
  }) {
    if (antes == null && despues == null) return t;
    String con(String s) => [?antes, s, ?despues].join(' ');
    return ChatTurno(
      respuesta: con(t.respuesta),
      enPantalla: t.enPantalla == null ? null : con(t.enPantalla!),
      toolsUsadas: t.toolsUsadas,
      tablasCambiadas: t.tablasCambiadas,
      navegacion: t.navegacion,
      modoActivo: t.modoActivo,
      opciones: t.opciones,
      guardado: t.guardado,
      tarjetas: t.tarjetas,
      correcciones: [...t.correcciones, ...chips],
      deshacer: t.deshacer,
      noEntendido: t.noEntendido,
    );
  }
}
