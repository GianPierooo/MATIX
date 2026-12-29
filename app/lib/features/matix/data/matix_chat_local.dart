import '../../../core/comandos/fechas_ampliadas.dart';
import '../../../core/comandos/fechas_es.dart' as fechas;
import '../../../core/comandos/ruta_rapida.dart' as ruta;
import '../../asistente/aprendizaje/aprendizaje_repository.dart';
import '../../asistente/aprendizaje/palabras.dart';
import '../../asistente/entender/cosa.dart';
import '../../asistente/consultas/comandos_charla.dart';
import '../../asistente/conversar/asunto.dart';
import '../../asistente/conversar/conversador.dart';
import '../../../widgets/captura_linea.dart' show kAvisoMinutos;
import '../../asistente/conversar/respuestas.dart' show Pregunta, sinEntrada;
import '../../asistente/entender/hora_dudosa.dart';
import '../../eventos/domain/borrador_evento.dart'
    show recordatorioPorDefectoMin;
import '../../asistente/entender/corregir_dicho.dart';
import '../../asistente/entender/direccion_dicha.dart';
import '../../asistente/entender/dicho.dart';
import '../../asistente/habitos/habito_dicho.dart';
import '../../asistente/habitos/habitos_voz.dart';
import '../../asistente/entender/aprendido.dart';
import '../../asistente/entender/entender.dart';
import '../../asistente/entender/sueno_dicho.dart' show horasDeSueno;
import '../../asistente/entender/tiempo.dart' show tiemposDe;
import '../../asistente/entender/compartida.dart';
import '../../finanzas/presentation/formato_finanzas.dart' show montoSoles;
import '../../asistente/entender/confirmar.dart';
import '../../asistente/entender/guardar_cosas.dart';
import '../../asistente/entender/confianza.dart';
import '../../asistente/entender/plata_dicha.dart' show montosDichos;
import '../../asistente/entender/relato.dart';
import '../../asistente/entender/ruido.dart';
import '../../asistente/entender/plata_y_metas.dart';
import '../../asistente/entender/por_confirmar.dart';
import '../../asistente/entender/vocabulario.dart' show Control, controlDicho, reConQue;
import '../../asistente/nlu/compuestos.dart';
import '../../asistente/nlu/difuso.dart';
import '../../asistente/nlu/memoria.dart';
import '../../asistente/nlu/normalizar.dart';
import '../../asistente/nlu/ordenes.dart';
import '../../asistente/nlu/preguntas.dart';
import '../../asistente/nlu/tema_pregunta.dart';
import '../../eventos/domain/evento.dart' show Evento;
import '../../agenda/domain/orden_evento.dart' show OrdenAgendar;
import '../../nutricion/domain/registro.dart' show Comida;
import '../../asistente/registro/comando_matix.dart';
import '../../atajos/data/atajos_repository.dart';
import '../../atajos/domain/atajo.dart';
import '../../finanzas/application/finanzas_chat.dart';
import '../../finanzas/domain/captura_rapida.dart' show parsearMovimiento;
import '../../finanzas/domain/catalogo_finanzas.dart' show ArbolCategorias;
import '../../finanzas/domain/deudas.dart' show AccionDeuda, DireccionDeuda, OrdenDeuda, clavePersona, detectarDeuda;
import '../../finanzas/domain/movimiento.dart' show TipoMovimiento;
import '../../finanzas/domain/pagos.dart' show fechaDePago;
import '../../finanzas/domain/planificacion.dart' show Frecuencia;
import '../../tareas/data/tareas_repository.dart';
import '../../tareas/domain/ordenes_tareas.dart';
import '../../tareas/domain/tarea.dart';
import '../domain/mensaje.dart';
import '../domain/respuesta_asistente.dart';
import '../providers/navegacion_matix_provider.dart';
import 'extension_chat_local.dart';
import 'matix_chat_repository.dart';

part 'matix_chat_local_asistente.dart';
part 'matix_chat_local_cosas.dart';
part 'matix_chat_local_habitos.dart';
part 'matix_chat_local_palabras.dart';
part 'matix_chat_local_voltear.dart';

/// Crea un apunte (lo inyecta el provider; vive en la sección de apuntes).
typedef CrearApunte = Future<String?> Function(String titulo);

/// El chat de Matix SIN cerebro y SIN IA (Plan_Sin_Servidor, Fase 1.4/1.5).
///
/// Entiende frases cortas y deterministas, por texto o por voz:
/// - crear: "crea tarea X mañana a las 5pm", "recuérdame X el viernes";
/// - consultar: "qué tareas tengo hoy", "mis pendientes";
/// - sobre una tarea existente: completar, reabrir, mover de fecha, borrar
///   (a la papelera) y restaurar, buscándola por su título;
/// - "anota: X" (apunte) y saludos.
///
/// Nunca adivina: si la hora no dice a. m./p. m. lo pregunta con opciones, y
/// si el título encaja con varias tareas pide elegir. Lo que no entiende lo
/// dice claro y explica qué frases sí funcionan. Las reglas de las tareas
/// (repetición, papelera) las pone la base, no este archivo.
class MatixChatLocal implements MatixChatRepository {
  MatixChatLocal({
    required TareasRepository tareas,
    CrearApunte? crearApunte,
    DateTime Function()? reloj,
    List<ExtensionChatLocal> extensiones = const [],
    List<ComandoMatix> comandos = const [],
    AtajosRepository? atajos,
    AprendizajeRepository? aprendizaje,
    GuardadorCosas? guardador,
    Future<DatosAreas> Function()? datosAreas,
    Conversador? conversador,
    ConfirmacionPendiente? porConfirmar,
    Future<bool> Function()? confirmar,
    HabitosVoz? habitosVoz,
  }) : _tareas = tareas,
       _porConfirmar = porConfirmar ?? ConfirmacionPendiente(),
       _pideConfirmar = confirmar,
       _habitosVoz = habitosVoz,
       _conversador = conversador,
       _guardador = guardador,
       _datosAreas = datosAreas,
       _atajos = atajos,
       _aprendizaje = aprendizaje,
       _crearApunte = crearApunte,
       _reloj = reloj ?? fechas.ahoraLima,
       _extensiones = extensiones {
    _armarRegistro(comandos);
    for (final e in extensiones) {
      // Por el camino que sea, una deuda dicha pasa por la tarjeta.
      if (e is FinanzasChat) {
        e.antesDeDeuda = (m, o) async => await _confirma()
            ? _mostrarTarjeta(m, [
                Cosa(tipo: TipoCosa.deuda, texto: m, titulo: m, deuda: o),
              ])
            : null;
      }
    }
  }

  /// Hábitos diarios por voz; null = apagado.
  final HabitosVoz? _habitosVoz;

  /// Lo último que se hizo con un hábito, por si lo corrige enseguida.
  List<_HabitoReciente> _habitosRecientes = const [];
  bool _sinHabitos = false;

  /// Lo entendido que espera un "Guardar".
  final ConfirmacionPendiente _porConfirmar;

  /// "Confirmar pagos y deudas antes de guardar"; null = apagado.
  final Future<bool> Function()? _pideConfirmar;

  /// Lo confirmado que no se pudo escribir (sin internet).
  final _fallidas = <Cosa>[];

  Future<bool> _confirma() async {
    try {
      return await _pideConfirmar?.call() ?? false;
    } catch (_) {
      return true;
    }
  }

  /// Los botones de la tarjeta: se atienden aunque haya otra pregunta abierta.
  static const guardarTarjeta = 'Guárdalo';
  static const cancelarTarjeta = 'Mejor no lo guardes';

