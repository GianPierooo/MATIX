import '../../../core/comandos/fechas_es.dart';
import '../../asistente/registro/comando_matix.dart';
import '../../matix/data/extension_chat_local.dart';
import '../../matix/data/matix_chat_repository.dart';
import '../data/nutricion_repository.dart';
import '../domain/alimento.dart';
import '../domain/busqueda.dart';
import '../domain/comandos_nutricion.dart';
import '../domain/guardada.dart';
import '../domain/perfil.dart';
import '../domain/registro.dart';
import '../domain/resumen_dia.dart';

/// Nutrición en el chat local de Matix (fase N2, sin IA): registrar comida,
/// agua y peso, y preguntar cómo vas, por texto o por voz.
///
/// Nunca adivina: si un alimento calza con varios del catálogo pregunta con
/// opciones; si no está, lo dice y sugiere el registro rápido.
class NutricionChat implements ExtensionConComandos {
  NutricionChat({
    required NutricionRepository repo,
    DateTime Function()? relojUtc,
  }) : _repo = repo,
       _reloj = relojUtc ?? (() => DateTime.now().toUtc());

  final NutricionRepository _repo;
  final DateTime Function() _reloj;
  List<Alimento>? _catalogo;
  _Pendiente? _pendiente;

  static const tablasComida = ['nutri_registros'];

  @override
  String get ayuda =>
      'para tu comida: «almorcé lomo saltado», «desayuné 2 '
      'panes con palta», «cené lo mismo que ayer», «tomé 2 vasos de agua», '
      '«peso 63,5» o «cuánto llevo hoy».';

  Future<List<Alimento>> _cat() async => _catalogo ??= await _repo.catalogo();

  /// Lo que se responde si la base no contesta (casi siempre, sin internet).
  /// Nunca se lanza el error: el chat lo mostraría con "Reintentar" y, si lo
  /// que falló fue la lectura de después de guardar, reintentar duplicaba
  /// el registro.
  static const sinConexion =
      'No pude guardarlo ahorita (¿sin internet?). Inténtalo de nuevo en un '
      'rato o regístralo desde Nutrición.';

  /// ¿Dejó una pregunta abierta (elegir alimento, porción...)?
  bool get esperaRespuesta => _pendiente != null;

  /// Qué comando de comida reconoce la frase (puro). Superconjunto de
  /// [intentar]: aún puede declinar si ningún alimento existe.
  static String? reconocer(String mensaje) =>
      switch (detectarNutricion(mensaje)) {
        OrdenComer() => 'comida_registrar',
        OrdenAgua() => 'comida_agua',
        OrdenPeso() => 'comida_peso',
        OrdenConsulta() => 'comida_consultar',
        null => null,
      };

  @override
  List<ComandoMatix> comandos({required int prioridad}) {
    Future<ChatTurno?> h(Reconocimiento r, ContextoComando c) =>
        intentar(c.mensaje);
    Reconocedor si(String nombre) =>
        (m, _) => reconocer(m) == nombre ? Reconocimiento(nombre) : null;
    ComandoMatix cmd(
      String nombre,
      String descripcion,
      Reconocedor rec, {
      List<String> verbos = const [],
      List<String> sustantivos = const [],
      List<String> entidades = const [],
      List<String> tablas = const [],
      List<String> ejemplos = const [],
    }) => ComandoMatix(
      nombre: nombre,
      dominio: 'comida',
      descripcion: descripcion,
      riesgo: Riesgo.segura,
      reconocer: rec,
      handler: h,
      verbos: verbos,
      sustantivos: sustantivos,
      entidades: entidades,
      tablas: tablas,
      ejemplos: ejemplos,
      prioridad: prioridad,
      grupo: 'comida',
    );
    return [
      cmd(
        'comida_responder',
        'Responde la pregunta abierta de comida.',
        (m, _) =>
            esperaRespuesta ? const Reconocimiento('comida_responder') : null,
      ),
      cmd(
        'comida_registrar',
        'Registra lo que comió (o lo mismo que ayer).',
        si('comida_registrar'),
        verbos: ['comi', 'almorce', 'desayune', 'cene', 'tome'],
        sustantivos: ['desayuno', 'almuerzo', 'cena', 'snack'],
        entidades: ['alimento', 'cantidad', 'comida'],
        tablas: ['nutri_registros'],
        ejemplos: ['almorcé lomo saltado', 'desayuné pan con palta'],
      ),
      cmd(
        'comida_agua',
        'Suma agua tomada.',
        si('comida_agua'),
        verbos: ['tome'],
        sustantivos: ['agua', 'vaso'],
        entidades: ['cantidad'],
        tablas: ['nutri_agua'],
        ejemplos: ['tomé 2 vasos de agua'],
      ),
      cmd(
        'comida_peso',
        'Anota el peso de hoy.',
        si('comida_peso'),
        verbos: ['peso', 'pese'],
        sustantivos: ['kilos', 'kg'],
        entidades: ['cantidad'],
        tablas: ['nutri_pesos'],
        ejemplos: ['peso 72.5 kilos'],
      ),
      cmd(
        'comida_consultar',
        'Cómo va el día de comida y agua.',
        si('comida_consultar'),
        sustantivos: ['comida', 'kcal', 'calorias'],
        ejemplos: ['qué comí hoy'],
      ),
    ];
  }

