import '../../../core/comandos/fechas_es.dart' show ahoraLima;
import '../../../core/formatos.dart';
import '../../asistente/registro/comando_matix.dart';
import '../../matix/data/extension_chat_local.dart';
import '../../matix/data/matix_chat_repository.dart';
import '../../matix/domain/respuesta_asistente.dart';
import '../data/catalogo_finanzas_repository.dart';
import '../data/movimientos_repository.dart';
import '../data/deudas_repository.dart';
import '../data/planificacion_repository.dart';
import '../domain/captura_rapida.dart';
import '../domain/catalogo_finanzas.dart';
import '../domain/consultas_finanzas.dart';
import '../domain/deudas.dart';
import '../domain/medidores_finanzas.dart';
import '../domain/movimiento.dart';
import '../domain/pagos.dart' show avisoDePagoDicho, fechaDePago;
import '../domain/planificacion.dart';
import '../presentation/formato_finanzas.dart';
import 'registro_rapido.dart';

/// Finanzas en el chat local de Matix (Fase 3 · bloque B, sin IA), por texto
/// o por voz:
/// - registrar: «gasté 15 en almuerzo con yape», «me pagaron 500 de sueldo»,
///   «pasé 100 del banco a yape»;
/// - preguntar: «cuánto gasté en comida este mes», «en qué gasté más»,
///   «cuánto tengo en yape», «mi balance»;
/// - corregir: «borra el último gasto» (pregunta antes).
///
/// Solo toma frases con un verbo de plata en pasado: «pagar la luz el 15»
/// sigue siendo una tarea.
class FinanzasChat implements ExtensionConComandos {
  FinanzasChat({
    required MovimientosRepository movimientos,
    required CatalogoFinanzasRepository catalogo,
    PlanificacionRepository? planificacion,
    DeudasRepository? deudas,
    DateTime Function()? hoy,
    double Function()? tipoCambio,
  }) : _movs = movimientos,
       _tipoCambio = tipoCambio,
       _catalogo = catalogo,
       _plan = planificacion,
       _deudas = deudas,
       _hoy = hoy ?? _hoyLima;

  final MovimientosRepository _movs;

  /// Soles por dólar de hoy, para «gasté 20 dólares» (bloque 4).
  final double Function()? _tipoCambio;
  final CatalogoFinanzasRepository _catalogo;
  final PlanificacionRepository? _plan;
  final DeudasRepository? _deudas;
  final DateTime Function() _hoy;

  /// El tope del mes, o null si no hay o no se pudo leer (no tumba el aviso
  /// de los presupuestos por categoría).
  Future<Presupuesto?> _topeMes() async {
    try {
      return await _plan?.topeMes();
    } catch (_) {
      return null;
    }
  }

  /// Pregunta abierta: falta el monto, o confirmar un borrado.
  _Pendiente? _pendiente;

  /// Lo último que se anotó en este chat, para los chips de corrección
  /// («fue con Yape», «era Comida») y el Deshacer.
  Movimiento? _ultimo;

  DateTime _ahora() {
    final h = _hoy(), l = ahoraLima();
    return DateTime(h.year, h.month, h.day, l.hour, l.minute);
  }

  static DateTime _hoyLima() {
    final l = ahoraLima();
    return DateTime(l.year, l.month, l.day);
  }

  static const tablas = ['movimientos'];

  @override
  String get ayuda =>
      'para tu plata: «gasté 15 en almuerzo con yape», «me pagaron 500 de '
      'sueldo», «pasé 100 del banco a yape», «cuánto gasté en comida este '
      'mes», «cuánto tengo en yape», «qué me toca pagar», «cómo cierro el '
      'mes», «le presté 50 a Juan», «Juan me devolvió 20», «quién me debe» o '
      '«borra el último gasto».';

  /// ¿Dejó una pregunta abierta (falta el monto, confirmar un borrado)?
  bool get esperaRespuesta => _pendiente != null;