  /// Lo último que dijo Matix fue sobre la tarjeta: "sí" es para ella.
  bool _preguntaTarjeta = false;
  bool _tarjetaRecordada = false;

  /// Registro único de comandos (docs/Asistente_Sin_IA.md, fase 1): lo que
  /// el chat entiende sale de aquí. Las otras áreas (agenda...) se suman con
  /// `comandos:` o registrando en [registro].
  final registro = RegistroComandos();

  /// Memoria corta de la conversación: lo último creado o nombrado, para
  /// "muévelo", "bórralo" o "lo de mañana" (nada se guarda fuera del chat).
  final memoria = MemoriaConversacion();

  /// Prioridades: las extensiones van primero (como siempre: plata, comida),
  /// luego los [comandos] de otras áreas, luego tareas y apuntes.
  static const prioridadExtensiones = 1000;
  static const prioridadRutaRapida = 100;

  /// "ya compré el pan": va antes que Plata (1000) y Comida (990); si no hay
  /// una tarea pendiente que calce, declina y la frase sigue como gasto.
  static const prioridadYaHice = 1010;
  static const prioridadOrdenesTareas = 90;
  static const prioridadReferencias = 95;

  /// Crear tarea con fecha ampliada: justo antes de `crear_tarea` (100).
  static const prioridadFechasAmpliadas = 101;
  static const prioridadMeridiano = 10;

  void _armarRegistro(List<ComandoMatix> extra) {
    var p = prioridadExtensiones;
    for (final e in _extensiones) {
      if (e is ExtensionConComandos) {
        registro.registrarTodos(e.comandos(prioridad: p));
      } else {
        // Extensión sin comandos declarados: se prueba siempre, en su turno.
        final nombre = 'extension_${registro.comandos.length}';
        registro.registrar(
          ComandoMatix(
            nombre: nombre,
            dominio: 'extension',
            descripcion: 'Extensión sin comandos declarados.',
            riesgo: Riesgo.segura,
            reconocer: (m, _) => Reconocimiento(nombre, puntaje: 0),
            handler: (r, c) => e.intentar(c.mensaje),
            prioridad: p,
            grupo: nombre,
          ),
        );
      }
      p -= 10;
    }
    registro.registrarTodos(extra);
    registro.registrarTodos(comandosTareas());
    registro.registrarTodos(_comandosReferencia());
    registro.registrarTodos(_comandosFechas());
    registro.registrar(_comandoYaHice());
  }

  /// Los comandos de tareas, apuntes y saludos, con su handler.
  List<ComandoMatix> comandosTareas() {
    ruta.IntencionRapida? rapida(String m, DateTime a) =>
        ruta.detectar(m, ahora: a);
    Reconocedor deRuta(String tipo, [String? nombre]) => (m, a) {
      final i = rapida(m, a);
      if (i == null || i.tipo != tipo || i.nombre != nombre) return null;
      return Reconocimiento(
        nombre ?? tipo,
        entidades: i.args ?? const {},
        dato: i,
      );
    };
    Future<ChatTurno?> ejecutarRuta(Reconocimiento r, ContextoComando c) =>
        _ejecutar(r.dato! as ruta.IntencionRapida, c.ahora);
    Reconocedor deOrden(AccionTarea accion, String nombre) => (m, a) {
      final o = detectarOrdenTarea(m, a);
      if (o == null || o.accion != accion) return null;
      return Reconocimiento(
        nombre,
        entidades: {'tarea': o.consulta, 'fecha': o.nuevaFecha},
        dato: o,
      );
    };
    Future<ChatTurno?> ejecutarOrden(Reconocimiento r, ContextoComando c) =>
        _ordenar(r.dato! as OrdenTarea, c.ahora);
    ComandoMatix orden(
      AccionTarea accion,
      String nombre,
      String descripcion,
      List<String> verbos, {
      Riesgo riesgo = Riesgo.segura,
      List<String> ejemplos = const [],
    }) => ComandoMatix(
      nombre: nombre,
      dominio: 'tareas',
      descripcion: descripcion,
      riesgo: riesgo,
      reconocer: deOrden(accion, nombre),
      handler: ejecutarOrden,
      verbos: verbos,
      sustantivos: const ['tarea'],
      entidades: const ['tarea'],
      tablas: const ['tareas'],
      ejemplos: ejemplos,
      prioridad: prioridadOrdenesTareas,
    );
    return [
      ComandoMatix(
        nombre: 'saludo',
        dominio: 'charla',
        descripcion: 'Saludos, gracias y afirmaciones cortas.',
        riesgo: Riesgo.segura,
        reconocer: deRuta('saludo'),
        handler: ejecutarRuta,
        verbos: const ['hola', 'gracias', 'ok'],
        ejemplos: const ['hola', 'buenos días', 'gracias'],
        prioridad: prioridadRutaRapida,
      ),
      ComandoMatix(
        nombre: 'crear_apunte',
        dominio: 'apuntes',
        descripcion: 'Guarda un apunte («anota: X»).',
        riesgo: Riesgo.segura,
        reconocer: (m, a) =>
            deRuta('tool', 'crear_apunte')(m, a) ?? _anotaExplicito(m),
        handler: ejecutarRuta,
        verbos: const ['anota', 'apunta'],
        sustantivos: const ['apunte', 'nota', 'idea'],
        entidades: const ['titulo'],
        tablas: const ['apuntes'],
        ejemplos: const ['anota: idea para el proyecto'],
        prioridad: prioridadRutaRapida,
      ),
      ComandoMatix(
        nombre: 'crear_tarea',
        dominio: 'tareas',
        descripcion: 'Crea una tarea, con fecha y hora si las dice.',
        riesgo: Riesgo.segura,
        reconocer: deRuta('tool', 'crear_tarea'),
        handler: ejecutarRuta,
        verbos: const ['crea', 'agrega', 'pon', 'recuerdame', 'agenda'],
        sustantivos: const ['tarea', 'pendiente', 'recordatorio'],
        entidades: const ['titulo', 'fecha'],
        tablas: const ['tareas'],
        ejemplos: const ['recuérdame llamar al banco mañana a las 3pm'],
        prioridad: prioridadRutaRapida,
      ),
      ComandoMatix(
        nombre: 'consultar_tareas',
        dominio: 'tareas',
        descripcion: 'Lista las tareas pendientes de un periodo.',
        riesgo: Riesgo.segura,
        reconocer: deRuta('tool', 'consultar_tareas'),
        handler: ejecutarRuta,
        verbos: const ['tengo', 'que'],
        sustantivos: const ['tareas', 'pendientes'],
        entidades: const ['periodo'],
        ejemplos: const ['qué tareas tengo hoy', 'mis pendientes'],
        prioridad: prioridadRutaRapida,
      ),
      orden(
        AccionTarea.completar,
        'completar_tarea',
        'Marca una tarea como hecha.',
        const ['completa', 'termine', 'ya hice'],
        ejemplos: const ['completa la tarea pagar la luz'],
      ),
      orden(
        AccionTarea.reabrir,
        'reabrir_tarea',
        'Reabre una tarea completada.',
        const ['reabre', 'desmarca'],
        ejemplos: const ['reabre la tarea leer'],
      ),
      orden(
        AccionTarea.mover,
        'mover_tarea',
        'Cambia la fecha de una tarea.',
        const ['mueve', 'pasa', 'cambia'],
        ejemplos: const ['mueve la tarea dentista para el viernes'],
      ),
      orden(
        AccionTarea.borrar,
        'borrar_tarea',
        'Manda una tarea a la papelera (se puede restaurar).',
        const ['borra', 'elimina', 'quita'],
        riesgo: Riesgo.consecuente,
        ejemplos: const ['borra la tarea comprar pan'],
      ),
      orden(
        AccionTarea.restaurar,
        'restaurar_tarea',
        'Saca una tarea de la papelera.',
        const ['restaura', 'recupera'],
        ejemplos: const ['restaura la tarea X'],
      ),
      ComandoMatix(
        nombre: 'aclarar_meridiano',
        dominio: 'tareas',
        descripcion: 'Pregunta a. m. o p. m. cuando la hora no lo dice.',
        riesgo: Riesgo.segura,
        reconocer: (m, a) {
          final d = _meridianoAmbiguo(m, a);
          return d == null
              ? null
              : Reconocimiento('aclarar_meridiano', dato: d);
        },
        handler: (r, c) async => _preguntarMeridiano(r.dato! as _Meridiano),
        entidades: const ['hora'],
        prioridad: prioridadMeridiano,
      ),
    ];
  }