  @override
  Future<ChatTurno?> intentar(String mensaje) async {
    try {
      final p = _pendiente;
      _pendiente = null;
      if (p != null) {
        final r = await _resolverPendiente(p, mensaje);
        if (r != null) return r;
      }
      final orden = detectarNutricion(mensaje);
      if (orden == null) return null;
      final ahora = _reloj();
      return switch (orden) {
        OrdenComer() => await _comer(orden, ahora),
        OrdenAgua() => await _agua(orden, ahora),
        OrdenPeso() => await _peso(orden, ahora),
        OrdenConsulta() => await _consulta(ahora),
      };
    } catch (_) {
      return _turno(sinConexion);
    }
  }

  /// [_textoHoy] para después de guardar: si la lectura falla, lo guardado
  /// ya está y se confirma igual, sin el resumen.
  Future<String> _textoHoySeguro(DateTime ahora) async {
    try {
      return await _textoHoy(ahora);
    } catch (_) {
      return '';
    }
  }

  // ── Comer ──────────────────────────────────────────────────────────────

  /// null si la frase no dijo la comida ("comí...", "tomé...") y ningún
  /// alimento existe: así "tomé nota de X" sigue al resto del chat.
  Future<ChatTurno?> _comer(OrdenComer o, DateTime ahora) async {
    final comida = o.comida ?? comidaPorHora(ahoraLima(ahora));
    if (o.mismoQueAyer) return _mismoQueAyer(comida, ahora);
    // Se renueva el catálogo en cada orden nueva (pudo cambiar en la app).
    _catalogo = null;
    if (o.comida == null) {
      final catalogo = await _cat();
      final nada = o.items.every(
        (i) => resolverItem(i, catalogo) is NoEncontrado,
      );
      if (nada) return null;
    }
    return _seguir(comida, const [], o.items, ahora);
  }

  /// Resuelve los ítems uno a uno; al primero dudoso pregunta y guarda el
  /// avance en [_pendiente].
  Future<ChatTurno> _seguir(
    Comida comida,
    List<ItemResuelto> listos,
    List<ItemDicho> faltan,
    DateTime ahora, {
    List<String> noEncontrados = const [],
  }) async {
    final catalogo = await _cat();
    final ok = [...listos];
    final perdidos = [...noEncontrados];
    for (var i = 0; i < faltan.length; i++) {
      final r = resolverItem(faltan[i], catalogo);
      switch (r) {
        case Resuelto():
          ok.addAll(r.items);
        case NoEncontrado():
          perdidos.add(r.dicho.consulta);
        case Dudoso():
          _pendiente = _Pendiente(
            comida: comida,
            listos: ok,
            dicho: r.dicho,
            opciones: r.opciones,
            faltan: faltan.sublist(i + 1),
            noEncontrados: perdidos,
          );
          final pregunta = '¿Cuál «${r.dicho.consulta}»?';
          return _turno(
            pregunta,
            opciones: BloqueOpciones(
              pregunta: pregunta,
              opciones: [...r.opciones.map((a) => a.nombre), 'Ninguno'],
              tipo: 'seleccion_unica',
            ),
          );
      }
    }
    return _registrar(comida, ok, perdidos, ahora);
  }

  Future<ChatTurno?> _resolverPendiente(_Pendiente p, String respuesta) async {
    final r = normalizar(respuesta);
    final ahora = _reloj();
    if (RegExp(r'^(ninguno|ninguna|nada|cancela|cancelar|no)$').hasMatch(r)) {
      return _seguir(
        p.comida,
        p.listos,
        p.faltan,
        ahora,
        noEncontrados: [...p.noEncontrados, p.dicho.consulta],
      );
    }
    Alimento? elegido;
    final n = int.tryParse(r);
    if (n != null && n >= 1 && n <= p.opciones.length) {
      elegido = p.opciones[n - 1];
    } else {
      final exacto = p.opciones.where((a) => normalizar(a.nombre) == r);
      final match = exacto.isNotEmpty
          ? exacto.toList()
          : buscarAlimentos(p.opciones, r);
      if (match.length == 1) elegido = match.single;
    }
    if (elegido == null) return null; // no respondió: turno normal
    final item = ItemResuelto(
      elegido,
      _porcion(elegido, p.dicho.unidad),
      p.dicho.cantidad,
    );
    return _seguir(
      p.comida,
      [...p.listos, item],
      p.faltan,
      ahora,
      noEncontrados: p.noEncontrados,
    );
  }