  /// Qué comando de plata reconoce la frase, sin ir a la base (puro), en el
  /// mismo orden que [intentar]. Es un superconjunto: [intentar] aún puede
  /// declinar (p. ej. «gasté» sin nada que registrar).
  static String? reconocer(String mensaje) {
    final limpio = normalizarTexto(mensaje)
        .replaceAll(RegExp(r'[¿?¡!.,]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (_rePorPagar.hasMatch(limpio)) return 'plata_por_pagar';
    if (_reCierreMes.hasMatch(limpio)) return 'plata_cierre_mes';
    if (detectarDeuda(mensaje) != null) return 'plata_deuda';
    if (detectarConsultaFinanzas(mensaje) != null) return 'plata_consultar';
    if (_reBorrarUltimo.hasMatch(limpio)) return 'plata_borrar_ultimo';
    if (tieneVerboDePlata(mensaje) && !_reOrdenDeTarea.hasMatch(limpio)) {
      return 'plata_registrar';
    }
    return null;
  }

  /// "completa pagué la luz" (de "ya pagué la luz, márcala como hecha") es
  /// una tarea, no un gasto sin monto.
  /// "cuánto me han pagado" tampoco: es una pregunta.
  static final RegExp _reOrdenDeTarea = RegExp(
    r'^(?:completa|marca|reabre|desmarca|(?:y\s+)?cuant[oa]s?)\b',
  );

  @override
  List<ComandoMatix> comandos({required int prioridad}) {
    Future<ChatTurno?> h(Reconocimiento r, ContextoComando c) =>
        intentar(c.mensaje);
    Reconocedor si(String nombre) =>
        (m, _) => reconocer(m) == nombre ? Reconocimiento(nombre) : null;
    ComandoMatix cmd(
      String nombre,
      String descripcion,
      Riesgo riesgo,
      Reconocedor rec, {
      List<String> verbos = const [],
      List<String> sustantivos = const [],
      List<String> entidades = const [],
      List<String> ejemplos = const [],
    }) => ComandoMatix(
      nombre: nombre,
      dominio: 'plata',
      descripcion: descripcion,
      riesgo: riesgo,
      reconocer: rec,
      handler: h,
      verbos: verbos,
      sustantivos: sustantivos,
      entidades: entidades,
      tablas: tablas,
      ejemplos: ejemplos,
      prioridad: prioridad,
      grupo: 'plata',
    );
    return [
      cmd(
        'plata_corregir',
        'Corrige la cuenta o la categoría de lo que acabas de anotar.',
        Riesgo.segura,
        (m, _) => _ultimo != null && _reCorregir.hasMatch(_limpiar(m))
            ? const Reconocimiento('plata_corregir')
            : null,
      ),
      cmd(
        'plata_responder',
        'Responde la pregunta abierta de plata (monto o confirmar borrado).',
        Riesgo.consecuente,
        (m, _) =>
            esperaRespuesta ? const Reconocimiento('plata_responder') : null,
      ),
      cmd(
        'plata_por_pagar',
        'Pagos programados de los próximos 7 días.',
        Riesgo.segura,
        si('plata_por_pagar'),
        verbos: ['pagar', 'toca'],
        sustantivos: ['pagos', 'cuentas'],
        ejemplos: ['qué me toca pagar'],
      ),
      cmd(
        'plata_cierre_mes',
        'Proyección de cómo cierra el mes.',
        Riesgo.segura,
        si('plata_cierre_mes'),
        verbos: ['cierro', 'termino', 'alcanza'],
        sustantivos: ['mes', 'proyeccion'],
        ejemplos: ['cómo cierro el mes'],
      ),
      cmd(
        'plata_deuda',
        'Préstamos y deudas: prestar, cobrar, devolver, quién me debe.',
        Riesgo.segura,
        si('plata_deuda'),
        verbos: ['preste', 'devolvio', 'debe', 'debo'],
        sustantivos: ['deuda', 'prestamo'],
        entidades: ['persona', 'monto', 'cuenta'],
        ejemplos: ['le presté 50 a Juan', 'quién me debe'],
      ),
      cmd(
        'plata_consultar',
        'Cuánto gasté o tengo, por periodo, categoría o cuenta.',
        Riesgo.segura,
        si('plata_consultar'),
        verbos: ['gaste', 'tengo', 'gastado'],
        sustantivos: ['gasto', 'saldo', 'cuenta'],
        entidades: ['periodo', 'categoria', 'cuenta'],
        ejemplos: ['cuánto gasté en comida este mes', 'cuánto tengo en yape'],
      ),
      cmd(
        'plata_borrar_ultimo',
        'Borra el último movimiento (pide confirmar).',
        Riesgo.consecuente,
        si('plata_borrar_ultimo'),
        verbos: ['borra', 'elimina', 'deshaz'],
        sustantivos: ['ultimo', 'gasto', 'movimiento'],
        ejemplos: ['borra el último gasto'],
      ),
      cmd(
        'plata_registrar',
        'Registra un gasto, ingreso o transferencia.',
        Riesgo.segura,
        si('plata_registrar'),
        verbos: ['gaste', 'pague', 'compre', 'cobre', 'pase', 'yapee'],
        sustantivos: ['gasto', 'ingreso', 'sueldo'],
        entidades: ['monto', 'categoria', 'cuenta', 'fecha'],
        ejemplos: ['gasté 15 en almuerzo con yape', 'me pagaron 500 de sueldo'],
      ),
    ];
  }

  /// Se llama antes de escribir una deuda dicha en el chat; si devuelve un
  /// turno (la tarjeta para confirmar), todavía no se escribe nada.
  Future<ChatTurno?> Function(String mensaje, OrdenDeuda orden)? antesDeDeuda;

  /// Anota lo que ya se confirmó. [orden] manda sobre lo que dice la frase.
  Future<ChatTurno?> anotarDeuda(String mensaje, {OrdenDeuda? orden}) =>
      _intentarDeuda(mensaje, confirmada: true, orden: orden);

  @override
  Future<ChatTurno?> intentar(String mensaje) async {
    final p = _pendiente;
    _pendiente = null;
    if (p != null) {
      final r = await _resolver(p, mensaje);
      if (r != null) return r;
    }

    final limpio = _limpiar(mensaje);
    final ult = _ultimo;
    if (ult != null) {
      final m = _reCorregir.firstMatch(limpio);
      if (m != null) {
        final r = await _corregir(ult, m.group(1)!, m.group(2)!);
        if (r != null) return r;
      }
    }
    if (_rePorPagar.hasMatch(limpio)) return _porPagar();
    if (_reCierreMes.hasMatch(limpio)) return _cierreMes();

    final deuda = await _intentarDeuda(mensaje);
    if (deuda != null) return deuda;

    final consulta = detectarConsultaFinanzas(mensaje);
    if (consulta != null) return _consultar(consulta);

    if (_reBorrarUltimo.hasMatch(limpio)) return _pedirBorrarUltimo(limpio);

    if (!tieneVerboDePlata(mensaje) || _reOrdenDeTarea.hasMatch(limpio)) {
      return null;
    }
    final ctx = await _contexto();
    final b = parsearMovimiento(
      mensaje,
      arbol: ctx.arbol,
      cuentas: ctx.cuentas,
      hoy: _hoy(),
      exigirVerbo: true,
      historial: ctx.movimientos,
    );
    if (b == null) return null;
    if (b.monto == null) {
      _pendiente = _FaltaMonto(b);
      return _turno('¿Cuánto fue? Dime solo el monto, por ejemplo «15.50».');
    }
    if (b.tipo.esTransferencia && !b.completo) {
      return _turno(
        'Para pasar plata entre cuentas dime las dos: «pasé 100 del banco a '
        'yape».',
      );
    }
    return _guardar(b, ctx);
  }

  static String _limpiar(String mensaje) => normalizarTexto(
    mensaje,
  ).replaceAll(RegExp(r'[¿?¡!.,]'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();

  // ── Registrar ────────────────────────────────────────────────────────────

  Future<ChatTurno> _guardar(BorradorMovimiento b, _Ctx ctx) async {
    final listo = completarBorrador(
      b,
      arbol: ctx.arbol,
      historial: ctx.movimientos,
    );
    if (listo == null) {
      return _turno('No me quedó claro el monto. Dímelo de nuevo, porfa.');
    }
    final Movimiento nuevo;
    try {
      nuevo = await guardarListo(
        _movs,
        listo,
        cuentas: ctx.cuentas,
        tipoCambio: _tipoCambio?.call(),
      );
    } catch (_) {
      return _turno(
        'No pude guardarlo ahorita (¿sin internet?). Inténtalo de nuevo en un '
        'rato o regístralo desde Plata.',
      );
    }
    final texto = describirListo(
      listo,
      arbol: ctx.arbol,
      cuentas: ctx.cuentas,
      hoy: _hoy(),
      soles: montoSoles,
    );
    String? aviso;
    try {
      aviso = avisoTrasGasto(
        nuevo: nuevo,
        antes: ctx.movimientos,
        presupuestos: [
          ...?await _plan?.listarPresupuestos(),
          ?await _topeMes(),
        ],
        arbol: ctx.arbol,
        hoy: _hoy(),
        soles: montoSoles,
      );
    } catch (_) {}
    _ultimo = nuevo;
    return _turno(
      // La frase de «borra el último» se queda: por voz no hay botones.
      'Listo, anoté $texto.${aviso == null ? '' : ' $aviso'} '
      'Si algo no va, dime «borra el último».',
      tablas: tablas,
      tools: const ['crear_movimiento'],
      tarjetas: [_tarjeta(nuevo, ctx)],
      correcciones: chipsCorreccion(
        b,
        nuevo,
        arbol: ctx.arbol,
        cuentas: ctx.cuentas,
        historial: ctx.movimientos,
      ),
      deshacer: _deshacer(nuevo),
    );
  }

  TarjetaGasto _tarjeta(Movimiento m, _Ctx ctx) {
    String? cuenta(String? id) =>
        ctx.cuentas.where((c) => c.id == id).firstOrNull?.nombre;
    final cat = ctx.arbol.nombreCompleto(m.categoriaId);
    return TarjetaGasto(
      id: m.id,
      monto: m.monto,
      descripcion: m.tipo.esTransferencia
          ? 'Transferencia'
          : (m.nota.trim().isNotEmpty
                ? m.nota.trim()
                : (cat.isNotEmpty ? cat : m.categoria)),
      categoria: m.tipo.esTransferencia
          ? null
          : (cat.isNotEmpty ? cat : m.categoria),
      cuenta: m.tipo.esTransferencia
          ? '${cuenta(m.cuentaId) ?? '?'} a ${cuenta(m.cuentaDestinoId) ?? '?'}'
          : cuenta(m.cuentaId),
      ingreso: m.tipo.esIngreso,
    );
  }

  DeshacerAccion _deshacer(Movimiento m) => DeshacerAccion(
    ejecutar: () async {
      try {
        await _movs.borrar(m.id);
      } catch (_) {
        return 'No pude deshacerlo ahorita. Bórralo desde Plata.';
      }
      if (_ultimo?.id == m.id) _ultimo = null;
      return 'Listo, lo deshice. Ya no cuenta en tus saldos.';
    },
  );

  // ── Corregir lo último ───────────────────────────────────────────────────

  /// «fue con yape», «era comida», «ponlo en transporte», «cámbialo a bcp».
  static final RegExp _reCorregir = RegExp(
    r'^(?:no\s+)?(fue con|fue en|era de|era|ponlo en|pasalo a|cambialo a|en realidad fue con)\s+(.+)$',
  );

  Future<ChatTurno?> _corregir(Movimiento m, String verbo, String que) async {
    final ctx = await _contexto();
    final nombre = que.trim();
    final cuenta = m.tipo.esTransferencia
        ? null
        : cuentaDeFiltro(
            nombre,
            ctx.cuentas.where((c) => !c.archivada).toList(),
          );
    final porCuenta = verbo.startsWith('fue') || verbo.contains('con');
    CategoriaFin? cat;
    if (cuenta == null && !m.tipo.esTransferencia && !porCuenta) {
      cat = ctx.arbol.buscar(nombre, m.tipo);
    }
    if (cuenta == null && cat == null) return null;
    final Movimiento nuevo;
    try {
      nuevo = await _movs.actualizar(
        id: m.id,
        tipo: m.tipo,
        monto: m.monto,
        categoria: cat == null
            ? m.categoria
            : textoCategoriaPrincipal(
                cat.id,
                ctx.arbol,
                porDefecto: m.categoria,
              ),
        fecha: m.fecha,
        nota: m.nota,
        categoriaId: cat?.id ?? m.categoriaId,
        cuentaId: cuenta?.id ?? m.cuentaId,
        cuentaDestinoId: m.cuentaDestinoId,
        etiquetas: m.etiquetas,
      );
    } catch (_) {
      return _turno('No pude cambiarlo ahorita. Hazlo desde Plata.');
    }
    _ultimo = nuevo;
    return _turno(
      cuenta != null
          ? 'Listo, lo pasé a ${cuenta.nombre}.'
          : 'Listo, ahora está en ${ctx.arbol.nombreCompleto(cat!.id)}.',
      tablas: tablas,
      tools: const ['editar_movimiento'],
      tarjetas: [_tarjeta(nuevo, ctx)],
      deshacer: _deshacer(nuevo),
    );
  }

  // ── Consultar ────────────────────────────────────────────────────────────

  Future<ChatTurno?> _consultar(ConsultaFinanzas c) async {
    final ctx = await _contexto();
    // «cuánto tengo que hacer»: si el filtro no es una cuenta, no es plata.
    if (c.tipo == TipoConsulta.saldo &&
        c.filtro.isNotEmpty &&
        cuentaDeFiltro(c.filtro, ctx.cuentas) == null) {
      return null;
    }
    var ajuste = const <String, double>{};
    if (c.tipo == TipoConsulta.saldo && _deudas != null) {
      try {
        ajuste = ajusteSaldosPorDeudas(await _deudas.listar());
      } catch (_) {}
    }
    return _turno(
      responderConsulta(
        c,
        movimientos: ctx.movimientos,
        arbol: ctx.arbol,
        cuentas: ctx.cuentas,
        hoy: _hoy(),
        ajusteSaldos: ajuste,
        tipoCambio: _tipoCambio?.call() ?? tipoCambioReferencia,
      ),
    );
  }

  // ── Pagos programados ────────────────────────────────────────────────────

  static final RegExp _rePorPagar = RegExp(
    r'^(?:que|cuales|cuanto)\s+(?:pagos?\s+)?(?:me\s+)?(?:toca|tocan|tengo\s+que|'
    r'falta|faltan)\s+pagar\b|^(?:mis\s+)?(?:pagos|cuentas)\s+(?:programados|'
    r'pendientes|por\s+pagar)\b|^que\s+pagos\s+tengo\b|'
    r'^que\s+(?:tengo|me\s+queda)\s+por\s+pagar\b',
  );

  Future<ChatTurno> _porPagar() async {
    final plan = _plan;
    if (plan == null) return _turno('Aún no tengo tus pagos programados.');
    final List<Programado> todos;
    try {
      todos = await plan.listarProgramados();
    } catch (_) {
      return _turno('No pude ver tus pagos ahorita. Revisa tu internet.');
    }
    final hoy = _hoy();
    final limite = DateTime(hoy.year, hoy.month, hoy.day + 7);
    final proximos =
        todos
            .where(
              (p) =>
                  p.activo && p.tipo.esGasto && !p.proximaFecha.isAfter(limite),
            )
            .toList()
          ..sort((a, b) => a.proximaFecha.compareTo(b.proximaFecha));
    if (proximos.isEmpty) {
      return _turno(
        todos.isEmpty
            ? 'No tienes pagos programados. Agrégalos en Plata, en «Pagos por hacer».'
            : 'Nada por pagar en los próximos 7 días.',
      );
    }
    final total = proximos.fold<double>(0, (s, p) => s + p.monto);
    final lista = proximos
        .map((p) {
          final cuando = p.proximaFecha.isBefore(hoy)
              ? 'vencido'
              : diaRelativo(p.proximaFecha, hoy) == 'hoy'
              ? 'hoy'
              : 'el ${p.proximaFecha.day}';
          return '${p.nombre} ${montoSoles(p.monto)} ($cuando)';
        })
        .join(', ');
    return _turno(
      'En los próximos 7 días: $lista. Total ${montoSoles(total)}.',
    );
  }

  // ── Deudas ──────────────────────────────────────────────────────────────

  /// null si la frase no es de deudas (o es «le pagué X a Ana» sin deuda
  /// abierta con Ana: entonces es un gasto normal).
  Future<ChatTurno?> _intentarDeuda(
    String mensaje, {
    bool confirmada = false,
    OrdenDeuda? orden,
  }) async {
    final repo = _deudas;
    if (repo == null) return null;
    // Filtro barato antes de ir a la base: casi ningún mensaje es de deudas.
    if (orden == null && detectarDeuda(mensaje) == null) return null;
    final ctx = await _contexto();
    final o = orden?.alCambio(_tipoCambio?.call()) ?? detectarDeuda(
      mensaje,
      tipoCambio: _tipoCambio?.call(),
      cuentasNombres: [
        for (final c in ctx.cuentas)
          if (!c.archivada) c.nombre,
      ],
    );
    if (o == null) return null;
    final List<Deuda> deudas;
    try {
      deudas = await repo.listar();
    } catch (_) {
      return _turno('No pude ver tus deudas ahorita. Revisa tu internet.');
    }
    String? cuentaId;
    for (final c in ctx.cuentas) {
      if (c.nombre == o.cuenta) cuentaId = c.id;
    }
    final hoy = _hoy();
    Future<ChatTurno?> antes() async =>
        confirmada ? null : await antesDeDeuda?.call(mensaje, o);
    switch (o.accion) {
      case AccionDeuda.consulta:
        return _turno(_textoDeudas(deudas, o));
      case AccionDeuda.prestamo:
        final yoDebo = o.direccion == DireccionDeuda.debo;
        if (o.persona.isEmpty) {
          return _turno(
            yoDebo
                ? 'Todavía no lo anoté: ¿a quién le debes ${montoSoles(o.monto!)}? '
                      'Dímelo así: «${o.conPersona('Ana', hoy)}».'
                : 'Todavía no lo anoté: ¿quién te debe ${montoSoles(o.monto!)}? '
                      'Dímelo así: «${o.conPersona('Ana', hoy)}».',
          );
        }
        if (o.monto == null) {
          return _turno(
            'Todavía no lo anoté: ¿cuánto? Dímelo así: '
            '«${yoDebo ? 'le debo 50 a ${_enFrase(o.persona)}' : '${o.persona} me debe 50'}».',
          );
        }
        // «me debe todavía 30» es lo que falta de lo ya anotado, no otra deuda.
        final previo = deudas
            .where(
              (d) =>
                  !d.cerrada &&
                  d.direccion == o.direccion &&
                  clavePersona(d.persona) == clavePersona(o.persona),
            )
            .fold<double>(0, (s, d) => s + d.pendiente);
        if (previo > 0 &&
            RegExp(r'\b(?:todavia|aun)\b').hasMatch(normalizarTexto(mensaje))) {
          final quien = yoDebo
              ? 'le debes ${montoSoles(previo)} a ${_enFrase(o.persona)}'
              : '${o.persona} ${_varios(o.persona) ? 'te deben' : 'te debe'} ${montoSoles(previo)}';
          if ((previo - o.monto!).abs() < .01) {
            return _turno('Así lo tengo: $quien.');
          }
          final m = numeroMatix(o.monto!, hastaDecimales: 2);
          return _turno(
            'Ya tengo anotado que $quien, así que no agregué nada.',
            correcciones: [
              ChipCorreccion(
                etiqueta: 'Sumar ${montoSoles(o.monto!)}',
                mensaje: yoDebo
                    ? 'le debo $m a ${_enFrase(o.persona)}'
                    : '${o.persona} me debe $m',
              ),
            ],
          );
        }
        // «Ana me paga el lunes los 30 que me debe»: es la misma deuda, ahora
        // con su día.
        final v = o.vence(hoy);
        final suya = deudaAbiertaDe(deudas, o.persona, o.direccion!);
        if (suya != null && (previo - o.monto!).abs() < .01) {
          final habla = RegExp(
            r'\b(?:que\s+(?:me|le)\s+(?:debe|debo|preste|presto)|devolver(?:le)?)\b',
          ).hasMatch(normalizarTexto(mensaje));
          if (v != null && (habla || suya.vence == null)) {
            if (await antes() case final t?) return t;
            final m = numeroMatix(o.monto!, hastaDecimales: 2);
            try {
              await repo.actualizar(suya.id, {'vence': fechaIso(v)});
            } catch (_) {
              return _turno('No pude cambiarlo ahorita. Revisa tu internet.');
            }
            return _turno(
              'Ya la tenía anotada, así que le puse el día: '
              '${yoDebo ? 'le debes ${montoSoles(previo)} a ${_enFrase(o.persona)}' : '${o.persona} te debe ${montoSoles(previo)}'}, '
              'para ${fechaDePago(v, hoy)}${avisoDePagoDicho(v, _ahora())}.',
              tablas: const ['fin_deudas'],
              correcciones: [
                if (!habla)
                  ChipCorreccion(
                    etiqueta: 'Es otra deuda',
                    mensaje: yoDebo
                        ? 'le debo $m a ${_enFrase(o.persona)}'
                        : '${o.persona} me debe $m',
                  ),
              ],
              deshacer: DeshacerAccion(
                etiqueta: 'Deshacer: ${o.persona}',
                ejecutar: () async {
                  await repo.actualizar(suya.id, {
                    'vence': suya.vence == null ? null : fechaIso(suya.vence!),
                  });
                  return 'Listo, quedó como estaba.';
                },
              ),
            );
          }
          if (habla) {
            return _turno(
              'Así lo tengo: ${yoDebo ? 'le debes ${montoSoles(previo)} a ${_enFrase(o.persona)}' : '${o.persona} te debe ${montoSoles(previo)}'}.',
            );
          }
        }
        if (await antes() case final t?) return t;
        final Deuda nueva;
        try {
          nueva = await repo.crear(
            persona: o.persona,
            direccion: o.direccion!,
            monto: o.monto!,
            fecha: o.fecha(hoy),
            vence: v,
            nota: o.nota,
            cuentaId: cuentaId,
          );
        } catch (_) {
          return _turno('No pude anotarlo ahorita. Revisa tu internet.');
        }
        final total =
            deudas
                .where(
                  (d) =>
                      !d.cerrada &&
                      d.direccion == o.direccion &&
                      clavePersona(d.persona) == clavePersona(o.persona),
                )
                .fold<double>(0, (s, d) => s + d.pendiente) +
            o.monto!;
        final meDeben = o.direccion == DireccionDeuda.meDeben;
        final base = meDeben
            ? 'Anotado: ${o.persona} ${_varios(o.persona) ? 'te deben' : 'te debe'} ${montoSoles(o.monto!)}'
            : 'Anotado: le debes ${montoSoles(o.monto!)} a ${_enFrase(o.persona)}';
        final extra = total > o.monto! + 0.001
            ? ' En total, ${meDeben ? 'te debe' : 'le debes'} ${montoSoles(total)}.'
            : '';
        final pista = meDeben
            ? _varios(o.persona)
                  ? ' Cuando te devuelvan, dime «${o.persona} me devolvieron 20».'
                  : ' Cuando te devuelva, dime «${o.persona} me devolvió 20».'
            : '';
        final cuando = !o.fecha(hoy).isBefore(DateTime(hoy.year, hoy.month, hoy.day))
            ? ''
            : ', ${diaRelativo(o.fecha(hoy), hoy)}';
        final para = v == null
            ? ''
            : ', para ${fechaDePago(v, hoy)}${avisoDePagoDicho(v, _ahora())}';
        return _turno(
          '$base${o.nota.isEmpty ? '' : ' (${o.nota})'}$cuando$para.$extra$pista',
          tablas: const ['fin_deudas'],
          deshacer: DeshacerAccion(
            etiqueta: 'Deshacer: ${o.persona}',
            ejecutar: () async {
              await repo.borrar(nueva.id);
              return 'Listo, quité esa deuda.';
            },
          ),
        );
      case AccionDeuda.abono:
        final d = deudaAbiertaDe(deudas, o.persona, o.direccion!);
        if (d == null) {
          // «le pagué 30 a Ana» sin deuda con Ana: es un gasto normal.
          // Y «Ana me pagó 50» es plata que entró.
          if (o.direccion == DireccionDeuda.debo &&
              o.monto != null &&
              RegExp(r'\bdevolvi\b').hasMatch(normalizarTexto(mensaje))) {
            final m = numeroMatix(o.monto!, hastaDecimales: 2);
            final a = _enFrase(o.persona);
            return _turno(
              'No tengo anotado que le debas a $a, así que todavía no anoté '
              'nada. Si quieres, va como gasto.',
              correcciones: [
                ChipCorreccion(
                  etiqueta: 'Anotarlo como gasto',
                  mensaje: 'le pagué $m a $a',
                ),
              ],
            );
          }
          return null;
        }
        final debia = deudas
            .where(
              (x) =>
                  !x.cerrada &&
                  x.direccion == o.direccion &&
                  clavePersona(x.persona) == clavePersona(o.persona),
            )
            .fold<double>(0, (s, x) => s + x.pendiente);
        final monto = o.monto ?? (o.todo ? debia : null);
        final meDeben = o.direccion == DireccionDeuda.meDeben;
        if (monto == null) {
          final p = d.direccion == DireccionDeuda.meDeben
              ? '${o.persona} ${_varios(o.persona) ? 'te deben' : 'te debe'}'
              : 'Le debes a ${_enFrase(o.persona)}';
          final m = numeroMatix(debia, hastaDecimales: 2);
          return _turno(
            '$p ${montoSoles(debia)}. ¿Cuánto ${meDeben ? 'te pagó' : 'le pagaste'}?',
            correcciones: [
              ChipCorreccion(
                etiqueta: 'Todo: ${montoSoles(debia)}',
                mensaje: meDeben
                    ? '${o.persona} me pagó $m'
                    : 'le pagué $m a ${_enFrase(o.persona)}',
              ),
            ],
          );
        }
        if (await antes() case final t?) return t;
        // Se reparte entre sus deudas abiertas (la más vieja primero) y lo
        // que sobra no se anota, para no mover el saldo de más.
        final r = repartirAbono(deudas, o.persona, o.direccion!, monto);
        final previos = {
          for (final x in deudas)
            for (final a in x.abonos) a.id,
        };
        try {
          for (final p in r.partes) {
            await repo.abonar(
              p.deuda.id,
              monto: p.monto,
              fecha: o.fecha(hoy),
              nota: o.nota,
              cuentaId: cuentaId ?? p.deuda.cuentaId,
            );
          }
        } catch (_) {
          return _turno('No pude anotarlo ahorita. Revisa tu internet.');
        }
        final deshacer = await _deshacerAbono(repo, previos, {
          for (final p in r.partes) p.deuda.id,
        }, o.persona);
        final queda = debia - (monto - r.sobra);
        if (queda <= 0.001) {
          final sobra = r.sobra > 0.001
              ? ' Eran ${montoSoles(monto - r.sobra)}; los ${montoSoles(r.sobra)} '
                    'de más no los anoté; si eran por otra cosa, anótalos aparte.'
              : '';
          return _turno(
            (meDeben
                    ? 'Listo, ${o.persona} ya te pagó todo.'
                    : 'Listo, ya no le debes nada a ${_enFrase(o.persona)}.') +
                sobra,
            tablas: const ['fin_deudas'],
            deshacer: deshacer,
          );
        }
        return _turno(
          meDeben
              ? 'Anotado. ${o.persona} todavía ${_varios(o.persona) ? 'te deben' : 'te debe'} ${montoSoles(queda)}.'
              : 'Anotado. Todavía le debes ${montoSoles(queda)} a ${_enFrase(o.persona)}.',
          tablas: const ['fin_deudas'],
            deshacer: deshacer,
        );
    }
  }

  /// «Mis primos», «Ana y Luis».
  static bool _varios(String p) =>
      RegExp(r'^(?:Mis|Las|Los)\s|\sy\s').hasMatch(p);

  /// «La casera» en medio de una frase: «a la casera».
  static String _enFrase(String p) => p.replaceFirstMapped(
    RegExp(r'^(?:La|Las|Mi|Mis)\s'),
    (m) => m[0]!.toLowerCase(),
  );

  /// Quita los abonos recién anotados. null si no se pueden ubicar.
  Future<DeshacerAccion?> _deshacerAbono(
    DeudasRepository repo,
    Set<String> previos,
    Set<String> tocadas,
    String persona,
  ) async {
    try {
      final ids = [
        for (final x in await repo.listar())
          if (tocadas.contains(x.id))
            for (final a in x.abonos)
              if (!previos.contains(a.id)) a.id,
      ];
      if (ids.isEmpty) return null;
      return DeshacerAccion(
        etiqueta: 'Deshacer: $persona',
        ejecutar: () async {
          for (final id in ids) {
            await repo.borrarAbono(id);
          }
          return 'Listo, quité ese pago.';
        },
      );
    } catch (_) {
      return null;
    }
  }

  String _textoDeudas(List<Deuda> deudas, OrdenDeuda o) {
    final abiertas = deudas.where((d) => !d.cerrada);
    if (o.persona.isNotEmpty) {
      final n = clavePersona(o.persona);
      final total = abiertas
          .where(
            (d) =>
                d.direccion == o.direccion && clavePersona(d.persona) == n,
          )
          .fold<double>(0, (s, d) => s + d.pendiente);
      if (total <= 0) {
        return o.direccion == DireccionDeuda.meDeben
            ? '${o.persona} no te debe nada.'
            : 'No le debes nada a ${o.persona}.';
      }
      return o.direccion == DireccionDeuda.meDeben
          ? '${o.persona} te debe ${montoSoles(total)}.'
          : 'Le debes ${montoSoles(total)} a ${o.persona}.';
    }
    String grupo(DireccionDeuda dir) {
      final porPersona = <String, double>{};
      for (final d in abiertas.where((d) => d.direccion == dir)) {
        porPersona[d.persona] = (porPersona[d.persona] ?? 0) + d.pendiente;
      }
      return porPersona.entries
          .map((e) => '${e.key} ${montoSoles(e.value)}')
          .join(', ');
    }

    final t = totalesDeudas(deudas);
    if (t.meDeben <= 0 && t.debo <= 0)
      return 'No tienes deudas abiertas. Bien ahí.';
    final partes = <String>[
      if (t.meDeben > 0)
        'Te deben ${montoSoles(t.meDeben)}: ${grupo(DireccionDeuda.meDeben)}.',
      if (t.debo > 0)
        'Debes ${montoSoles(t.debo)}: ${grupo(DireccionDeuda.debo)}.',
    ];
    return partes.join(' ');
  }

  // ── Proyección del mes ───────────────────────────────────────────────────

  static final RegExp _reCierreMes = RegExp(
    r'^(?:como|con\s+cuanto)\s+(?:cierro|termino|acabo|voy\s+a\s+cerrar|'
    r'voy\s+a\s+terminar)\s+(?:el\s+)?mes\b|^(?:mi\s+)?proyeccion\b|'
    r'^me\s+alcanza\s+(?:la\s+plata|el\s+dinero|para\s+el\s+mes)\b|'
    r'^(?:el\s+)?cierre\s+(?:del|de\s+este)\s+mes\b|'
    r'^cuanto\s+me\s+queda\s+(?:del|de\s+mi)\s+presupuesto\b',
  );

  Future<ChatTurno> _cierreMes() async {
    final ctx = await _contexto();
    List<Programado> prog = const [];
    try {
      prog = await _plan?.listarProgramados() ?? const [];
    } catch (_) {}
    final p = proyeccionMes(ctx.movimientos, prog, _hoy());
    final b = StringBuffer(
      'Si sigues gastando ${montoSoles(p.variablePorDia)} al día, cierras el '
      'mes con ${p.balanceFinal < 0 ? '- ' : ''}${montoSoles(p.balanceFinal)} '
      '(entran ${montoSoles(p.ingresoFinal)}, salen ${montoSoles(p.gastoFinal)}).',
    );
    if (p.programadosGasto > 0) {
      b.write(
        ' Eso ya incluye ${montoSoles(p.programadosGasto)} de pagos '
        'programados que faltan.',
      );
    }
    return _turno(b.toString());
  }

  // ── Borrar el último ─────────────────────────────────────────────────────

  static final RegExp _reBorrarUltimo = RegExp(
    r'^(?:borra|elimina|quita|deshaz|anula)(?:me)?\s+(?:el\s+)?ultimo'
    r'(?:\s+(gasto|ingreso|movimiento|transferencia))?\s*[.!]?$',
  );

  static const _si = 'Sí, bórralo';
  static const _no = 'No, déjalo';

  Future<ChatTurno> _pedirBorrarUltimo(String norm) async {
    final ctx = await _contexto();
    final cual = _reBorrarUltimo.firstMatch(norm)?.group(1);
    final m = ctx.movimientos.where((m) {
      return switch (cual) {
        'gasto' => m.tipo.esGasto,
        'ingreso' => m.tipo.esIngreso,
        'transferencia' => m.tipo.esTransferencia,
        _ => true,
      };
    });
    // El último REGISTRADO (no el de fecha más nueva).
    final lista = m.toList()..sort((a, b) => b.creadoEn.compareTo(a.creadoEn));
    if (lista.isEmpty) return _turno('No encuentro movimientos para borrar.');
    final ult = lista.first;
    _pendiente = _ConfirmaBorrar(ult);
    final desc =
        '${ult.tipo.label.toLowerCase()} de ${montoSoles(ult.monto)} en '
        '${etiquetaCategoria(ult, ctx.arbol)}, ${diaRelativo(ult.fecha, _hoy())}';
    const pregunta = '¿Lo borro?';
    return _turno(
      'El último es un $desc. ¿Lo borro?',
      opciones: const BloqueOpciones(
        pregunta: pregunta,
        opciones: [_si, _no],
        tipo: 'seleccion_unica',
      ),
    );
  }

  // ── Preguntas abiertas ───────────────────────────────────────────────────

  Future<ChatTurno?> _resolver(_Pendiente p, String respuesta) async {
    final n = normalizarTexto(
      respuesta,
    ).replaceAll(RegExp(r'[.!¡]+$|^[¡!]+'), '').trim();
    switch (p) {
      case _FaltaMonto():
        final limpio = n
            .replaceAll(RegExp(r'^(?:fue|fueron|son|era)\s+'), '')
            .replaceAll(RegExp(r'\s*(?:soles|sol|lucas)$'), '')
            .replaceAll(RegExp(r'^s/\.?\s*'), '');
        final monto = montoDeTexto(limpio);
        if (monto == null) return null; // otra cosa: turno normal
        return _guardar(p.borrador.copyWith(monto: monto), await _contexto());
      case _ConfirmaBorrar():
        final si =
            n == normalizarTexto(_si) ||
            n == '1' ||
            RegExp(r'^(si|sí|dale|ya|borralo|ok|claro)\b').hasMatch(n);
        final no =
            n == normalizarTexto(_no) ||
            n == '2' ||
            RegExp(r'^(no|dejalo|nada|cancela)\b').hasMatch(n);
        if (no) return _turno('Va, no borré nada.');
        if (!si) return null;
        try {
          await _movs.borrar(p.movimiento.id);
        } catch (_) {
          return _turno('No pude borrarlo ahorita. Hazlo desde Plata.');
        }
        return _turno(
          'Borrado. Ya no cuenta en tus saldos.',
          tablas: tablas,
          tools: const ['borrar_movimiento'],
        );
    }
  }

  // ── Datos ────────────────────────────────────────────────────────────────

  Future<_Ctx> _contexto() async {
    final r = await Future.wait([
      _movs.listar(),
      _catalogo.listarCategorias().catchError((_) => <CategoriaFin>[]),
      _catalogo.listarCuentas().catchError((_) => <Cuenta>[]),
    ]);
    return _Ctx(
      r[0] as List<Movimiento>,
      ArbolCategorias(r[1] as List<CategoriaFin>),
      r[2] as List<Cuenta>,
    );
  }

  ChatTurno _turno(
    String respuesta, {
    List<String> tablas = const [],
    List<String> tools = const [],
    BloqueOpciones? opciones,
    List<TarjetaAsistente> tarjetas = const [],
    List<ChipCorreccion> correcciones = const [],
    DeshacerAccion? deshacer,
  }) => ChatTurno(
    respuesta: respuesta,
    toolsUsadas: tools,
    tablasCambiadas: tablas,
    opciones: opciones,
    tarjetas: tarjetas,
    correcciones: correcciones,
    deshacer: deshacer,
  );
}

/// Chips para lo que Matix supuso al anotar (puro, para testear):
/// - la cuenta no se dijo y había otras: «Con Yape», «Con BCP»…
///   (hasta 3, las más usadas primero);
/// - la categoría cayó en «Otros»: las 3 principales que más usas.
/// Cada chip manda la frase que [FinanzasChat] entiende («fue con yape»,
/// «era comida»). Transferencias: sin chips (las dos cuentas se dijeron).
List<ChipCorreccion> chipsCorreccion(
  BorradorMovimiento b,
  Movimiento guardado, {
  required ArbolCategorias arbol,
  required List<Cuenta> cuentas,
  required List<Movimiento> historial,
  int maximo = 3,
}) {
  if (guardado.tipo.esTransferencia) return const [];
  final chips = <ChipCorreccion>[];
  if (b.cuentaId == null) {
    final usos = <String, int>{};
    for (final m in historial) {
      final id = m.cuentaId;
      if (id != null) usos[id] = (usos[id] ?? 0) + 1;
    }
    final otras =
        cuentas.where((c) => !c.archivada && c.id != guardado.cuentaId).toList()
          ..sort((x, y) => (usos[y.id] ?? 0).compareTo(usos[x.id] ?? 0));
    for (final c in otras.take(maximo)) {
      chips.add(
        ChipCorreccion(
          etiqueta: 'Con ${c.nombre}',
          mensaje: 'fue con ${c.nombre.toLowerCase()}',
        ),
      );
    }
  }
  if (b.categoriaId == null) {
    final usos = <String, int>{};
    for (final m in historial) {
      if (m.tipo != guardado.tipo) continue;
      final p = arbol.principalDe(m.categoriaId);
      if (p != null) usos[p.id] = (usos[p.id] ?? 0) + 1;
    }
    final actual = arbol.principalDe(guardado.categoriaId)?.id;
    final cats =
        arbol.principales(guardado.tipo).where((c) => c.id != actual).toList()
          ..sort((x, y) => (usos[y.id] ?? 0).compareTo(usos[x.id] ?? 0));
    for (final c in cats.take(maximo)) {
      chips.add(
        ChipCorreccion(
          etiqueta: c.nombre,
          mensaje: 'era ${c.nombre.toLowerCase()}',
        ),
      );
    }
  }
  return chips;
}

class _Ctx {
  _Ctx(this.movimientos, this.arbol, this.cuentas);
  final List<Movimiento> movimientos;
  final ArbolCategorias arbol;
  final List<Cuenta> cuentas;
}

sealed class _Pendiente {}

class _FaltaMonto extends _Pendiente {
  _FaltaMonto(this.borrador);
  final BorradorMovimiento borrador;
}

class _ConfirmaBorrar extends _Pendiente {
  _ConfirmaBorrar(this.movimiento);
  final Movimiento movimiento;
}