  final TareasRepository _tareas;

  /// Guarda lo que separa el motor de `asistente/entender`. Sin él (tests
  /// viejos) el chat solo usa el registro de comandos.
  final GuardadorCosas? _guardador;
  final Future<DatosAreas> Function()? _datosAreas;
  final CrearApunte? _crearApunte;
  final DateTime Function() _reloj;

  /// Secciones que enseñan frases propias (Nutrición...). Ver
  /// `extension_chat_local.dart`.
  final List<ExtensionChatLocal> _extensiones;

  /// Atajos que Matix aprendió de Gian (sin IA). Si es null, lo que no
  /// entiende solo muestra la ayuda.
  final AtajosRepository? _atajos;

  /// Lo que aprende de las correcciones (fase 6); null en tests viejos.
  final AprendizajeRepository? _aprendizaje;

  /// Pregunta lo que falta después de guardar; null: no pregunta nada.
  final Conversador? _conversador;

  /// Pregunta abierta del turno anterior (meridiano o elegir tarea).
  _Espera? _espera;

  /// Lo último que se guardó de un solo tiro, por si lo corrige enseguida
  /// ("no, mejor a las 6", "eran 40").
  ({String frase, Cosa cosa, DeshacerAccion deshacer, DateTime cuando})? _ultima;

  /// Deudas recién guardadas, por si estaban al revés.
  List<_DeudaReciente> _deudasRecientes = const [];

  /// Lo último que dijo y quedó anotado o en la tarjeta.
  ({String frase, DateTime cuando})? _fraseReciente;

  /// Lo último que dijo y la palabra que acaba de aprender.
  _Dicha? _dichaAntes;
  Palabra? _recienAprendida;

  /// Un nombre que pudo ser cualquiera de dos: se pregunta.
  ({String oida, List<String> cuales})? _parejos;

  /// En esta frase cambió una palabra: si es de plata, se ve antes.
  bool _palabrasCambiadas = false;

  /// Lo último guardado, de una o de varias cosas, para "deshaz eso".
  ({DeshacerAccion deshacer, List<String> tablas, DateTime cuando})?
  _deshacible;

  static const String ayuda =
      'Por ahora entiendo frases cortas como: «crea tarea pagar la luz el '
      '15», «recuérdame llamar al banco mañana a las 3pm», «qué tareas tengo '
      'hoy», «completa la tarea pagar la luz», «mueve la tarea dentista para el '
      'viernes», «borra la tarea X», «restaura la tarea X» o «anota: una idea». '
      'Para lo demás, usa las secciones de la app.';

  @override
  Future<ChatTurno> enviar({
    required List<Mensaje> historial,
    required String mensaje,
    List<String> imagenes = const [],
    String? documentoNombre,
    String? documentoTexto,
    String? idempotencyKey,
  }) async {
    final antes = _preguntaTarjeta;
    var t = await _conLoQueOye(mensaje, imagenes, documentoTexto);
    if (antes &&
        !t.conTarjeta &&
        !_tarjetaRecordada &&
        _porConfirmar.actual != null &&
        t.opciones == null &&
        !t.respuesta.contains('¿') &&
        !(_conversador?.abierta ?? false)) {
      // Habló de otra cosa: se hace, y lo pendiente no se calla.
      _tarjetaRecordada = true;
      const q = 'Lo de la tarjeta sigue sin guardar. ¿Lo guardo?';
      t = _unir([
        t,
        const ChatTurno(
          respuesta: q,
          enPantalla: q,
          toolsUsadas: [],
          tablasCambiadas: [],
        ),
      ]);
    }
    if (t.tablasCambiadas.isNotEmpty ||
        t.conTarjeta ||
        t.toolsUsadas.contains('poner_alarma')) {
      final r = _fraseReciente;
      // "perdón eran 80": sigue siendo sobre lo mismo.
      _fraseReciente = (
        frase: r != null && aclararCorreccion(mensaje, r.frase) != null
            ? '${r.frase}, $mensaje'
            : mensaje,
        cuando: _reloj(),
      );
    }
    _preguntaTarjeta = t.conTarjeta;
    _loQueDije = t.respuesta;
    _chips = {for (final c in t.correcciones) c.mensaje};
    return t;
  }

  /// Lo que mandan los botones de corregir del último turno: es sobre lo
  /// recién guardado, no una respuesta a la pregunta abierta.
  Set<String> _chips = const {};

  /// Lo último que contestó, para «repite».
  String? _loQueDije;

  /// Lo que se está atendiendo, para saber si dijo una hora.
  String _dicho = '';