  Porcion _porcion(Alimento a, String? unidad) {
    if (unidad != null) {
      for (final p in a.porciones) {
        if (normalizar(p.nombre).contains(unidad)) return p;
      }
    }
    return a.porcionPorDefecto;
  }

  Future<ChatTurno> _registrar(
    Comida comida,
    List<ItemResuelto> items,
    List<String> perdidos,
    DateTime ahora,
  ) async {
    final faltan = perdidos.isEmpty
        ? ''
        : ' No encontré ${perdidos.map((p) => '«$p»').join(', ')} en tu '
              'catálogo: anótalo en Nutrición con el registro rápido.';
    if (items.isEmpty) {
      return _turno(
        'No encontré ${perdidos.map((p) => '«$p»').join(', ')} '
        'en tu catálogo. Anótalo en Nutrición con el registro rápido '
        '(solo kcal) o dime otro nombre.',
      );
    }
    final dia = soloDia(ahoraLima(ahora));
    final filas = [
      for (final i in items)
        filaRegistroDesdeAlimento(
          alimento: i.alimento,
          porcion: i.porcion,
          cantidad: i.cantidad,
          comida: comida,
          comidoEn: instanteParaRegistro(comida, dia, ahora),
        ),
    ];
    final rs = await _repo.insertarRegistros(filas);
    final kcal = rs.fold<double>(0, (a, r) => a + r.macros.kcal).round();
    final lista = rs
        .map(
          (r) => r.descripcionPorcion.isEmpty
              ? r.nombre
              : '${r.nombre} (${r.descripcionPorcion})',
        )
        .join(', ');
    final hoy = await _textoHoySeguro(ahora);
    return _turno(
      'Anoté en ${_articulo(comida)}: $lista, $kcal kcal.${hoy.isEmpty ? '' : ' $hoy'}$faltan',
      tablas: tablasComida,
      tools: const ['registrar_comida'],
    );
  }

  Future<ChatTurno> _mismoQueAyer(Comida comida, DateTime ahora) async {
    final hoy = soloDia(ahoraLima(ahora));
    final r = rangoDiaLima(hoy.subtract(const Duration(days: 1)));
    final ayer = (await _repo.registrosEntre(
      r.desde,
      r.hasta,
    )).where((x) => x.comida == comida).toList();
    if (ayer.isEmpty) {
      return _turno(
        'Ayer no registraste nada en ${_articulo(comida)}. '
        'Dime qué comiste, por ejemplo «${_ejemplo(comida)}».',
      );
    }
    final rs = await _repo.insertarRegistros(
      filasCopiaDeRegistros(
        ayer,
        comida: comida,
        comidoEn: instanteParaRegistro(comida, hoy, ahora),
      ),
    );
    final kcal = rs.fold<double>(0, (a, x) => a + x.macros.kcal).round();
    final texto = await _textoHoySeguro(ahora);
    return _turno(
      'Copié lo de ayer en ${_articulo(comida)}: '
      '${rs.map((x) => x.nombre).join(', ')}, $kcal kcal.${texto.isEmpty ? '' : ' $texto'}',
      tablas: tablasComida,
      tools: const ['registrar_comida'],
    );
  }

  // ── Agua, peso y consulta ───────────────────────────────────────────────

  Future<ChatTurno> _agua(OrdenAgua o, DateTime ahora) async {
    final perfil = await _repo.perfil();
    final ml = o.ml ?? ((o.vasos ?? 1) * perfil.vasoMl).round();
    if (ml <= 0 || ml > 5000) {
      return _turno(
        'Eso es mucha agua de golpe. Dímelo en vasos o en ml '
        '(hasta 5000).',
      );
    }
    await _repo.agregarAgua(ml, ahora);
    var llevas = '';
    try {
      final metas = await _metas(ahora, perfil: perfil);
      final r = rangoDiaLima(soloDia(ahoraLima(ahora)));
      final total = (await _repo.aguaEntre(
        r.desde,
        r.hasta,
      )).fold<int>(0, (a, x) => a + x.ml);
      llevas = ' Hoy llevas $total de ${metas.aguaMl} ml.';
    } catch (_) {}
    return _turno(
      'Sumé $ml ml de agua.$llevas',
      tablas: const ['nutri_agua'],
      tools: const ['registrar_agua'],
    );
  }

