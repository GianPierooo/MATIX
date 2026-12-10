import '../../../core/comandos/fechas_es.dart' show ahoraLima;
import '../../matix/data/extension_chat_local.dart';
import '../../matix/data/matix_chat_repository.dart';
import '../data/catalogo_finanzas_repository.dart';
import '../data/movimientos_repository.dart';
import '../data/planificacion_repository.dart';
import '../domain/captura_rapida.dart';
import '../domain/catalogo_finanzas.dart';
import '../domain/consultas_finanzas.dart';
import '../domain/medidores_finanzas.dart';
import '../domain/movimiento.dart';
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
class FinanzasChat implements ExtensionChatLocal {
  FinanzasChat({
    required MovimientosRepository movimientos,
    required CatalogoFinanzasRepository catalogo,
    PlanificacionRepository? planificacion,
    DateTime Function()? hoy,
  }) : _movs = movimientos,
       _catalogo = catalogo,
       _plan = planificacion,
       _hoy = hoy ?? _hoyLima;

  final MovimientosRepository _movs;
  final CatalogoFinanzasRepository _catalogo;
  final PlanificacionRepository? _plan;
  final DateTime Function() _hoy;

  /// Pregunta abierta: falta el monto, o confirmar un borrado.
  _Pendiente? _pendiente;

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
      'mes» o «borra el último gasto».';

  @override
  Future<ChatTurno?> intentar(String mensaje) async {
    final p = _pendiente;
    _pendiente = null;
    if (p != null) {
      final r = await _resolver(p, mensaje);
      if (r != null) return r;
    }

    final limpio = normalizarTexto(mensaje)
        .replaceAll(RegExp(r'[¿?¡!.,]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (_rePorPagar.hasMatch(limpio)) return _porPagar();
    if (_reCierreMes.hasMatch(limpio)) return _cierreMes();

    final consulta = detectarConsultaFinanzas(mensaje);
    if (consulta != null) return _consultar(consulta);

    if (_reBorrarUltimo.hasMatch(limpio)) return _pedirBorrarUltimo(limpio);

    if (!tieneVerboDePlata(mensaje)) return null;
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
      nuevo = await guardarListo(_movs, listo);
    } catch (_) {
      return _turno(
        'No pude guardarlo ahorita (¿sin internet?). Inténtalo de nuevo en un '
        'rato o regístralo desde Finanzas.',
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
        presupuestos: await _plan?.listarPresupuestos() ?? const [],
        arbol: ctx.arbol,
        hoy: _hoy(),
        soles: montoSoles,
      );
    } catch (_) {}
    return _turno(
      'Listo, anoté $texto.${aviso == null ? '' : ' $aviso'} '
      'Si algo no va, dime «borra el último».',
      tablas: tablas,
      tools: const ['crear_movimiento'],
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
    return _turno(
      responderConsulta(
        c,
        movimientos: ctx.movimientos,
        arbol: ctx.arbol,
        cuentas: ctx.cuentas,
        hoy: _hoy(),
      ),
    );
  }

  // ── Pagos programados ────────────────────────────────────────────────────

  static final RegExp _rePorPagar = RegExp(
    r'^(?:que|cuales|cuanto)\s+(?:pagos?\s+)?(?:me\s+)?(?:toca|tocan|tengo\s+que|'
    r'falta|faltan)\s+pagar\b|^(?:mis\s+)?(?:pagos|cuentas)\s+(?:programados|'
    r'pendientes|por\s+pagar)\b|^que\s+pagos\s+tengo\b',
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
    final proximos = todos
        .where((p) => p.activo && p.tipo.esGasto && !p.proximaFecha.isAfter(limite))
        .toList()
      ..sort((a, b) => a.proximaFecha.compareTo(b.proximaFecha));
    if (proximos.isEmpty) {
      return _turno(todos.isEmpty
          ? 'No tienes pagos programados. Agrégalos en Finanzas, en «Pagos programados».'
          : 'Nada por pagar en los próximos 7 días.');
    }
    final total = proximos.fold<double>(0, (s, p) => s + p.monto);
    final lista = proximos.map((p) {
      final cuando = p.proximaFecha.isBefore(hoy)
          ? 'vencido'
          : diaRelativo(p.proximaFecha, hoy) == 'hoy'
          ? 'hoy'
          : 'el ${p.proximaFecha.day}';
      return '${p.nombre} ${montoSoles(p.monto)} ($cuando)';
    }).join(', ');
    return _turno('En los próximos 7 días: $lista. Total ${montoSoles(total)}.');
  }

  // ── Proyección del mes ───────────────────────────────────────────────────

  static final RegExp _reCierreMes = RegExp(
    r'^(?:como|con\s+cuanto)\s+(?:cierro|termino|acabo|voy\s+a\s+cerrar|'
    r'voy\s+a\s+terminar)\s+(?:el\s+)?mes\b|^(?:mi\s+)?proyeccion\b|'
    r'^me\s+alcanza\s+(?:la\s+plata|el\s+dinero|para\s+el\s+mes)\b',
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
      b.write(' Eso ya incluye ${montoSoles(p.programadosGasto)} de pagos '
          'programados que faltan.');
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
    final n = normalizarTexto(respuesta).replaceAll(RegExp(r'[.!¡]+$|^[¡!]+'), '').trim();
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
        final si = n == normalizarTexto(_si) ||
            n == '1' ||
            RegExp(r'^(si|sí|dale|ya|borralo|ok|claro)\b').hasMatch(n);
        final no = n == normalizarTexto(_no) ||
            n == '2' ||
            RegExp(r'^(no|dejalo|nada|cancela)\b').hasMatch(n);
        if (no) return _turno('Va, no borré nada.');
        if (!si) return null;
        try {
          await _movs.borrar(p.movimiento.id);
        } catch (_) {
          return _turno('No pude borrarlo ahorita. Hazlo desde Finanzas.');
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
  }) => ChatTurno(
    respuesta: respuesta,
    toolsUsadas: tools,
    tablasCambiadas: tablas,
    opciones: opciones,
  );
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