  Future<ChatTurno> _enviar(
    String mensaje,
    List<String> imagenes,
    String? documentoTexto,
  ) async {
    if (imagenes.isNotEmpty || (documentoTexto?.isNotEmpty ?? false)) {
      _espera = null;
      return _turno(
        'Todavía no puedo leer imágenes ni '
        'documentos. Cuéntame en una frase qué quieres anotar.',
      );
    }
    final ahora = _reloj();
    final antes = _fraseReciente;
    final reciente = antes != null && ahora.difference(antes.cuando).inMinutes.abs() <= 10
        ? antes.frase
        : null;
    // Una corrección dicha a la carrera, en su forma corta.
    final aclarada = _chips.contains(mensaje) ? null : aclararCorreccion(mensaje, reciente);
    final original = mensaje;
    mensaje = aclarada ?? mensaje;
    _dicho = mensaje;
    // Paso 1 del pipeline: sin llamado, muletillas ni números en palabras.
    final limpio = prepararFrase(quitarRuido(mensaje));
    await _porConfirmar.cargar();
    if (_porConfirmar.actual != null &&
        (mensaje == guardarTarjeta || mensaje == cancelarTarjeta)) {
      return _resolverTarjeta(guardar: mensaje == guardarTarjeta, ahora);
    }
    final espera = _espera;
    _espera = null;
    if (espera != null) {
      final r = await _resolverEspera(espera, limpio, ahora);
      if (r != null) return r;
    }
    if (!_chips.contains(original)) {
      final v = await _voltearDeudas(original, ahora) ?? await _quitarAlarma(original, ahora);
      if (v != null) return v;
    }
    if (_porConfirmar.actual != null && !(_conversador?.abierta ?? false)) {
      final r = await _contestarTarjeta(limpio, ahora);
      if (r != null) return r;
    }

    if (!_sinHabitos) {
      final h = await _porHabitos(original, ahora);
      if (h != null) return h;
    }

    final charla = _conversador;
    if (charla != null) {
      if (charla.abierta) {
        final d = await _deshacerDicho(limpio, ahora);
        if (d != null) return d;
      }
      final paso =
          charla.abierta &&
              _chips.contains(mensaje) &&
              !mensaje.startsWith('ponla en la categoría') &&
              !Conversador.esAjuste(mensaje)
          ? const PasoCharla.otraCosa()
          : await charla.responder(mensaje, ahora, memoria: memoria);
      if (paso != null && paso.otraCosa) {
        // Algo distinto a mitad de la charla: se anota y se retoma.
        return charla.volver(await _otraCosa(mensaje, ahora), ahora);
      }
      final t = paso?.turno;
      if (t != null) {
        _ultima = null;
        final u = t.deshacer;
        if (u != null) {
          _deshacible = (deshacer: u, tablas: t.tablasCambiadas, cuando: ahora);
        }
        return t;
      }
      if (_tengoCosas.hasMatch(fechas.normFecha(limpio).trim())) {
        return _turno(
          'Cuéntame, ¿qué es? Dímelo con tus palabras, una cosa o varias.',
        );
      }
    }

    final atajo =
        await _buscarAtajo(mensaje) ??
        (limpio == mensaje ? null : await _buscarAtajo(limpio));
    if (atajo != null) {
      final t = await _usarAtajo(atajo, ahora);
      if (t != null) return t;
    }

    if (aclarada != null &&
        reciente == null &&
        _ultima == null &&
        memoria.ultimo(ahora: ahora) == null) {
      return _turno('No tengo nada recién anotado que cambiar. ¿De qué me hablas?');
    }

    final deshecho = await _deshacerDicho(limpio, ahora);
    if (deshecho != null) return deshecho;

    final corregido = await _corregirUltima(mensaje, ahora);
    if (corregido != null) return corregido;

    final entendido =
        await _porCosas(mensaje, limpio, ahora) ??
        (soloMencionaPlata(mensaje, ahora)
            ? null
            : await _entender(limpio, ahora));
    if (entendido != null) {
      if (_espera == null) await _esperarQuien(limpio, entendido);
      _recordarUltima(mensaje, entendido, ahora);
      return charla == null
          ? entendido
          : _empezarCharla(charla, mensaje, entendido, ahora);
    }

    if (fechas.haySenalDeFecha(limpio) && _pareceCrear(limpio)) {
      return _turno(
        'No me quedó clara la fecha y prefiero no adivinar. '
        'Dímela así: «mañana a las 5pm», «el viernes» o «el 15 de agosto».',
      );
    }
    return _sinEntender(mensaje, ahora);
  }

  /// Baja: si trae algo se guarda tal cual por revisar; si no, se pregunta.
  Future<ChatTurno> _sinEntender(String mensaje, DateTime ahora) async {
    if (_guardador?.crearApunte == null || !traeAlgo(mensaje, ahora)) {
      return _preguntarQueQuiso(mensaje);
    }
    _aprendizaje?.anotarNoEntendido(mensaje).catchError((_) {});
    return _porRevisarLuego(mensaje);
  }

  static final _tengoCosas = RegExp(
    r'^(?:hoy\s+)?(?:tengo|hay)\s+(?:algo|(?:una|muchas|varias|mil|unas|un\s+monton\s+de)?\s*cosas?)(?:\s+pendientes?)?\s+(?:que|por|para)\s+hacer(?:\s+hoy)?$',
  );

  /// Lo que quedó a medias, para retomarlo al abrir el chat.
  Future<ChatTurno?> pendiente() async {
    final charla = await _conversador?.pendiente(_reloj());
    await _porConfirmar.cargar();
    if (_porConfirmar.actual == null) return charla;
    final t = await _preguntarTarjeta('Esto quedó sin guardar.');
    _preguntaTarjeta = charla == null;
    return charla ?? t;
  }

  Future<ChatTurno> _otraCosa(String mensaje, DateTime ahora) async {
    final m = sinEntrada(mensaje);
    final limpio = prepararFrase(quitarRuido(m));
    final t = await _porCosas(m, limpio, ahora) ?? await _entender(limpio, ahora);
    if (t == null) return _sinEntender(m, ahora);
    _recordarUltima(m, t, ahora);
    _ultima = null; // "mejor el viernes" es de la charla, no de esto
    return t;
  }

  /// Si se guardó UNA tarea o un plan, pregunta lo que falta.
  Future<ChatTurno> _empezarCharla(
    Conversador charla,
    String mensaje,
    ChatTurno t,
    DateTime ahora,
  ) async {
    final r = memoria.ultimo(ahora: ahora);
    // Los botones para cambiar la hora siguen abajo; una sola pregunta a la vez.
    final base = ChatTurno(
      respuesta: t.respuesta
          .replaceFirst(' ¿Era otra hora? Toca la corrección de abajo.', ''),
      toolsUsadas: t.toolsUsadas,
      tablasCambiadas: t.tablasCambiadas,
      opciones: t.opciones,
      guardado: t.guardado,
      tarjetas: t.tarjetas,
      correcciones: t.correcciones,
      deshacer: t.deshacer,
    );
    final cs = segunLoAprendido(entender(mensaje, ahora), _aprendizaje);
    if (cs.length != 1 ||
        cs.single.tipo != TipoCosa.tarea && cs.single.tipo != TipoCosa.evento ||
        r == null ||
        r.cuando != ahora ||
        !t.toolsUsadas.any((x) => x == 'crear_tarea' || x == 'crear_evento') ||
        t.opciones != null ||
        base.respuesta.contains('¿')) {
      if (t.tablasCambiadas.isNotEmpty) await charla.cerrar();
      return t;
    }
    final turno = await charla.empezar(
      cs.single,
      esEvento: r.tipo == 'evento',
      id: r.id,
      base: base,
      ahora: ahora,
    );
    // "de la noche" es la respuesta a la pregunta, no al botón.
    if (charla.charla?.actual == Pregunta.mitad) _espera = null;
    return turno;
  }

  /// El registro de comandos (con pedidos compuestos y empates). null si
  /// ningún comando entiende la frase. No mira atajos.
  Future<ChatTurno?> _entender(String mensaje, DateTime ahora) =>
      _entenderTodo(mensaje, ahora);

  // ── Atajos aprendidos (sin IA) ───────────────────────────────────────────

  /// Opciones que ofrece Matix cuando no entiende. El orden importa: también
  /// se puede responder con el número.
  static const opcionTarea = 'Crear una tarea con eso';
  static const opcionApunte = 'Guardarlo como apunte';
  static const opcionPendientes = 'Ver mis pendientes';
  static const opcionOtraFrase = 'Te lo digo con otra frase';
  static const opcionNada = 'Nada, déjalo';
  static const opcionesAprender = [
    opcionTarea,
    opcionApunte,
    opcionPendientes,
    opcionOtraFrase,
    opcionNada,
  ];

  /// Frases más largas que esto no se guardan como atajo (no son atajos).
  static const largoMaxAtajo = 120;

  Future<Atajo?> _buscarAtajo(String mensaje) async {
    final repo = _atajos;
    if (repo == null) return null;
    try {
      return await repo.buscar(mensaje);
    } catch (_) {
      return null; // un fallo de la copia local no puede dejar mudo al chat
    }
  }