  Future<ChatTurno> _peso(OrdenPeso o, DateTime ahora) async {
    await _repo.guardarPeso(soloDia(ahoraLima(ahora)), o.kg);
    return _turno(
      'Anoté tu peso de hoy: ${_kg(o.kg)} kg. La tendencia la ves en '
      'Nutrición, en Peso.',
      tablas: const ['nutri_peso'],
      tools: const ['registrar_peso'],
    );
  }

  Future<ChatTurno> _consulta(DateTime ahora) async {
    try {
      return _turno(await _textoHoy(ahora, conAgua: true));
    } catch (_) {
      return _turno(
        'No pude ver tu día ahorita (¿sin internet?). Prueba en '
        'un rato o míralo en Nutrición.',
      );
    }
  }

  /// "Hoy vas 1450 de 2567 kcal (te faltan 1117) y 60 de 126 g de proteína."
  Future<String> _textoHoy(DateTime ahora, {bool conAgua = false}) async {
    final r = rangoDiaLima(soloDia(ahoraLima(ahora)));
    final datos = await Future.wait([
      _repo.registrosEntre(r.desde, r.hasta),
      _repo.aguaEntre(r.desde, r.hasta),
    ]);
    final resumen = ResumenDia(
      dia: soloDia(ahoraLima(ahora)),
      registros: datos[0] as List<RegistroComida>,
      agua: datos[1] as List<RegistroAgua>,
    );
    final metas = await _metas(ahora);
    final t = resumen.total;
    final kcal = t.kcal.round();
    final estado = switch (estadoKcal(t.kcal, metas.kcal)) {
      EstadoKcal.enRango => 'ya estás en tu rango',
      EstadoKcal.pasado => 'te pasaste ${kcal - metas.kcal}',
      EstadoKcal.faltaMucho => 'te faltan ${metas.kcal - kcal}',
    };
    final agua = conAgua
        ? ' Agua: ${resumen.aguaMl} de ${metas.aguaMl} ml.'
        : '';
    if (resumen.registros.isEmpty) {
      return 'Hoy aún no registras comida. Tu meta es ${metas.kcal} kcal y '
          '${metas.proteina} g de proteína.$agua';
    }
    return 'Hoy vas $kcal de ${metas.kcal} kcal ($estado) y '
        '${t.proteina.round()} de ${metas.proteina} g de proteína.$agua';
  }

  Future<MetasNutricion> _metas(
    DateTime ahora, {
    PerfilNutricion? perfil,
  }) async {
    final p = perfil ?? await _repo.perfil();
    final pesos = await _repo.pesos(limite: 1);
    return calcularMetas(
      p,
      pesoKg: pesos.isEmpty ? null : pesos.first.kg,
      hoy: ahoraLima(ahora),
    );
  }

  // ── Texto ──────────────────────────────────────────────────────────────

  static String _articulo(Comida c) => switch (c) {
    Comida.desayuno => 'el desayuno',
    Comida.almuerzo => 'el almuerzo',
    Comida.cena => 'la cena',
    Comida.snack => 'lo de entre comidas',
  };

  static String _ejemplo(Comida c) => switch (c) {
    Comida.desayuno => 'desayuné avena con plátano',
    Comida.almuerzo => 'almorcé lomo saltado',
    Comida.cena => 'cené pollo con arroz',
    Comida.snack => 'me comí una manzana',
  };

  static String _kg(double kg) =>
      (kg == kg.roundToDouble() ? kg.toInt().toString() : kg.toStringAsFixed(1))
          .replaceAll('.', ',');

  ChatTurno _turno(
    String respuesta, {
    List<String> tablas = const [],
    List<String> tools = const [],
    BloqueOpciones? opciones,
  }) => ChatTurno(
    respuesta: respuesta,
    toolsUsadas: tools,
    tablasCambiadas: tablas,
    opciones: opciones,
  );
}

class _Pendiente {
  const _Pendiente({
    required this.comida,
    required this.listos,
    required this.dicho,
    required this.opciones,
    required this.faltan,
    required this.noEncontrados,
  });
  final Comida comida;
  final List<ItemResuelto> listos;
  final ItemDicho dicho;
  final List<Alimento> opciones;
  final List<ItemDicho> faltan;
  final List<String> noEncontrados;
}