  Future<ChatTurno?> _usarAtajo(Atajo a, DateTime ahora) async {
    final p = a.parametros;
    ChatTurno? t;
    switch (a.comando) {
      case Atajo.cmdFrase:
        final frase = (p['frase'] ?? '').toString();
        if (frase.isNotEmpty) t = await _entender(frase, ahora);
      case Atajo.cmdCrearTarea:
        final titulo = (p['titulo'] ?? '').toString();
        if (titulo.isNotEmpty) t = await _crearTarea(titulo, null, ahora);
      case Atajo.cmdCrearApunte:
        final titulo = (p['titulo'] ?? '').toString();
        if (titulo.isNotEmpty) t = await _guardarApunte(titulo);
    }
    if (t != null) {
      try {
        await _atajos?.marcarUso(a);
      } catch (_) {}
    }
    return t;
  }

  ChatTurno _preguntarQueQuiso(String mensaje) {
    // Lo no entendido va a la base para mejorar los reconocedores (nunca a
    // logs). Sin esperar: no frena la respuesta.
    _aprendizaje?.anotarNoEntendido(mensaje).catchError((_) {});
    final frase = normalizarFrase(mensaje);
    if (_atajos == null || frase.isEmpty || mensaje.length > largoMaxAtajo) {
      return _turno(_ayudaCompleta, noEntendido: true);
    }
    _espera = _EsperaAtajo(mensaje);
    const pregunta = '¿Qué quisiste decir?';
    return _turno(
      'No entendí «${mensaje.trim()}». ¿Qué quisiste decir? Elige una opción '
      'y la recuerdo para la próxima.',
      opciones: const BloqueOpciones(
        pregunta: pregunta,
        opciones: opcionesAprender,
        tipo: 'seleccion_unica',
      ),
      noEntendido: true,
    );
  }

  /// Respuesta a «¿Qué quisiste decir?». null si no eligió ninguna opción
  /// (entonces el mensaje se procesa normal y no se aprende nada).
  Future<ChatTurno?> _resolverAtajo(
    _EsperaAtajo e,
    String respuesta,
    DateTime ahora,
  ) async {
    final elegida = _opcionElegida(respuesta);
    final original = e.frase.trim();
    switch (elegida) {
      case opcionTarea:
        await _aprender(e.frase, Atajo.cmdCrearTarea, {'titulo': original});
        return _conAviso(await _crearTarea(original, null, ahora), e.frase);
      case opcionApunte:
        if (_crearApunte == null) return _turno(ayuda);
        await _aprender(e.frase, Atajo.cmdCrearApunte, {'titulo': original});
        return _conAviso(await _guardarApunte(original), e.frase);
      case opcionPendientes:
        const frase = 'mis pendientes';
        await _aprender(e.frase, Atajo.cmdFrase, {'frase': frase});
        final t = await _entender(frase, ahora);
        return t == null ? _turno(ayuda) : _conAviso(t, e.frase);
      case opcionOtraFrase:
        _espera = _EsperaFrase(e.frase);
        return _turno(
          'Dale. Escríbeme cómo lo dirías con una frase que ya '
          'entienda, por ejemplo «qué tareas tengo hoy» o «crea tarea pagar '
          'la luz». La guardo para «$original».',
        );
      case opcionNada:
        return _turno('Listo, no guardo nada.');
    }
    return null;
  }

  /// Gian escribió la frase equivalente. Si la entiendo, la aprendo y la
  /// ejecuto; si no, se lo digo y sigo esperando.
  Future<ChatTurno?> _resolverFrase(
    _EsperaFrase e,
    String respuesta,
    DateTime ahora,
  ) async {
    if (_opcionElegida(respuesta) == opcionNada) {
      return _turno('Listo, no guardo nada.');
    }
    final t = await _entender(respuesta, ahora);
    if (t == null) {
      _espera = e;
      return _turno(
        'Esa tampoco la entiendo. Prueba con algo como «qué '
        'tareas tengo hoy», «crea tarea X» o «anota: X». Si prefieres, '
        'dime «nada».',
      );
    }
    await _aprender(e.frase, Atajo.cmdFrase, {'frase': respuesta.trim()});
    return _conAviso(t, e.frase);
  }

  String? _opcionElegida(String respuesta) {
    final r = normalizarFrase(respuesta);
    final n = int.tryParse(r);
    if (n != null && n >= 1 && n <= opcionesAprender.length) {
      return opcionesAprender[n - 1];
    }
    for (final o in opcionesAprender) {
      if (normalizarFrase(o) == r) return o;
    }
    if (RegExp(r'^(nada|dejalo|olvidalo|ninguna|no)$').hasMatch(r)) {
      return opcionNada;
    }
    return null;
  }

  Future<void> _aprender(
    String original,
    String comando,
    Map<String, dynamic> parametros,
  ) async {
    try {
      await _atajos?.guardar(
        Atajo(
          frase: normalizarFrase(original),
          fraseOriginal: original.trim(),
          comando: comando,
          parametros: parametros,
        ),
      );
    } catch (_) {
      // Si no se pudo guardar, igual se hace lo que pidió.
    }
  }

  ChatTurno _conAviso(ChatTurno t, String original) => ChatTurno(
    respuesta:
        '${t.respuesta} La próxima vez que digas «${original.trim()}» '
        'lo hago directo.',
    toolsUsadas: t.toolsUsadas,
    tablasCambiadas: t.tablasCambiadas,
    opciones: t.opciones,
    guardado: t.guardado,
    tarjetas: t.tarjetas,
    correcciones: t.correcciones,
    deshacer: t.deshacer,
  );

  Future<ChatTurno> _guardarApunte(String titulo) async {
    final crear = _crearApunte;
    if (crear == null) return _turno(ayuda);
    final id = await crear(titulo);
    return _turno(
      'Guardé el apunte «$titulo».',
      tablas: const ['apuntes'],
      tools: const ['crear_apunte'],
      guardado: id == null
          ? null
          : GuardadoChat(tipo: 'apunte', id: id, resumen: titulo),
    );
  }

  String get _ayudaCompleta => _extensiones.isEmpty
      ? ayuda
      : '$ayuda También: ${_extensiones.map((e) => e.ayuda).join(' ')}';

  // ── Ruta rápida ──────────────────────────────────────────────────────────

  Future<ChatTurno> _ejecutar(ruta.IntencionRapida i, DateTime ahora) async {
    if (i.tipo == 'saludo') return _turno(i.mensaje ?? 'Aquí estoy.');
    final args = i.args ?? const <String, dynamic>{};
    switch (i.nombre) {
      case 'crear_tarea':
        return _crearTarea(
          args['titulo'] as String,
          args['vence_en'] as String?,
          ahora,
        );
      case 'crear_apunte':
        return _guardarApunte(args['titulo'] as String);
      case 'consultar_tareas':
        return _consultar(args, i.mensaje ?? '');
    }
    return _turno(ayuda);
  }

  Future<ChatTurno> _crearTarea(
    String titulo,
    String? venceIso,
    DateTime ahora, {
    Repeticion? repeticion,
    int? repeticionDia,
  }) async {
    final vence = venceIso == null ? null : DateTime.parse(venceIso);
    final t = await _tareas.crear(
      titulo: titulo,
      venceEn: vence,
      repeticion: repeticion,
      repeticionDia: repeticionDia,
      // Con hora dicha lleva el mismo aviso que en la hoja de anotar.
      recordarEn: vence != null && entender(_dicho, ahora).any((c) => c.conHora)
          ? vence.subtract(const Duration(minutes: kAvisoMinutos))
          : null,
    );
    memoria.recordar(
      Referente(
        tipo: 'tarea',
        id: t.id,
        titulo: titulo,
        cuando: ahora,
        fecha: vence == null ? null : fechas.ahoraLima(vence),
      ),
    );
    // fraseFecha termina en "a. m."/"p. m.": ya trae el punto final.
    final frase = vence == null
        ? null
        : fraseFecha(fechas.ahoraLima(vence), ahora);
    final cuando = frase == null ? '' : ' para $frase';
    return _turno(
      'Listo, anoté «$titulo»${cuando.isEmpty ? '.' : cuando}',
      tablas: const ['tareas'],
      tools: const ['crear_tarea'],
      guardado: GuardadoChat(
        tipo: 'tarea',
        id: t.id,
        resumen: frase == null ? titulo : '$titulo · $frase',
      ),
      deshacer: DeshacerAccion(
        ejecutar: () async {
          await _tareas.borrar(t.id);
          memoria.olvidar('tarea', t.id);
          return 'Listo, quité «$titulo».';
        },
      ),
    );
  }

  Future<ChatTurno> _consultar(
    Map<String, dynamic> args,
    String periodo,
  ) async {
    final desde = args['vence_desde'] as String?;
    final hasta = args['vence_hasta'] as String?;
    final pendientes =
        (await _tareas.listar()).where((t) {
          if (t.completada) return false;
          if (desde == null) return true;
          final v = t.venceEn;
          if (v == null) return false;
          final dia = fechas.isoPared(fechas.ahoraLima(v)).substring(0, 10);
          return dia.compareTo(desde) >= 0 && dia.compareTo(hasta!) <= 0;
        }).toList()..sort((a, b) {
          final va = a.venceEn, vb = b.venceEn;
          if (va == null && vb == null) return 0;
          if (va == null) return 1;
          if (vb == null) return -1;
          return va.compareTo(vb);
        });
    final ahora = _reloj();
    return _turno(
      fraseConsulta(pendientes.map((t) => t.titulo).toList(), periodo),
      tools: const ['consultar_tareas'],
      tarjetas: [
        TarjetaLista(
          titulo: periodo.isEmpty ? 'Pendientes' : 'Pendientes $periodo',
          vacio: 'Nada pendiente. Bien ahí.',
          total: pendientes.length,
          destino: SeccionMatix.tareas,
          items: [
            for (final t in pendientes.take(maxItemsLista))
              ItemTarjeta(
                texto: t.titulo,
                detalle: t.venceEn == null
                    ? null
                    : fraseFecha(fechas.ahoraLima(t.venceEn!), ahora),
                atrasado:
                    t.venceEn != null &&
                    fechas.ahoraLima(t.venceEn!).isBefore(ahora),
              ),
          ],
        ),
      ],
    );
  }

  /// Filas que muestra la tarjeta de una consulta (el resto se cuenta).
  static const maxItemsLista = 6;

  /// Resumen sin IA (igual que `_frase_consulta_tareas` del cerebro).
  static String fraseConsulta(List<String> titulos, String periodo) {
    final suf = periodo.isEmpty ? '' : ' $periodo';
    if (titulos.isEmpty) return 'No tienes tareas pendientes$suf.';
    final mostrados = titulos.take(8).toList();
    var lista = unirEs(mostrados);
    final resto = titulos.length - mostrados.length;
    if (resto > 0) lista = '$lista, y $resto más';
    final plural = titulos.length == 1 ? 'tarea' : 'tareas';
    return 'Tienes ${titulos.length} $plural$suf: $lista.';
  }

  // ── Órdenes sobre tareas existentes ──────────────────────────────────────

  Future<ChatTurno> _ordenar(OrdenTarea o, DateTime ahora) async {
    if (o.fechaAmbigua) {
      // "mueve X a las 5", "pasa X al finde": fecha ampliada + chip.
      final dicha = interpretarFecha(o.consulta, ahora);
      final l = dicha == null ? null : await _segunLoAprendido(dicha);
      if (l != null && l.textoLimpio.isNotEmpty) {
        final hecho = await _ordenar(
          OrdenTarea(AccionTarea.mover, l.textoLimpio, nuevaFecha: l.inicio),
          ahora,
        );
        return _conLectura(hecho, l, ahora);
      }
      return _turno(
        '¿Para cuándo muevo «${o.consulta}»? Dímelo con día y '
        'hora clara, por ejemplo «para el viernes a las 4pm».',
      );
    }
    final universo = o.accion == AccionTarea.restaurar
        ? await _tareas.listarPapelera()
        : (await _tareas.listar()).where(
            (t) => switch (o.accion) {
              AccionTarea.completar || AccionTarea.mover => !t.completada,
              AccionTarea.reabrir => t.completada,
              _ => true,
            },
          );
    var candidatas = buscarTareas(universo, o.consulta);
    if (candidatas.isEmpty) {
      // Lo que ya confirmó antes ("dentsta" era "llamar al dentista").
      final aprendido = await _aliasSeguro(TipoAlias.termino, o.consulta);
      if (aprendido != null) {
        candidatas = buscarTareas(universo, aprendido);
      }
    }
    if (candidatas.isEmpty) {
      // Por parecido ("dentsta" → "llamar al dentista"): se confirma antes.
      final parecidas = buscarDifuso(universo, o.consulta, (t) => t.titulo);
      if (parecidas.isNotEmpty) {
        return _confirmar(o, parecidas.first, porParecido: o.consulta);
      }
      final donde = o.accion == AccionTarea.restaurar
          ? 'en la papelera'
          : o.accion == AccionTarea.reabrir
          ? 'entre las completadas'
          : 'entre tus pendientes';
      return _turno(
        'No encontré «${o.consulta}» $donde. Dime el título como '
        'aparece en Tareas.',
      );
    }
    if (candidatas.length > 1) {
      final opciones = candidatas.take(5).toList();
      _espera = _EsperaEleccion(o, opciones);
      return _turno(
        'Encontré varias. ¿Cuál?',
        opciones: BloqueOpciones(
          pregunta: '¿Cuál?',
          opciones: [for (final t in opciones) t.titulo],
          tipo: 'seleccion_unica',
        ),
      );
    }
    // Borrar es consecuente: un toque de confirmación.
    if (o.accion == AccionTarea.borrar) return _confirmar(o, candidatas.single);
    return _aplicar(o, candidatas.single, ahora);
  }

  Future<ChatTurno> _aplicar(OrdenTarea o, Tarea t, DateTime ahora) async {
    final vence = t.venceEn == null ? null : fechas.ahoraLima(t.venceEn!);
    if (o.accion == AccionTarea.borrar) {
      memoria.olvidar('tarea', t.id);
    } else {
      memoria.recordar(
        Referente(
          tipo: 'tarea',
          id: t.id,
          titulo: t.titulo,
          cuando: ahora,
          fecha: o.nuevaFecha ?? vence,
        ),
      );
    }
    switch (o.accion) {
      case AccionTarea.completar:
        await _tareas.marcarCompletada(t.id, completada: true);
        final rep = t.repeticion != null && t.venceEn != null
            ? ' Como se repite, ya quedó la siguiente.'
            : '';
        return _turno(
          'Hecho: «${t.titulo}».$rep',
          tablas: const ['tareas'],
          tools: const ['completar_tarea'],
          deshacer: DeshacerAccion(
            ejecutar: () async {
              await _tareas.marcarCompletada(t.id, completada: false);
              return 'Listo, «${t.titulo}» sigue pendiente.';
            },
          ),
        );
      case AccionTarea.reabrir:
        await _tareas.marcarCompletada(t.id, completada: false);
        return _turno(
          'Reabrí «${t.titulo}».',
          tablas: const ['tareas'],
          tools: const ['reabrir_tarea'],
          deshacer: DeshacerAccion(
            ejecutar: () async {
              await _tareas.marcarCompletada(t.id, completada: true);
              return 'Listo, «${t.titulo}» vuelve a estar hecha.';
            },
          ),
        );
      case AccionTarea.mover:
        bool conHora(DateTime d) =>
            !(d.hour == 23 && d.minute == 59) && !(d.hour == 0 && d.minute == 0);
        var f = o.nuevaFecha!;
        final antes = vence != null && conHora(vence) ? vence : null;
        // "para el viernes" no pierde la hora que ya tenía.
        if (!tiemposDe(fechas.normFecha(_dicho)).any((x) => x.hora)) {
          f = DateTime.utc(
            f.year,
            f.month,
            f.day,
            antes?.hour ?? 23,
            antes?.minute ?? 59,
          );
        }
        // El aviso va con la hora nueva, con la misma anticipación. Si lo
        // tenía apagado, sigue apagado.
        final previo = antes == null
            ? const Duration(minutes: kAvisoMinutos)
            : t.recordarEn == null
            ? null
            : t.venceEn!.difference(t.recordarEn!);
        final nueva = fechas.limaAInstante(f);
        await _tareas.actualizar(t.id, {
          'vence_en': nueva.toIso8601String(),
          'recordar_en': !conHora(f) || previo == null
              ? null
              : nueva.subtract(previo).toIso8601String(),
          'bloque_inicio': null,
          'bloque_fin': null,
        });
        return _turno(
          'Moví «${t.titulo}» para ${conHora(f) ? fraseFecha(f, ahora) : fraseFecha(f, ahora).split(' a las ').first}',
          tablas: const ['tareas'],
          tools: const ['editar_tarea'],
          deshacer: DeshacerAccion(
            ejecutar: () async {
              await _tareas.actualizar(t.id, {
                'vence_en': t.venceEn?.toUtc().toIso8601String(),
                'recordar_en': t.recordarEn?.toUtc().toIso8601String(),
                'bloque_inicio': t.bloqueInicio?.toUtc().toIso8601String(),
                'bloque_fin': t.bloqueFin?.toUtc().toIso8601String(),
              });
              return 'Listo, «${t.titulo}» volvió a su fecha.';
            },
          ),
        );
      case AccionTarea.borrar:
        await _tareas.borrar(t.id);
        return _turno(
          'Mandé «${t.titulo}» a la papelera. Si te arrepientes, '
          'dime «restaura la tarea ${t.titulo}».',
          tablas: const ['tareas'],
          tools: const ['eliminar_tarea'],
          deshacer: DeshacerAccion(
            ejecutar: () async {
              await _tareas.restaurar(t.id);
              return 'Listo, «${t.titulo}» volvió a tus tareas.';
            },
          ),
        );
      case AccionTarea.restaurar:
        await _tareas.restaurar(t.id);
        return _turno(
          'Listo, «${t.titulo}» volvió a tus tareas.',
          tablas: const ['tareas'],
          tools: const ['restaurar_tarea'],
          deshacer: DeshacerAccion(
            ejecutar: () async {
              await _tareas.borrar(t.id);
              return 'Listo, «${t.titulo}» volvió a la papelera.';
            },
          ),
        );
    }
  }

  // ── Preguntas abiertas ───────────────────────────────────────────────────

  static final RegExp _aLasN = RegExp(
    r'\ba\s+la?s?\s+(\d{1,2})(?::(\d{2}))?\b',
    caseSensitive: false,
  );

  /// "crea tarea X mañana a las 5": la hora no dice a. m./p. m. Si con
  /// cualquiera de las dos la frase se entiende, lo preguntamos.
  /// Puro: la hora ambigua y las dos lecturas, o null.
  static _Meridiano? _meridianoAmbiguo(String mensaje, DateTime ahora) {
    final m = _aLasN.firstMatch(mensaje);
    if (m == null) return null;
    final h = int.parse(m.group(1)!);
    if (h < 1 || h > 12) return null;
    String con(String mer) =>
        mensaje.replaceRange(m.start, m.end, '${m.group(0)}$mer');
    final am = ruta.detectar(con('am'), ahora: ahora);
    final pm = ruta.detectar(con('pm'), ahora: ahora);
    final ordenAm = am == null ? detectarOrdenTarea(con('am'), ahora) : null;
    final ordenPm = pm == null ? detectarOrdenTarea(con('pm'), ahora) : null;
    final hayAm = am?.nombre == 'crear_tarea' || (ordenAm?.nuevaFecha != null);
    final hayPm = pm?.nombre == 'crear_tarea' || (ordenPm?.nuevaFecha != null);
    if (!hayAm || !hayPm) return null;
    final hora = m.group(2) == null ? '$h' : '$h:${m.group(2)}';
    return _Meridiano(hora, con('am'), con('pm'));
  }

  ChatTurno _preguntarMeridiano(_Meridiano d) {
    final hora = d.hora;
    _espera = _EsperaMeridiano(d.conAm, d.conPm);
    return _turno(
      '¿A las $hora de la mañana o de la tarde?',
      opciones: BloqueOpciones(
        pregunta: '¿A las $hora de la mañana o de la tarde?',
        opciones: ['$hora a. m.', '$hora p. m.'],
        tipo: 'seleccion_unica',
      ),
    );
  }

  Future<ChatTurno?> _resolverEspera(
    _Espera e,
    String respuesta,
    DateTime ahora,
  ) async {
    final r = ruta.normRuta(respuesta);
    switch (e) {
      case _EsperaMeridiano():
        final pm = RegExp(r'\bp\.?\s?m\b|\btarde\b|\bnoche\b').hasMatch(r);
        final am = RegExp(r'\ba\.?\s?m\b|\bmanana\b|\bmadrugada\b').hasMatch(r);
        if (pm == am) return null; // no respondió la pregunta: turno normal
        return enviar(historial: const [], mensaje: pm ? e.conPm : e.conAm);
      case _EsperaEleccion():
        final n = int.tryParse(r.trim());
        Tarea? elegida;
        if (n != null && n >= 1 && n <= e.opciones.length) {
          elegida = e.opciones[n - 1];
        } else {
          final match = buscarTareas(e.opciones, respuesta);
          if (match.length == 1) elegida = match.single;
        }
        if (elegida == null) return null;
        return _aplicar(e.orden, elegida, ahora);
      case _EsperaUnaHora():
        final h = RegExp(
          r'^(?:(?:a|para|como|tipo)\s+)*(?:las?\s+)?(\d{1,2}(?::\d{2})?(?:\s?[ap]m|\s+de\s+la\s+(?:manana|tarde|noche|madrugada))?)$',
        ).firstMatch(fechas.normFecha(horasDichas(horasDeSueno(respuesta))).trim());
        if (h == null) return null;
        return enviar(historial: const [], mensaje: '${e.frase} a las ${h[1]!.replaceAll('manana', 'mañana')}');
      case _EsperaVoltear():
        return _responderVoltear(e, respuesta, ahora);
      case _EsperaHabito():
        return _responderHabito(e, respuesta, ahora);
      case _EsperaSueno():
        final rango = RegExp(
          r'^(?:(?:de|desde)\s+)?(?:las?\s+)?\d{1,2}(?::\d{2})?.*\s(?:a|hasta)\s+(?:las?\s+)?\d',
        ).hasMatch(r);
        if (!rango) return null;
        final de = RegExp(r'^de').hasMatch(r) ? '' : 'de ';
        return enviar(historial: const [], mensaje: '${e.verbo} $de$respuesta');
      case _EsperaCosas():
        final t = await _resolverCosas(e, respuesta, ahora);
        final u = t.deshacer;
        if (u != null) {
          _ultima = null;
          _deshacible = (deshacer: u, tablas: t.tablasCambiadas, cuando: ahora);
        }
        final charla = _conversador;
        return charla != null && charla.abierta && _espera == null && t.opciones == null
            ? charla.volver(t, ahora)
            : t;
      case _EsperaCuanto():
        // "50", "son 50 soles": lo demás es otro tema.
        final m = RegExp(
          r'^(?:(?:son|como|unos|eran|fueron|le\s+debo|me\s+debe)\s+)*((?:s/\.?\s*)?\d[\d.,]*(?:\s*(?:soles|sol|lucas|dolares))?)[\s.]*$',
        ).firstMatch(fechas.normFecha(prepararDicho(respuesta, ahora)));
        if (m == null) return null;
        final p = e.deuda.persona;
        return enviar(
          historial: const [],
          mensaje: e.deuda.direccion?.name == 'debo'
              ? 'le debo ${m[1]} a $p'
              : '$p me debe ${m[1]}',
        );
      case _EsperaQuien():
        // "Ana", "a mi primo": lo demás es otro tema.
        final quien = respuesta
            .trim()
            .replaceFirst(
              RegExp(r'^(?:a|al|es|fue|de)\s+', caseSensitive: false),
              '',
            )
            .replaceAll(RegExp(r'[.!,]+$'), '');
        final frase = e.deuda.conPersona(quien, ahora);
        final o = quien.split(' ').length > 4 || RegExp(r'\d').hasMatch(quien)
            ? null
            : detectarDeuda(frase);
        if (o == null ||
            o.persona.isEmpty ||
            fechas.normFecha(o.persona) !=
                fechas.normFecha(quien.replaceFirst(
                  RegExp(r'^(?:el|los)\s+', caseSensitive: false),
                  '',
                )) ||
            RegExp(r'^(?:hola|gracias|ok|ya|listo|nadie|olvidalo|cancela|dejalo|nada)\b').hasMatch(r)) {
          return null;
        }
        return enviar(historial: const [], mensaje: frase);
      case _EsperaAtajo():
        return _resolverAtajo(e, respuesta, ahora);
      case _EsperaFrase():
        return _resolverFrase(e, respuesta, ahora);
      case _EsperaEmpate():
        return _resolverEmpate(e, respuesta, ahora);
      case _EsperaConfirmar():
        return _resolverConfirmar(e, respuesta, ahora);
      case _EsperaHora():
        // Tocó el chip con la otra hora: se aprende para la próxima.
        if (_Asistente._limpia(respuesta) ==
            _Asistente._limpia(prepararFrase(e.mensajeAlt))) {
          _aprenderHora(e.alternativa);
          return null;
        }
        final pm = RegExp(r'\bp\.?\s?m\b|\btarde\b|\bnoche\b').hasMatch(r);
        final am = RegExp(r'\ba\.?\s?m\b|\bmanana\b|\bmadrugada\b').hasMatch(r);
        if (pm == am || r.split(' ').length > 5) return null;
        if (pm != (e.alternativa.hour >= 12)) {
          _aprenderHora(e.elegida);
          return _turno('Sí, ya está a las ${horaCorta(e.elegida)}');
        }
        _aprenderHora(e.alternativa);
        return enviar(historial: const [], mensaje: e.mensajeAlt);
    }
  }

  static final RegExp _verboCrear = RegExp(
    r'^(?:crea|creame|agrega|anade|pon|nueva|agenda|recuerda|recuerdame)\b',
  );

  bool _pareceCrear(String mensaje) =>
      _verboCrear.hasMatch(ruta.normRuta(mensaje));

  ChatTurno _turno(
    String respuesta, {
    List<String> tablas = const [],
    List<String> tools = const [],
    BloqueOpciones? opciones,
    GuardadoChat? guardado,
    List<TarjetaAsistente> tarjetas = const [],
    bool noEntendido = false,
    DeshacerAccion? deshacer,
  }) => ChatTurno(
    respuesta: respuesta,
    toolsUsadas: tools,
    tablasCambiadas: tablas,
    opciones: opciones,
    guardado: guardado,
    tarjetas: tarjetas,
    noEntendido: noEntendido,
    deshacer: deshacer,
  );
}

sealed class _Espera {
  const _Espera();
}

class _EsperaMeridiano extends _Espera {
  const _EsperaMeridiano(this.conAm, this.conPm);
  final String conAm;
  final String conPm;
}

/// Falta de qué hora a qué hora durmió.
class _EsperaSueno extends _Espera {
  const _EsperaSueno(this.verbo);
  final String verbo;
}

/// Falta una sola hora: la de la alarma o la de despertar. [frase] ya trae lo
/// demás y la hora se le pega al final.
class _EsperaUnaHora extends _Espera {
  const _EsperaUnaHora(this.frase);
  final String frase;
}

/// Pagos y metas a los que les falta algo; se pregunta por el primero.
class _EsperaCosas extends _Espera {
  const _EsperaCosas(this.cola, {this.yaRecordado = false});
  final List<Cosa> cola;
  final bool yaRecordado;
}

/// Una deuda a la que solo le falta cuánto.
class _EsperaCuanto extends _Espera {
  const _EsperaCuanto(this.deuda);
  final OrdenDeuda deuda;
}

/// Una deuda a la que solo le falta de quién es.
class _EsperaQuien extends _Espera {
  const _EsperaQuien(this.deuda);
  final OrdenDeuda deuda;
}

class _EsperaEleccion extends _Espera {
  const _EsperaEleccion(this.orden, this.opciones);
  final OrdenTarea orden;
  final List<Tarea> opciones;
}

/// Esperando que diga qué quiso decir con [frase].
class _EsperaAtajo extends _Espera {
  const _EsperaAtajo(this.frase);
  final String frase;
}

/// Esperando la frase equivalente para [frase].
class _EsperaFrase extends _Espera {
  const _EsperaFrase(this.frase);
  final String frase;
}

/// Hora sin a. m./p. m. que se entiende con las dos lecturas.
class _Meridiano {
  const _Meridiano(this.hora, this.conAm, this.conPm);
  final String hora;
  final String conAm;
  final String conPm;
}

/// "anota: llamar al seguro": con dos puntos el pedido es explícito y se
/// guarda como apunte aunque tenga un verbo de acción o una fecha (la ruta
/// rápida, sin los dos puntos, lo deja para Tareas).
Reconocimiento? _anotaExplicito(String m) {
  final x = RegExp(
    r'^(?:an[oó]ta(?:me)?|ap[uú]nta(?:me)?)\s*:\s*(.+)$',
    caseSensitive: false,
    dotAll: true,
  ).firstMatch(m.trim());
  final contenido = x?.group(1)?.trim() ?? '';
  if (contenido.isEmpty || contenido.runes.length > 200) return null;
  final titulo = ruta.primerRenglon(contenido, maxChars: 80);
  return Reconocimiento(
    'crear_apunte',
    entidades: {'titulo': titulo},
    dato: ruta.IntencionRapida(
      tipo: 'tool',
      nombre: 'crear_apunte',
      args: {'titulo': titulo},
      etiquetaMotivo: 'anota',
    ),
  );
}
