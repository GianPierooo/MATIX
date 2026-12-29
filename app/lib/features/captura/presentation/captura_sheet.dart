import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/areas_visibles.dart';
import '../../../core/comandos/fechas_ampliadas.dart' show horaCorta;
import '../../../core/comandos/fechas_es.dart';
import '../../../core/hub_refresh.dart';
import '../../../core/movimiento.dart';
import '../../../core/undo_snackbar.dart';
import '../../../theme/area_colors.dart';
import '../../../theme/matix_colors.dart';
import '../../../widgets/captura_linea.dart';
import '../../../widgets/chat_pronto.dart';
import '../../../widgets/matix_personaje.dart';
import '../../asistente/aprendizaje/aprendizaje_providers.dart';
import '../../asistente/aprendizaje/aprendizaje_repository.dart';
import '../../asistente/aprendizaje/palabras_para_oir.dart';
import '../../asistente/aprendizaje/palabras.dart';
import '../../asistente/conversar/conversar_providers.dart';
import '../../asistente/conversar/pregunta_sheet.dart';
import '../../asistente/entender/aprendido.dart';
import '../../asistente/entender/compartida.dart' show repartir;
import '../../asistente/entender/confianza.dart';
import '../../asistente/entender/confirmar.dart';
import '../../asistente/entender/relato.dart';
import '../../asistente/entender/entender.dart';
import '../../asistente/entender/entender_providers.dart';
import '../../asistente/entender/guardar_cosas.dart';
import '../../asistente/entender/plata_y_metas.dart' show conTipo;
import '../../asistente/entender/por_confirmar.dart';
import '../../asistente/entender/refrescar.dart';
import '../../asistente/entender/ruido.dart';
import '../../asistente/entender/tarjeta_confirmar.dart';
import '../../asistente/habitos/habito_dicho.dart';
import '../../asistente/habitos/habitos_providers.dart';
import '../../asistente/habitos/habitos_voz.dart';
import '../../atajos/domain/atajo.dart';
import '../../atajos/providers/atajos_providers.dart';
import '../../cuerpo/presentation/cuerpo_screen.dart' show colorEntreno;
import '../../ejercicio/presentation/entreno_rapido_sheet.dart';
import '../../eventos/domain/borrador_evento.dart';
import '../../matix/data/dictado_nativo_service.dart';
import '../../matix/data/matix_chat_repository.dart' show ChatTurno;
import '../../matix/domain/respuesta_asistente.dart' show DeshacerAccion;
import '../../matix/presentation/widgets/respuesta_asistente_widgets.dart'
    show BotonesDeshacer;
import '../../matix/providers/asistente_providers.dart';
import '../../matix/providers/matix_chat_providers.dart';
import '../../matix/providers/navegacion_matix_provider.dart';
import '../../nutricion/presentation/registrar_sheet.dart';
import '../../nutricion/providers/nutricion_providers.dart';
import '../domain/clasificar_captura.dart';
import 'tarjeta_cosa.dart';
import 'tarjeta_habito.dart';

/// Abre la hoja de anotar del botón Matix: UNA caja, vista previa del área
/// antes de guardar, chips para cambiar de área y deshacer al guardar.
///
/// [tipo] la abre ya puesta en un área (los atajos del widget Anotar) y
/// [dictar] la abre escuchando (el botón Voz).
Future<void> abrirCaptura(
  BuildContext context, {
  TipoCaptura? tipo,
  bool dictar = false,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: MatixColors.bg,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => CapturaSheet(
      messenger: ScaffoldMessenger.of(context),
      tipoInicial: tipo,
      dictarAlAbrir: dictar,
    ),
  );
}

AreaMatix areaDe(TipoCaptura t) => switch (t) {
  TipoCaptura.tarea => AreaMatix.tareas,
  TipoCaptura.evento => AreaMatix.agenda,
  TipoCaptura.gasto => AreaMatix.finanzas,
  TipoCaptura.comida || TipoCaptura.agua => AreaMatix.nutricion,
  TipoCaptura.apunte => AreaMatix.apuntes,
};

IconData iconoDe(TipoCaptura t) => switch (t) {
  TipoCaptura.tarea => Icons.check_circle_outline,
  TipoCaptura.evento => Icons.event_outlined,
  TipoCaptura.gasto => Icons.payments_outlined,
  TipoCaptura.comida => Icons.restaurant_outlined,
  TipoCaptura.agua => Icons.water_drop_outlined,
  TipoCaptura.apunte => Icons.sticky_note_2_outlined,
};

/// A qué tipo de cosa corresponde un chip de la hoja.
TipoCosa _cosaDe(TipoCaptura t) => switch (t) {
  TipoCaptura.tarea => TipoCosa.tarea,
  TipoCaptura.evento => TipoCosa.evento,
  TipoCaptura.gasto => TipoCosa.gasto,
  TipoCaptura.comida => TipoCosa.comida,
  TipoCaptura.agua => TipoCosa.agua,
  TipoCaptura.apunte => TipoCosa.apunte,
};

bool _calza(TipoCosa c, TipoCaptura t) =>
    t == TipoCaptura.gasto
    ? c.esPlata || c == TipoCosa.deuda || c == TipoCosa.pago
    : c == _cosaDe(t);

/// Lo que se corrigió a mano en la tarjeta de un trozo.
class _Cambio {
  const _Cambio(this.leida, {this.corregida});

  /// Cómo se había leído al corregirla.
  final Cosa leida;

  /// null = la quitó.
  final Cosa? corregida;

  /// Sigue siendo el mismo trozo aunque se le agreguen palabras (lo dictado
  /// va creciendo).
  bool vale(Cosa ahora) =>
      ahora.texto.startsWith(leida.texto) ||
      leida.texto.startsWith(ahora.texto);

  /// Lo corregido, sobre la lectura de ahora: si el texto trajo otra fecha u
  /// otro monto, manda el texto.
  static String _orden(Cosa c) => '${c.orden()?.toJson()}';

  Cosa? sobre(Cosa ahora) {
    final c = corregida;
    if (c == null || ahora.texto == leida.texto) return c;
    var r = ahora.copyWith(
      tipo: c.tipo,
      segura: c.segura || ahora.segura,
      titulo: c.titulo == leida.titulo ? null : c.titulo,
      monto: c.monto == leida.monto || ahora.monto != leida.monto
          ? null
          : c.monto,
    );
    final i = c.inicio;
    if (i != null && i != leida.inicio && ahora.inicio == leida.inicio) {
      r = conDia(r, i);
    }
    // A quién, cuánto y en qué sentido, si la frase no trajo otra cosa.
    if (c.deuda != null && _orden(ahora) == _orden(leida)) {
      r = r.copyWith(deuda: c.deuda);
    }
    return r;
  }
}

/// Una tarjeta en pantalla.
class _Tarjeta {
  const _Tarjeta(this.i, this.leida, this.cosa, this.lectura);

  /// Su lugar en lo dicho.
  final int i;
  final Cosa leida;
  final Cosa cosa;
  final LecturaCosa lectura;

  bool get paraMatix =>
      cosa.tipo == TipoCosa.pregunta ||
      cosa.tipo == TipoCosa.orden ||
      cosa.tipo == TipoCosa.charla;

  bool get lista =>
      cosa.segura &&
      !paraMatix &&
      lectura.falta == null &&
      !lectura.dudaMeta &&
      (cosa.titulo.trim().isNotEmpty || cosa.tipo.esPasado);
}

class CapturaSheet extends ConsumerStatefulWidget {
  const CapturaSheet({
    super.key,
    required this.messenger,
    this.tipoInicial,
    this.dictarAlAbrir = false,
  });

  /// Para mostrar "Deshacer" cuando la hoja ya se cerró.
  final ScaffoldMessengerState messenger;

  /// Área elegida de entrada (como tocar su chip).
  final TipoCaptura? tipoInicial;

  /// Empieza escuchando apenas se abre.
  final bool dictarAlAbrir;

  @override
  ConsumerState<CapturaSheet> createState() => _CapturaSheetState();
}

class _CapturaSheetState extends ConsumerState<CapturaSheet>
    with WidgetsBindingObserver {
  final _ctrl = TextEditingController();
  late final _dictado = DictadoNativoService(
    palabras: ref.read(palabrasParaOirProvider),
  );
  final _lector = LectorCosas();
  TipoCaptura? _forzado;
  Atajo? _atajo;
  Timer? _debounce;
  bool _guardando = false;
  bool _escuchando = false;
  Future<void>? _dictando;

  /// Lo que había en la caja al empezar a dictar.
  String _previo = '';

  /// Correcciones hechas en las tarjetas, por su lugar en lo dicho.
  final _cambios = <int, _Cambio>{};
  bool _aviso = true;

  /// Contó algo largo: lo leído de esa frase. null = no es un relato.
  (String, Relato)? _relato;

  /// Lo que marcó o desmarcó a mano en la lista del relato.
  final _marcas = <int, bool>{};

  bool _marcada(int i) =>
      _marcas[i] ?? !(_relato?.$2.fuera.contains(i) ?? false);

  /// Mensaje corto dentro de la hoja (los avisos de abajo quedan tapados).
  String? _nota;

  /// Lo ya guardado si la hoja sigue abierta porque algo quedó pendiente.
  final _hechas = <CosaGuardada>[];

  // ── Hábitos ────────────────────────────────────────────────────────────
  // "Ya medité y gasté 15": lo del hábito se lee igual que en el chat y lo
  // demás sigue su camino.

  late final HabitosVoz _voz;
  List<HabitoSuyo> _suyos = const [];

  /// Lo leído de esa frase, para no repetirlo en cada cuadro.
  (String, List<HabitoSuyo>, LecturaHabitos)? _leidoHabitos;

  /// Lo que contestó o quitó a mano, por su lugar; vacía = la quitó.
  final _elegidos = <int, List<AccionHabito>>{};

  /// "No es un hábito": la frase se lee como siempre.
  bool _sinHabitos = false;

  /// Al cerrar toca abrir la práctica.
  bool _abreIngles = false;

  /// Lo del hábito que se está viendo.
  String _habitosVistos = '';

  LecturaHabitos get _lecturaHabitos {
    final dicho = _texto;
    if (_sinHabitos || _forzado != null || _atajo != null || _suyos.isEmpty || dicho.isEmpty) {
      return LecturaHabitos(const [], dicho);
    }
    final texto = _oidoBien(dicho).texto;
    final ya = _leidoHabitos;
    if (ya != null && ya.$1 == texto && identical(ya.$2, _suyos)) return ya.$3;
    final ahora = ahoraLima();
    final l = leerHabitos(texto, ahora, _suyos);
    final suelta = l != null || _suyos.every((h) => h.id.isEmpty)
        ? null
        : habitoSinNombre(texto, ahora) ?? horaSinNombre(texto);
    final r = l ?? (suelta == null ? LecturaHabitos(const [], dicho) : LecturaHabitos([suelta], ''));
    _leidoHabitos = (texto, _suyos, r);
    return r;
  }

  /// Cada acción con su lugar, con lo contestado a mano encima.
  List<(int, AccionHabito)> get _acciones => [
    for (final (i, a) in _lecturaHabitos.acciones.indexed)
      for (final x in _elegidos[i] ?? [a]) (i, x),
  ];

  String _firma(List<(int, AccionHabito)> l) => [
    for (final (i, a) in l) '$i ${a.que.name} ${a.habito?.id} ${a.dia} ${a.minuto} ${a.minimo}',
  ].join('\n');

  /// Sin internet se queda con los que ya tenía.
  Future<void> _cargarHabitos() async {
    final l = await _voz.listar().timeout(const Duration(seconds: 4), onTimeout: () => const []);
    if (mounted && l.isNotEmpty) setState(() => _suyos = l);
  }

  void _elegirHabito(int i, AccionHabito a, List<AccionHabito> nuevas) {
    Tacto.ligero();
    setState(() {
      _nota = null;
      _elegidos[i] = [
        for (final x in _elegidos[i] ?? [a])
          if (identical(x, a)) ...nuevas else x,
      ];
    });
  }

  Future<void> _contestarHabito(int i, AccionHabito a, String o) async {
    if (o == _elegirHora) {
      final m = a.minuto ?? a.habito?.avisoMinuto ?? 20 * 60;
      final h = await showTimePicker(
        context: context,
        initialTime: TimeOfDay(hour: m ~/ 60, minute: m % 60),
      );
      if (h == null || !mounted) return;
      return _elegirHabito(i, a, [a.con(que: QueHabito.hora, minuto: h.hour * 60 + h.minute)]);
    }
    final suyos = [for (final h in _suyos) if (h.id.isNotEmpty) h];
    _elegirHabito(i, a, switch (o) {
      'Sí' => [_voz.siDijo(a)],
      'No' => const [],
      'Todos' => [for (final h in suyos) a.conCual(h)],
      _ => [for (final h in suyos) if (h.nombre == o) a.conCual(h)],
    });
  }

  static const _elegirHora = 'Elegir la hora';

  Widget _tarjetaHabito(int i, AccionHabito a) {
    final ahora = ahoraLima();
    final falta = _voz.falta(a);
    final p = falta ? _voz.preguntaDe(a, [for (final h in _suyos) if (h.id.isNotEmpty) h], ahora) : null;
    final d = falta ? '' : _voz.detalleDe(a, ahora);
    return TarjetaHabito(
      titulo: p?.pregunta ?? a.habito?.nombre ?? 'Tus hábitos',
      detalle: d.isEmpty ? '' : '${d[0].toUpperCase()}${d.substring(1)}',
      pregunta: falta,
      opciones: p == null
          ? const []
          : [
              ...p.opciones,
              if (a.que == QueHabito.dudaHora && a.habito != null) _elegirHora,
            ],
      onOpcion: (o) => _contestarHabito(i, a, o),
      onQuitar: () => _elegirHabito(i, a, const []),
      onNoEs: () {
        Tacto.ligero();
        setState(() {
          _sinHabitos = true;
          _elegidos.clear();
          _cambios.clear();
          _nota = null;
        });
      },
    );
  }

  /// Marca y mueve lo visto. false = algo no se pudo y la hoja sigue abierta.
  Future<(bool, bool)> _hacerHabitos(ProviderContainer cont) async {
    var abre = false;
    final antes = _hechas.length;
    for (final (i, a) in _acciones) {
      try {
        final r = await _voz.hacer(a, ahoraLima());
        if (r != null) {
          abre = abre || r.abre;
          final u = r.deshacer;
          final d = _voz.detalleDe(a, ahoraLima());
          _hechas.add(
            CosaGuardada(
              r.dice,
              corto: '${a.habito?.nombre ?? 'Hábitos'}: $d',
              tablas: [if (u != null) 'metas'],
              herramienta: 'marcar_habito',
              deshacer: u == null ? null : () async => u(),
            ),
          );
        }
        // Ya está hecho: si algo más falla, no se repite.
        _elegidos[i] = [
          for (final x in _elegidos[i] ?? [a])
            if (!identical(x, a)) x,
        ];
      } catch (_) {
        _refrescar(cont, _hechas.sublist(antes));
        return (false, false);
      }
    }
    return (true, abre);
  }

  // ── Revisar antes de guardar ───────────────────────────────────────────
  // Pagos, deudas y metas: se ven en una tarjeta y solo Guardar los escribe.

  final _caja = GlobalKey();
  late final ConfirmacionPendiente _pendiente;

  /// Lo que está en la tarjeta ahora; null = nada que confirmar.
  PorConfirmar? _porGuardar;

  /// Lo que dice la tarjeta en pantalla.
  String _mostrado = '';

  /// Los datos con los que se releyó, si al guardar cambió lo que decía.
  DatosAreas? _datos;

  /// Ya se guardó o se canceló: cerrar la hoja no deja nada pendiente.
  bool _resuelta = false;
  bool _borrador = false;

  @override
  void initState() {
    super.initState();
    _pendiente = ref.read(porConfirmarProvider);
    _voz = ref.read(habitosVozProvider);
    _cargarHabitos().ignore();
    WidgetsBinding.instance.addObserver(this);
    _forzado = widget.tipoInicial;
    _ctrl.addListener(_alCambiar);
    _dictado.enVivo.addListener(_alOir);
    if (widget.dictarAlAbrir) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _dictar();
      });
    }
    // Las horas y tipos que ya aprendió, en segundo plano.
    _aprendizaje
        ?.preparar()
        .then((_) {
          if (mounted) setState(() {});
        })
        .catchError((_) {});
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    final p = _porGuardar;
    if (p != null && !_resuelta) _dejarPendiente(p);
    if (_borrador) _pendiente.borradorHoja(null).ignore();
    _debounce?.cancel();
    _dictado.enVivo.removeListener(_alOir);
    _dictado.cancelarSesion().ignore();
    _ctrl.dispose();
    super.dispose();
  }

  /// Si el teléfono cierra la app con la tarjeta abierta, al volver sigue ahí.
  @override
  void didChangeAppLifecycleState(AppLifecycleState estado) {
    if (estado == AppLifecycleState.paused ||
        estado == AppLifecycleState.hidden) {
      if (_porGuardar == null || _resuelta) return;
      _borrador = true;
      _pendiente.borradorHoja(_porGuardar).ignore();
    } else if (estado == AppLifecycleState.resumed && _borrador) {
      _borrador = false;
      _pendiente.borradorHoja(null).ignore();
    }
  }

  /// Cerró sin Guardar ni Cancelar: queda esperando en Matix, y se dice.
  void _dejarPendiente(PorConfirmar p) {
    final s = _pendiente;
    final messenger = widget.messenger;
    final habito = _habitosVistos.isNotEmpty;
    s.sumar(p).ignore();
    Future<void>.delayed(Duration.zero, () {
      if (!messenger.mounted) return;
      mostrarAvisoEn(
        messenger,
        '${p.cosas.length == 1 ? 'No lo guardé. Te espera en Matix para que lo revises.' : 'No guardé esas ${p.cosas.length} cosas. Te esperan en Matix.'}'
        '${habito ? ' Lo del hábito no lo marqué.' : ''}',
        accion: 'Descartar',
        alTocar: () => s.sacar(p.cosas).ignore(),
      );
    });
  }

  /// ¿Algo de esto pide verse antes de guardar?
  /// Si algo no cuadra se ve aunque haya apagado la tarjeta, como en el chat.
  bool _pide(List<_Tarjeta> ts, {required bool confirma}) =>
      _relato != null ||
      ts.any((t) => t.cosa.reparto != null) ||
      confirma && ts.any((t) => pideTarjeta(t.cosa, t.lectura, ahoraLima())) ||
      _cambios.isEmpty &&
          _forzado == null &&
          _atajo == null &&
          // Lo que no se entendió ya se ve en la hoja: la duda es sobre lo demás.
          ts.any((t) => t.cosa.segura) &&
          !confianzaDe(_loDemas, [for (final t in ts) t.cosa], ahoraLima()).alta;

  /// Las tarjetas tal como se guardarán: lo que se ve es lo que se escribe.
  List<_Tarjeta> _comoSeGuardan(List<_Tarjeta> ts, DatosAreas d) => [
    for (final t in ts)
      // Lo que no se entendió se queda en la hoja: no se cuela como tarea.
      if (t.paraMatix || _resto(t, ts))
        t
      else
        () {
          final c = paraTarjeta(t.cosa, _lector, d);
          final m = c.copyWith(meta: c.meta?.sinDuda);
          return _Tarjeta(t.i, t.leida, m, _lector.leer(m, d));
        }(),
  ];

  static bool _resto(_Tarjeta t, List<_Tarjeta> ts) =>
      ts.length > 1 && !t.cosa.segura && t.cosa.inicio == null;

  List<LineaConfirmar> _lineas(List<_Tarjeta> ts) => [
    for (final t in ts)
      if (_resto(t, ts))
        LineaConfirmar(t.cosa.texto, falta: 'No entendí esto, tócalo')
      else
        lineaDe(t.cosa, t.lectura, ahoraLima()),
  ];

  /// ¿Se alcanza a ver la tarjeta hasta abajo?
  bool get _seVeEntera {
    final caja = _caja.currentContext?.findRenderObject() as RenderBox?;
    final lista = _caja.currentContext == null
        ? null
        : Scrollable.maybeOf(_caja.currentContext!)?.context.findRenderObject()
              as RenderBox?;
    if (caja == null || lista == null) return false;
    final fin = caja.localToGlobal(Offset(0, caja.size.height)).dy;
    return fin <= lista.localToGlobal(Offset(0, lista.size.height)).dy + 8;
  }

  /// Cierra teclado y dictado y deja la tarjeta a la vista.
  Future<void> _mostrarCaja() async {
    FocusScope.of(context).unfocus();
    if (_escuchando) {
      await _dictado.detener();
      await _dictando;
    }
    // El teclado tarda en bajar.
    await Future<void>.delayed(const Duration(milliseconds: 350));
    final c = _caja.currentContext;
    if (c == null || !c.mounted) return;
    await Scrollable.ensureVisible(
      c,
      alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
      duration: duracionMov(c, MovMatix.corta),
    );
  }

  void _cancelar() {
    Tacto.ligero();
    _resuelta = true;
    Navigator.of(context).pop();
  }

  AprendizajeRepository? get _aprendizaje {
    try {
      return ref.read(aprendizajeRepoProvider);
    } catch (_) {
      return null;
    }
  }

  String _textoDeMarcas = '';

  void _alCambiar() {
    setState(() {
      if (_ctrl.text.trim().isEmpty) _cambios.clear();
      if (_ctrl.text != _textoDeMarcas) {
        _textoDeMarcas = _ctrl.text;
        _marcas.clear();
        _partes.clear();
        _elegidos.clear();
        _sinHabitos = false;
      }
      _nota = null;
    });
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), _buscarAtajo);
  }

  Future<void> _buscarAtajo() async {
    final t = _ctrl.text.trim();
    Atajo? a;
    if (t.isNotEmpty) {
      try {
        a = await ref.read(atajosRepoProvider).buscar(t);
      } catch (_) {}
    }
    if (mounted && a?.frase != _atajo?.frase) setState(() => _atajo = a);
    if (mounted) await _buscarHoras();
  }

  /// La hora que se le pondrá a cada "mañana en la tarde", para verla antes
  /// de guardar. Sin hora posible queda null.
  final _horas = <String, DateTime?>{};

  static String _claveHora(Cosa c) =>
      '${c.tipo.name}|${c.titulo}|${c.inicio}|${c.franja}|${c.momento?.dicho}';

  Future<void> _buscarHoras() async {
    final ProponerHoras? proponer;
    try {
      proponer = ref.read(guardadorCosasProvider).proponer;
    } catch (_) {
      return;
    }
    if (proponer == null) return;
    for (final t in _tarjetas(const DatosAreas())) {
      final c = t.cosa, k = _claveHora(c);
      if (!c.pideHora || _horas.containsKey(k)) continue;
      try {
        final hs = await proponer(c);
        if (!mounted) return;
        setState(() => _horas[k] = hs.firstOrNull);
      } catch (_) {
        // Sin agenda a mano: el aviso final dirá la hora que quedó.
      }
    }
  }

  DateTime? _propuesta(Cosa c) =>
      _aviso && c.pideHora ? _horas[_claveHora(c)] : null;

  static String? _textoPropuesta(Cosa c, DateTime? h) => h == null
      ? null
      : c.dia == DateTime.utc(h.year, h.month, h.day)
      ? 'te propongo ${horaCorta(h)}'
      : 'te propongo ${etiquetaDia(h, ahoraLima()).toLowerCase()} ${horaCorta(h)}';

  // ── Lectura ────────────────────────────────────────────────────────────

  /// El texto que se interpreta: el de la caja, o la frase del atajo
  /// aprendido si la caja calza con uno.
  /// Cómo se llaman sus proyectos, cuentas y personas (solo en memoria).
  NombresPropios _propios = const NombresPropios();

  /// Lo dictado tal como llegó, para ver qué palabras arregló a mano.
  String? _dictada;
  final _arregladas = <Palabra>[];

  /// Lo que ya sabe que el teléfono le oye mal, cambiado.
  Aplicado _oidoBien(String s) => conPalabras(
    s,
    _atajo == null ? palabrasDe(_aprendizaje) : const [],
    suyos: _propios,
  );

  void _verArregladas() {
    final d = _dictada;
    if (d != null) {
      _arregladas.addAll(
        palabrasCorregidas(d, _ctrl.text.trim(), suyos: _propios),
      );
    }
    _dictada = null;
  }

  /// Sí era esa palabra: se arregla en la caja y vale una vez más.
  void _eraEsa(Palabra p) {
    Tacto.ligero();
    aprenderPalabras([p], _aprendizaje);
    _verArregladas();
    _ctrl.text = conPalabras(_ctrl.text, [
      Palabra(p.oida, p.es, usos: Palabra.vecesSegura),
    ], suyos: _propios).texto;
    _ctrl.selection = TextSelection.collapsed(offset: _ctrl.text.length);
  }

  String get _texto {
    final a = _atajo;
    if (a != null && a.comando != Atajo.cmdCrearApunte) {
      final p = (a.parametros['frase'] ?? a.parametros['titulo'] ?? '')
          .toString();
      if (p.isNotEmpty) return p;
    }
    return _ctrl.text.trim();
  }

  /// Lo que no es de un hábito.
  String get _loDemas => _lecturaHabitos.resto;

  /// Lo que se entendió, cada cosa por su lado, antes de las correcciones.
  List<Cosa> _leer(String crudo) {
    if (crudo.isEmpty) return const [];
    final texto = corregirNombres(_oidoBien(crudo).texto, _propios);
    final ahora = ahoraLima();
    final a = _atajo;
    if (_forzado == TipoCaptura.apunte ||
        _forzado == null && a?.comando == Atajo.cmdCrearApunte) {
      // Un apunte es literal: no se separa ni se le quita nada.
      final propio = (a?.parametros['titulo'] ?? '').toString();
      return [
        Cosa(
          tipo: TipoCosa.apunte,
          texto: texto,
          titulo: propio.isNotEmpty ? propio : textoDeApunte(texto) ?? texto,
        ),
      ];
    }
    _relato = _forzado == null && a == null && esRelato(texto)
        ? _relato?.$1 == texto
              ? _relato
              : (texto, leerRelato(texto, ahora))
        : null;
    final relato = _relato?.$2;
    if (relato != null) {
      return relato.cosas.isEmpty
          ? [cosaPorRevisar(texto)]
          : segunLoAprendido(relato.cosas, _aprendizaje);
    }
    var cs = segunLoAprendido(entender(texto, ahora), _aprendizaje);
    if (cs.isEmpty) {
      cs = [
        Cosa(tipo: TipoCosa.tarea, texto: texto, titulo: texto, segura: false),
      ];
    }
    if (a?.comando == Atajo.cmdCrearTarea && cs.length == 1) {
      cs = [
        conTipo(cs.single, TipoCosa.tarea, ahora).copyWith(segura: true),
      ];
    }
    final f = _forzado;
    if (f != null && !_calza(cs.first.tipo, f)) {
      // "25 taxi" con el área Gasto elegida es "gasté 25 taxi".
      final pre = switch (f) {
        TipoCaptura.gasto => 'gasté ',
        TipoCaptura.comida => 'comí ',
        _ => null,
      };
      if (pre != null) {
        final otra = entender('$pre$texto', ahora);
        if (otra.isNotEmpty && _calza(otra.first.tipo, f)) return otra;
      }
      cs = [
        conTipo(cs.first, _cosaDe(f), ahora).copyWith(segura: true),
        ...cs.skip(1),
      ];
    } else if (f != null && !cs.first.segura) {
      cs = [cs.first.copyWith(segura: true), ...cs.skip(1)];
    }
    return cs;
  }

  /// Las tarjetas: lo leído con lo corregido a mano encima.
  List<_Tarjeta> _tarjetas(DatosAreas d) {
    final out = <_Tarjeta>[];
    // Lo ya corregido a mano no cambia porque terminó de cargar algo.
    if (_cambios.isEmpty && !d.propios.isEmpty) _propios = d.propios;
    for (final (i, c) in _leidas().indexed) {
      final k = _cambios[i];
      final r = k != null && k.vale(c) ? k.sobre(c) : c;
      if (r != null) out.add(_Tarjeta(i, c, r, _lector.leer(r, d)));
    }
    return out;
  }

  void _corregir(_Tarjeta t, Cosa? nueva) {
    Tacto.ligero();
    setState(() {
      _nota = null;
      _cambios[t.i] = _Cambio(t.leida, corregida: nueva);
      // Si la corrigió, la quiere.
      if (_relato != null && nueva != null) _marcas[t.i] = true;
    });
    _buscarHoras().ignore();
  }

  /// Cómo se repartió lo que era entre varios, por la frase de cada cosa.
  final _partes = <String, List<double>>{};

  List<Cosa> _leidas() => [
    for (final c in _leer(_loDemas))
      if (c.reparto != null && _partes[c.texto] != null)
        ...repartir(c, _partes[c.texto]!)
      else
        c,
  ];

  /// Una deuda de varios pasa a ser una por persona: lo que venía después se
  /// corre, con sus marcas y lo ya corregido.
  void _repartir(_Tarjeta t, List<double> partes) {
    final mas = repartir(t.leida, partes).length - 1;
    final marcas = [for (var i = 0; i < _leidas().length; i++) _marcada(i)];
    setState(() {
      _nota = null;
      _partes[t.leida.texto] = partes;
      final cambios = {..._cambios};
      _cambios.clear();
      cambios.forEach((i, c) {
        if (i != t.i) _cambios[i > t.i ? i + mas : i] = c;
      });
      _marcas.clear();
      for (var i = 0; i < marcas.length + mas; i++) {
        _marcas[i] = i < t.i ? marcas[i] : i <= t.i + mas || marcas[i - mas];
      }
    });
  }

  Future<void> _abrirCorregir(_Tarjeta t) async {
    final r = await corregirCosa(context, t.cosa, releer: releerCosa(t.cosa));
    if (r == null || !mounted) return;
    _corregir(t, r.quitar ? null : r.cosa);
  }

  Future<void> _cambiarDia(_Tarjeta t) async {
    final ahora = ahoraLima();
    final hoy = DateTime(ahora.year, ahora.month, ahora.day);
    final b = t.cosa.inicio ?? ahora;
    final dia = DateTime(b.year, b.month, b.day);
    final f = await showDatePicker(
      context: context,
      initialDate: dia.isBefore(hoy) ? hoy : dia,
      firstDate: hoy,
      lastDate: DateTime(ahora.year + 3),
    );
    if (f == null || !mounted) return;
    final conHora = t.cosa.conHora;
    _corregir(
      t,
      t.cosa.moverA(
        DateTime.utc(
          f.year,
          f.month,
          f.day,
          conHora ? b.hour : 0,
          conHora ? b.minute : 0,
        ),
        conHora: conHora,
      ),
    );
  }

  Future<void> _cambiarHora(_Tarjeta t) async {
    final b = t.cosa.inicio ?? ahoraLima();
    final h = await showTimePicker(
      context: context,
      initialTime: t.cosa.conHora
          ? TimeOfDay(hour: b.hour, minute: b.minute)
          : const TimeOfDay(hour: 9, minute: 0),
    );
    if (h == null || !mounted) return;
    _corregir(
      t,
      t.cosa.moverA(
        DateTime.utc(b.year, b.month, b.day, h.hour, h.minute),
        conHora: true,
      ),
    );
  }

  // ── Guardar ────────────────────────────────────────────────────────────

  Future<void> _guardar() async {
    if (_guardando) return;
    // Con el teclado encima o todavía hablando no se alcanza a leer todo.
    final tapada = _escuchando || MediaQuery.viewInsetsOf(context).bottom > 0;
    setState(() => _guardando = true);
    // Si sigue escuchando, primero se cierra el dictado con lo último dicho.
    if (_escuchando) {
      await _dictado.detener();
      await _dictando;
      if (!mounted) return;
    }
    // Lo que aún no cargó (cuentas, catálogo) se espera un momento: así lo
    // guardado sale igual que si la hoja llevara rato abierta.
    final (d, _) = await (ref.read(leerDatosAreasProvider)(), _cargarHabitos()).wait;
    if (!mounted) return;
    var ts = _tarjetas(d);
    final habitos = _acciones;
    if (ts.isEmpty && habitos.isEmpty) {
      setState(() => _guardando = false);
      return;
    }
    // Primero se ve; y una pregunta sin contestar no se adivina.
    if (_firma(habitos) != _habitosVistos || habitos.any((x) => _voz.falta(x.$2))) {
      setState(() {
        _guardando = false;
        _nota = habitos.any((x) => _voz.falta(x.$2))
            ? 'Contesta primero lo del hábito.'
            : 'Mira lo del hábito antes de guardar.';
      });
      return;
    }
    if (ts.isNotEmpty && ts.every((t) => t.paraMatix)) {
      if (habitos.isNotEmpty) {
        final cont = ProviderScope.containerOf(context, listen: false);
        final (bien, _) = await _hacerHabitos(cont);
        if (!bien) return _falloHabito();
        _refrescar(cont, _hechas);
        if (!mounted) return;
        _avisar(widget.messenger, Navigator.of(context), [..._hechas], cont);
      }
      return _preguntar(ts.map((t) => t.cosa.texto).join(' y '));
    }
    final confirma = await ref.read(confirmarPagosProvider.future);
    if (!mounted) return;
    final revisada = ts.isNotEmpty && _pide(ts, confirma: confirma);
    if (revisada) {
      ts = _comoSeGuardan(ts, d);
      final dice = _lineas(ts).map((l) => l.dicha).join('\n');
      final otra = dice != _mostrado;
      if (tapada || otra || !_seVeEntera) {
        setState(() {
          _guardando = false;
          if (otra) _datos = d;
        });
        await _mostrarCaja();
        return;
      }
      _resuelta = true;
    }
    if (_relato?.$2 case final r?) {
      ts = [
        for (final t in ts)
          if (_marcada(t.i)) t,
        // Lo que no se entendió no se pierde.
        if (r.sueltos.isNotEmpty)
          () {
            final c = cosaPorRevisar(r.sueltos.join('. '));
            return _Tarjeta(-1, c, c, _lector.leer(c, d));
          }(),
      ];
    }
    // Una sola cosa sin entender: el botón ya dice "Guardar como tarea".
    if (ts.length == 1 && !ts.single.cosa.segura) {
      final t = ts.single;
      final c = t.cosa.copyWith(tipo: TipoCosa.tarea, segura: true);
      ts = [_Tarjeta(t.i, t.leida, c, const LecturaCosa(''))];
    }
    final g = ref.read(guardadorCosasProvider);
    final cont = ProviderScope.containerOf(context, listen: false);
    final (bien, abre) = await _hacerHabitos(cont);
    if (!bien) return _falloHabito();
    _abreIngles = _abreIngles || abre;
    if (!mounted) {
      _refrescar(cont, _hechas);
      if (revisada) {
        final faltan = [for (final t in ts) if (!t.paraMatix) t.cosa];
        if (faltan.isNotEmpty) {
          _dejarPendiente(PorConfirmar(faltan.map((c) => c.texto).join('. '), faltan));
        }
      }
      return;
    }
    final repoAprende = _aprendizaje;
    final oido = _oidoBien(_texto);
    _verArregladas();
    aprenderPalabras(_arregladas, repoAprende);
    _arregladas.clear();
    // Vio la sugerencia y la dejó como estaba: quizá sí quiso decir eso.
    for (final p in oido.sugeridas) {
      dudarPalabra(p, repoAprende);
    }
    void dudar() {
      for (final c in oido.cambios) {
        dudarPalabra(c.palabra, repoAprende);
      }
    }

    final quedan = <_Tarjeta>[];
    var fallo = false;
    String? falta;
    for (final (n, t) in ts.indexed) {
      if (!t.lista) {
        quedan.add(t);
        continue;
      }
      if (t.lectura.elegirComida) {
        // Dudosa o fuera del catálogo: que la elija en Registrar. Si se
        // arrepiente, la tarjeta sigue aquí.
        final rs = await abrirRegistrar(
          context,
          comida: t.lectura.comida!,
          dia: t.cosa.dia ?? hoyLima(),
        );
        if (!mounted) return;
        if (rs == null || rs.isEmpty) {
          quedan.add(t);
          continue;
        }
        final repo = ref.read(nutricionRepoProvider);
        _hechas.add(
          CosaGuardada(
            'Anotado en ${t.lectura.comida!.etiqueta.toLowerCase()}',
            tablas: const ['nutri_registros'],
            herramienta: 'registrar_comida',
            deshacer: () => repo.borrarRegistros([for (final r in rs) r.id]),
          ),
        );
        continue;
      }
      try {
        final r = await g.guardar(
          t.cosa,
          d,
          avisoMin: !_aviso
              ? null
              : t.cosa.tipo == TipoCosa.evento
              ? recordatorioPorDefectoMin
              : kAvisoMinutos,
        );
        _hechas.add(
          r.conCorto(g.cortoDe(t.cosa, r, t.lectura)).alDeshacer(dudar),
        );
        if (repoAprende != null) {
          aprenderDe(t.leida, t.cosa, repoAprende);
          final aMano = _cambios[t.i]?.corregida;
          if (aMano != null) {
            aprenderPalabrasDe(t.leida, aMano, repoAprende, suyos: _propios);
          }
        }
      } on FaltaDato catch (e) {
        falta = e.que;
        quedan.add(t);
      } catch (_) {
        fallo = true;
        quedan.add(t);
      }
      if (!mounted) {
        // Cerró la hoja a medio guardar: lo guardado igual se refresca, y lo
        // confirmado que faltaba queda esperando.
        _refrescar(cont, _hechas);
        final faltan = [
          for (final x in [...quedan, ...ts.skip(n + 1)])
            if (!x.paraMatix) x.cosa,
        ];
        if (revisada && faltan.isNotEmpty) {
          _dejarPendiente(
            PorConfirmar(faltan.map((c) => c.texto).join('. '), faltan),
          );
        }
        return;
      }
    }
    final a = _atajo;
    if (a != null) ref.read(atajosRepoProvider).marcarUso(a).ignore();
    _refrescar(cont, _hechas);
    if (quedan.isEmpty) {
      Tacto.exito();
      final hechas = [..._hechas];
      final nav = Navigator.of(context);
      final messenger = widget.messenger;
      // Una sola cosa a la que le falta algo útil: ya está guardada, y se
      // pregunta en una hoja corta.
      final q = hechas.length == 1 && ts.length == 1
          ? await primeraPregunta(
              cont,
              ts.single.cosa,
              hechas.single,
              aviso: _aviso,
            )
          : null;
      if (mounted) nav.pop();
      if (_abreIngles) {
        cont.read(objetivoNavegacionProvider.notifier).state = SeccionMatix.ingles;
      }
      if (q == null || !nav.mounted) {
        _avisar(messenger, nav, hechas, cont);
        return;
      }
      await _conversar(messenger, nav, hechas.single, q, cont);
      return;
    }
    // Algo quedó pendiente: la hoja sigue abierta solo con eso, tal como se
    // había corregido.
    final antes = {for (final (j, t) in quedan.indexed) j: t};
    _ctrl.text = quedan.map((t) => t.leida.texto).join('\n');
    _ctrl.selection = TextSelection.collapsed(offset: _ctrl.text.length);
    final ahora = _leer(_loDemas);
    setState(() {
      _guardando = false;
      _resuelta = false;
      _atajo = null;
      _cambios.clear();
      if (ahora.length == quedan.length) {
        antes.forEach(
          (j, t) => _cambios[j] = _Cambio(ahora[j], corregida: t.cosa),
        );
      }
      _nota = fallo
          ? 'No pude guardar esto. Revisa tu conexión y prueba otra vez.'
          : falta ?? 'Falta esto. Tócalo para completarlo.';
    });
  }

  void _falloHabito() {
    if (!mounted) return;
    setState(() {
      _guardando = false;
      _resuelta = false;
      _nota = 'No pude guardar lo del hábito. Revisa tu conexión y prueba otra vez.';
    });
  }

  static void _refrescar(ProviderContainer cont, List<CosaGuardada> cs) {
    refrescarTablas(cont.invalidate, {for (final c in cs) ...c.tablas});
    invalidarHubEn(cont);
  }

  /// Lo que se deshace, cada cosa por su lado y todas juntas.
  static DeshacerAccion? _deshacerDe(
    List<CosaGuardada> cs,
    ProviderContainer cont,
  ) {
    final con = [
      for (final c in cs)
        if (c.deshacer != null) c,
    ];
    if (con.isEmpty) return null;
    final ya = <int>{};
    Future<String> uno(int i) async {
      if (ya.contains(i)) return '';
      await con[i].deshacer!();
      ya.add(i);
      _refrescar(cont, [con[i]]);
      return 'Listo, lo deshice';
    }

    if (con.length == 1) {
      return DeshacerAccion(etiqueta: 'Deshacer', ejecutar: () => uno(0));
    }
    return DeshacerAccion(
      etiqueta: 'Deshacer todo',
      partes: [
        for (final (i, c) in con.indexed)
          DeshacerAccion(
            etiqueta: c.corto ?? c.mensaje,
            ejecutar: () => uno(i),
          ),
      ],
      ejecutar: () async {
        for (var i = con.length - 1; i >= 0; i--) {
          await uno(i);
        }
        return 'Listo, deshice todo';
      },
    );
  }

  /// "Guardé:" y cada cosa con su cuándo. Más de cuatro no se alcanzan a leer.
  static String _loGuardado(List<CosaGuardada> cs) {
    final ve = cs.length > 4 ? 3 : cs.length;
    return [
      'Guardé:',
      for (final c in cs.take(ve)) c.corto ?? c.mensaje,
      if (cs.length > ve) 'y ${cs.length - ve} más',
    ].join('\n');
  }

  static void _avisar(
    ScaffoldMessengerState messenger,
    NavigatorState nav,
    List<CosaGuardada> cs,
    ProviderContainer cont,
  ) {
    if (cs.isEmpty) return;
    final d = _deshacerDe(cs, cont);
    mostrarAvisoEn(
      messenger,
      cs.length == 1 ? cs.single.mensaje : _loGuardado(cs),
      accion: d == null ? null : 'Deshacer',
      alTocar: d == null
          ? null
          : d.partes.isEmpty
          ? () => d.ejecutar().catchError((_) {
              mostrarAvisoEn(messenger, 'No pude deshacerlo. Prueba otra vez.');
              return '';
            })
          : () {
              if (nav.mounted) _elegirDeshacer(nav.context, d);
            },
    );
  }

  /// Las preguntas y, al terminar, el aviso con Deshacer de siempre.
  static Future<void> _conversar(
    ScaffoldMessengerState messenger,
    NavigatorState nav,
    CosaGuardada g,
    ChatTurno primero,
    ProviderContainer cont,
  ) async {
    final fin = await mostrarPregunta(nav.context, primero);
    final charla = cont.read(conversadorProvider);
    // Si la borró en la conversación, Deshacer la trae de vuelta; si no,
    // deshace todo lo anotado.
    final borrada = fin != null && charla.charla == null;
    // Si deslizó sin contestar, que se vea la hora que quedó puesta.
    final quedo = fin == null ? charla.resumenPropuesta(ahoraLima()) : null;
    if (fin == null) await charla.cerrar();
    final u = borrada ? fin.deshacer : primero.deshacer;
    _avisar(messenger, nav, [
      CosaGuardada(
        fin?.respuesta ?? quedo ?? g.mensaje,
        tablas: const ['tareas', 'eventos'],
        herramienta: g.herramienta,
        deshacer: u == null ? null : () async => u.ejecutar(),
      ),
    ], cont);
  }

  /// Varias cosas guardadas: cuál se deshace.
  static Future<void> _elegirDeshacer(BuildContext context, DeshacerAccion d) =>
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        backgroundColor: MatixColors.bg,
        builder: (_) => SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '¿Qué deshago?',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: MatixColors.text,
                  ),
                ),
                const SizedBox(height: 12),
                BotonesDeshacer(accion: d),
              ],
            ),
          ),
        ),
      );

  /// Una pregunta o un pedido: se lleva a "Pregúntale a Matix".
  void _preguntar(String frase) {
    final chat = ref.read(chatMatixProvider.notifier);
    abrirAsistente(ref);
    Navigator.of(context).pop();
    chat.enviar(frase).ignore();
  }

  // ── Dictado ────────────────────────────────────────────────────────────

  void _alOir() {
    if (!_escuchando || !mounted) return;
    final t = _dictado.enVivo.value.trim();
    if (t.isEmpty) return;
    _ctrl.text = _previo.isEmpty ? t : '$_previo $t';
    _ctrl.selection = TextSelection.collapsed(offset: _ctrl.text.length);
  }

  Future<void> _dictar() async {
    if (_escuchando) {
      await _dictado.detener();
      return;
    }
    _verArregladas();
    // Sin teclado se ven las tarjetas mientras habla.
    FocusScope.of(context).unfocus();
    _previo = _ctrl.text.trim();
    setState(() {
      _escuchando = true;
      _nota = null;
    });
    // Matix no se escucha a sí mismo.
    try {
      ref.read(ttsAsistenteProvider).detener().ignore();
    } catch (_) {}
    final f = _escuchar();
    _dictando = f;
    await f;
  }

  Future<void> _escuchar() async {
    final t = await _dictado.escuchar();
    if (!mounted) return;
    if (t.trim().isNotEmpty) {
      _ctrl.text = _previo.isEmpty ? t.trim() : '$_previo ${t.trim()}';
      _ctrl.selection = TextSelection.collapsed(offset: _ctrl.text.length);
      _dictada = _ctrl.text;
    }
    setState(() {
      _escuchando = false;
      final por = _dictado.fin?.aviso ?? '';
      if (por.isNotEmpty) {
        _nota = por;
      } else if (t.trim().isEmpty && _dictado.fin == null) {
        _nota = 'No te escuché. Prueba otra vez o escríbelo.';
      }
    });
  }

  // ── UI ─────────────────────────────────────────────────────────────────

  void _usarEjemplo(String e) {
    _ctrl.text = e;
    _ctrl.selection = TextSelection.collapsed(offset: e.length);
  }

  Widget _avisoPalabra(String texto, String boton, VoidCallback alTocar) => Row(
    children: [
      Expanded(
        child: Text(
          texto,
          style: TextStyle(fontSize: 13, color: MatixColors.muted),
        ),
      ),
      TextButton(onPressed: alTocar, child: Text(boton)),
    ],
  );

  /// Con una sola tarea o evento: día, hora y aviso como etiquetas tocables.
  Widget _etiquetas(_Tarjeta t) {
    final c = t.cosa;
    final i = c.inicio;
    final conHora = i != null && c.conHora;
    final alt = c.alternativa;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: AnimatedSize(
        duration: duracionMov(context, MovMatix.corta),
        alignment: Alignment.topLeft,
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (i != null)
              EtiquetaToque(
                texto: etiquetaDia(i, ahoraLima()),
                fondo: MatixColors.green.withValues(alpha: 0.14),
                color: MatixColors.green,
                onTap: () => _cambiarDia(t),
              ),
            if (conHora)
              EtiquetaToque(
                texto: etiquetaHora(i),
                fondo: MatixColors.accent.withValues(alpha: 0.12),
                color: MatixColors.accent,
                onTap: () => _cambiarHora(t),
              )
            else
              EtiquetaToque(
                texto: i == null ? 'Ponle día' : 'Ponle hora',
                fondo: MatixColors.card,
                color: MatixColors.muted,
                onTap: () => i == null ? _cambiarDia(t) : _cambiarHora(t),
              ),
            if (conHora || c.pideHora)
              EtiquetaToque(
                texto: _aviso
                    ? 'Aviso ${c.tipo == TipoCosa.evento ? recordatorioPorDefectoMin : kAvisoMinutos} min antes'
                    : 'Sin aviso',
                fondo: _aviso
                    ? MatixColors.amber.withValues(alpha: 0.16)
                    : MatixColors.card,
                color: _aviso ? MatixColors.amber : MatixColors.muted,
                onTap: () {
                  Tacto.ligero();
                  setState(() => _aviso = !_aviso);
                },
              ),
            if (conHora && alt != null)
              EtiquetaToque(
                texto: alt.hour < 12
                    ? '¿De la mañana?'
                    : alt.hour < 19
                    ? '¿De la tarde?'
                    : '¿De la noche?',
                fondo: MatixColors.card,
                color: MatixColors.muted,
                onTap: () => _corregir(t, c.conLaOtra()),
              ),
          ],
        ),
      ),
    );
  }

  /// Una fila de la tarjeta que se revisa antes de guardar.
  Widget _fila(_Tarjeta t, LineaConfirmar l) {
    final hora = _textoPropuesta(t.cosa, _propuesta(t.cosa));
    return FilaConfirmar(
      cosa: t.cosa,
      linea: l,
      onTocar: () => _abrirCorregir(t),
      marcada: _relato == null ? null : _marcada(t.i),
      onMarcar: (v) => setState(() => _marcas[t.i] = v),
      acciones: [
        if (hora != null)
          Text(hora, style: TextStyle(fontSize: 14, color: MatixColors.muted)),
        if (t.cosa.reparto case final r?)
          BotonesReparto(reparto: r, onElegir: (x) => _repartir(t, x)),
        if (t.cosa.tipo == TipoCosa.pago ||
            t.cosa.tipo == TipoCosa.meta ||
            !t.cosa.segura)
          TextButton(
            onPressed: () => _corregir(
              t,
              conTipo(
                t.cosa,
                TipoCosa.tarea,
                ahoraLima(),
              ).copyWith(segura: true),
            ),
            style: TextButton.styleFrom(
              padding: EdgeInsets.zero,
              minimumSize: const Size(48, 48),
              alignment: Alignment.centerLeft,
            ),
            child: const Text('Es una tarea'),
          ),
      ],
    );
  }

  Widget _tarjeta(_Tarjeta t, {required bool sola}) => TarjetaCosa(
    cosa: t.cosa,
    lectura: t.lectura,
    propuesta: _textoPropuesta(t.cosa, _propuesta(t.cosa)),
    nota: sola && _atajo != null ? 'lo que me enseñaste' : null,
    onMeta: t.lectura.dudaMeta
        ? () => _corregir(t, t.cosa.copyWith(meta: t.cosa.meta?.sinDuda))
        : null,
    onTocar: () => _abrirCorregir(t),
    onQuitar: sola ? null : () => _corregir(t, null),
    onComoTarea:
        t.paraMatix ||
            !sola && !t.cosa.segura ||
            t.lectura.dudaMeta ||
            t.lectura.falta != null &&
                (t.cosa.tipo == TipoCosa.pago || t.cosa.tipo == TipoCosa.meta)
        ? () => _corregir(
            t,
            conTipo(
              t.cosa,
              TipoCosa.tarea,
              ahoraLima(),
            ).copyWith(segura: true),
          )
        : null,
  );

  @override
  Widget build(BuildContext context) {
    final DatosAreas d = _datos ?? ref.watch(datosAreasYaProvider);
    var ts = _tarjetas(d);
    final revisar = _pide(
      ts,
      confirma: ref.watch(confirmarPagosProvider).value ?? true,
    );
    if (revisar) ts = _comoSeGuardan(ts, d);
    final lineas = revisar ? _lineas(ts) : const <LineaConfirmar>[];
    _mostrado = lineas.map((l) => l.dicha).join('\n');
    _porGuardar = !revisar
        ? null
        : PorConfirmar(
            _loDemas,
            [
              for (final t in ts)
                if (!t.paraMatix)
                  t.cosa.segura ? t.cosa : paraTarjeta(t.cosa, _lector, d),
            ],
            fuera: _relato == null
                ? const {}
                : {
                    for (final (j, t) in ts.indexed)
                      if (!_marcada(t.i)) j,
                  },
            sueltos: _relato?.$2.sueltos ?? const [],
            relato: _relato != null,
          );
    final habitos = _acciones;
    _habitosVistos = _firma(habitos);
    final sola = ts.length == 1 ? ts.single : null;
    final quitadas =
        _cambios.values.where((c) => c.corregida == null).length +
        _elegidos.values.where((l) => l.isEmpty).length;
    final listas = ts.where((t) => t.lista && _marcada(t.i)).length;
    final chat = ref.watch(chatDisponibleProvider);
    final String boton;
    var puede = true;
    if (habitos.isNotEmpty && ts.isEmpty) {
      boton = habitos.length > 1
          ? 'Guardar ${habitos.length} cosas'
          : switch (habitos.single.$2.que) {
              QueHabito.abrir => 'Abrir Inglés',
              QueHabito.no || QueHabito.luego => 'Listo',
              _ => 'Guardar hábito',
            };
      puede = !habitos.any((x) => _voz.falta(x.$2));
    } else if (habitos.isNotEmpty) {
      final n = listas + habitos.length;
      boton = ts.every((t) => t.paraMatix)
          ? 'Guardar y preguntarle a Matix'
          : n > 1
          ? 'Guardar $n cosas'
          : 'Guardar';
      puede = !habitos.any((x) => _voz.falta(x.$2)) && (ts.every((t) => t.paraMatix) ? chat : true);
    } else if (ts.isNotEmpty && ts.every((t) => t.paraMatix)) {
      boton = 'Preguntarle a Matix';
      puede = chat;
    } else if (sola != null && !sola.cosa.segura) {
      boton = 'Guardar como tarea';
    } else if (sola != null) {
      boton = 'Guardar ${aspectoDe(sola.cosa.tipo).nombre.toLowerCase()}';
      puede = sola.lista;
    } else {
      boton = listas > 1 ? 'Guardar $listas cosas' : 'Guardar';
      puede = listas > 0;
    }
    final teclado = MediaQuery.viewInsetsOf(context).bottom;
    final sistema = MediaQuery.viewPaddingOf(context).bottom;
    // Guardar va fijo abajo (encima del teclado si está abierto); lo demás
    // se desplaza, y deslizarlo cierra el teclado.
    return Padding(
      padding: EdgeInsets.only(bottom: teclado),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(
            child: SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
              // Sin este Material, los fondos de las filas se pintan sobre la
              // hoja y asoman detrás de los botones fijos.
              child: Material(
                type: MaterialType.transparency,
                child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: MatixColors.hairline,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      const MatixPersonaje(gesto: GestoMatix.piensa, size: 44),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          _escuchando ? 'Te escucho…' : '¿Qué anotamos?',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            color: MatixColors.text,
                          ),
                        ),
                      ),
                      IconButton.filled(
                        tooltip: _escuchando ? 'Dejar de escuchar' : 'Dictar',
                        onPressed: _guardando ? null : _dictar,
                        style: IconButton.styleFrom(
                          fixedSize: const Size(52, 52),
                          backgroundColor: _escuchando
                              ? MatixColors.red
                              : MatixColors.purple,
                          foregroundColor: Colors.white,
                        ),
                        icon: Icon(
                          _escuchando ? Icons.stop_rounded : Icons.mic_rounded,
                          size: 26,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Container(
                    decoration: BoxDecoration(
                      color: MatixColors.card,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: _escuchando
                            ? MatixColors.red
                            : MatixColors.hairline,
                      ),
                    ),
                    padding: const EdgeInsets.fromLTRB(14, 4, 14, 4),
                    child: TextField(
                      controller: _ctrl,
                      // Nunca se abre solo: el teclado tapaba media hoja. Sale
                      // al tocar el campo y se va al tocar fuera.
                      autofocus: false,
                      onTapOutside: (_) => FocusScope.of(context).unfocus(),
                      minLines: 1,
                      maxLines: 4,
                      textCapitalization: TextCapitalization.sentences,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) {
                        if ((puede || revisar) && (ts.isNotEmpty || habitos.isNotEmpty)) _guardar();
                      },
                      style: TextStyle(fontSize: 16, color: MatixColors.text),
                      decoration: InputDecoration(
                        hintText: _escuchando
                            ? 'Di todo junto, yo lo separo'
                            : 'Gasté 15 en almuerzo, dentista mañana 5pm…',
                        hintStyle: TextStyle(color: MatixColors.muted),
                        border: InputBorder.none,
                      ),
                    ),
                  ),
                  if (_nota != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        _nota!,
                        style: TextStyle(
                          fontSize: 13,
                          color: MatixColors.amber,
                        ),
                      ),
                    ),
                  for (final c in _oidoBien(_ctrl.text.trim()).cambios)
                    _avisoPalabra(
                      avisoPalabras([c])!,
                      'Déjalo así',
                      () => setState(
                        () => olvidarPalabra(c.palabra, _aprendizaje),
                      ),
                    ),
                  for (final p in _oidoBien(_ctrl.text.trim()).sugeridas.take(1))
                    _avisoPalabra(
                      '¿«${p.oida}» era «${p.es}»?',
                      'Sí',
                      () => _eraEsa(p),
                    ),
                  if (_hechas.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              _hechas.length == 1
                                  ? _hechas.single.mensaje
                                  : _loGuardado(_hechas),
                              style: TextStyle(
                                fontSize: 13,
                                color: MatixColors.green,
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: () {
                              final d = _deshacerDe(
                                _hechas,
                                ProviderScope.containerOf(
                                  context,
                                  listen: false,
                                ),
                              );
                              if (d != null) _elegirDeshacer(context, d);
                            },
                            child: const Text('Deshacer'),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 12),
                  for (final (n, (i, a)) in habitos.indexed)
                    Padding(
                      key: ValueKey('habito $i $n'),
                      padding: const EdgeInsets.only(bottom: 8),
                      child: _tarjetaHabito(i, a),
                    ),
                  if (ts.isEmpty && habitos.isNotEmpty)
                    const SizedBox.shrink()
                  else if (ts.isEmpty && quitadas == 0)
                    _Ejemplos(onElegir: _usarEjemplo)
                  else
                    AnimatedSize(
                      duration: duracionMov(context, MovMatix.corta),
                      alignment: Alignment.topCenter,
                      child: Column(
                        children: [
                          if (revisar)
                            CajaConfirmar(
                              key: _caja,
                              dicho: _relato == null ? null : _texto,
                              sueltos: _relato?.$2.sueltos ?? const [],
                              filas: [
                                for (final (i, t) in ts.indexed)
                                  _fila(t, lineas[i]),
                              ],
                            )
                          else
                            for (final t in ts)
                              Padding(
                                key: ValueKey(t.i),
                                padding: const EdgeInsets.only(bottom: 8),
                                child: _tarjeta(t, sola: sola != null),
                              ),
                        ],
                      ),
                    ),
                  if (quitadas > 0)
                    TextButton(
                      onPressed: () => setState(
                        () {
                          _cambios.removeWhere((_, c) => c.corregida == null);
                          _elegidos.removeWhere((_, l) => l.isEmpty);
                        },
                      ),
                      child: Text(
                        quitadas == 1
                            ? 'Recuperar la que quité'
                            : 'Recuperar las que quité',
                      ),
                    ),
                  if (sola != null &&
                      (sola.cosa.tipo == TipoCosa.tarea ||
                          sola.cosa.tipo == TipoCosa.evento))
                    _etiquetas(sola),
                  // Con varias cosas cada tarjeta lleva su propio tipo.
                  if (ts.length < 2 && habitos.isEmpty) ...[
                    const SizedBox(height: 12),
                    _tipos(sola),
                    if (_forzado != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          'Lo elegiste tú. Toca el chip otra vez para que Matix decida.',
                          style: TextStyle(
                            fontSize: 12,
                            color: MatixColors.muted,
                          ),
                        ),
                      ),
                  ],
                  const SizedBox(height: 12),
                  const FilaChatPronto(),
                ],
              ),
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              8,
              20,
              (teclado > 0 ? 0 : sistema) + 12,
            ),
            child: revisar && teclado == 0 && !_escuchando
                ? BotonesConfirmar(
                    onGuardar: listas > 0 && !_guardando ? _guardar : null,
                    onCancelar: _guardando ? null : _cancelar,
                    onCorregir: _guardando
                        ? null
                        : () async {
                            final i = await elegirCual(context, lineas);
                            if (i != null && mounted) {
                              await _abrirCorregir(ts[i]);
                            }
                          },
                  )
                : SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: FilledButton(
                      onPressed:
                          (ts.isNotEmpty || habitos.isNotEmpty) &&
                              (puede || revisar) &&
                              !_guardando
                          ? _guardar
                          : null,
                      style: FilledButton.styleFrom(
                        backgroundColor: MatixColors.purple,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: _guardando
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.2,
                                color: Colors.white,
                              ),
                            )
                          : Text(
                              ts.isEmpty && habitos.isEmpty
                                  ? 'Guardar'
                                  : revisar
                                  ? 'Revisar'
                                  : boton,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  /// Boceto fila 7: tipos en cuadrícula de 4, Entreno incluido.
  Widget _tipos(_Tarjeta? sola) => LayoutBuilder(
    builder: (context, c) {
      final ancho = (c.maxWidth - 3 * 10) / 4;
      return Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          for (final t in TipoCaptura.values)
            if (!ref.watch(areasOcultasProvider).contains(areaDe(t)))
              _TipoTile(
                ancho: ancho,
                icono: iconoDe(t),
                color: areaDe(t).fg,
                texto: t.etiqueta,
                elegido: sola == null
                    ? _forzado == t
                    : _calza(sola.cosa.tipo, t),
                onTap: () => setState(() {
                  _cambios.clear();
                  _forzado = _forzado == t ? null : t;
                }),
              ),
          // Entreno: no es texto, abre el registro rápido de EJERCICIO.
          _TipoTile(
            ancho: ancho,
            icono: Icons.fitness_center_outlined,
            color: colorEntreno,
            texto: 'Entreno',
            elegido: sola?.cosa.tipo == TipoCosa.entreno,
            onTap: () {
              final nav = Navigator.of(context);
              final raiz = nav.context;
              nav.pop();
              mostrarEntrenoRapido(raiz);
            },
          ),
        ],
      );
    },
  );
}

/// Con la caja vacía: ejemplos de cada tipo que se tocan para probar.
class _Ejemplos extends StatelessWidget {
  const _Ejemplos({required this.onElegir});
  final ValueChanged<String> onElegir;

  // Tres y cortos: que entren en una o dos líneas sin cortarse.
  static const _lista = [
    'Pagar la luz mañana 5pm',
    'Gasté 15 en almuerzo',
    '2 vasos de agua',
  ];

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Sin párrafo de explicación: el ejemplo del campo ya lo dice, y la
        // hoja tiene que entrar sin desplazar.
        Text(
          'PRUEBA CON',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.6,
            color: MatixColors.muted,
          ),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final e in _lista)
              ActionChip(
                label: Text(e),
                visualDensity: VisualDensity.compact,
                onPressed: () => onElegir(e),
              ),
          ],
        ),
      ],
    );
  }
}

/// Un tipo de la hoja "¿Qué anotamos?": cuadro de 78 px con su ícono teñido.
class _TipoTile extends StatelessWidget {
  const _TipoTile({
    required this.ancho,
    required this.icono,
    required this.color,
    required this.texto,
    required this.elegido,
    required this.onTap,
  });
  final double ancho;
  final IconData icono;
  final Color color;
  final String texto;
  final bool elegido;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final d = duracionMov(context, MovMatix.corta);
    return Semantics(
      button: true,
      selected: elegido,
      child: AnimatedScale(
        scale: elegido ? 1.04 : 1,
        duration: d,
        curve: MovMatix.resorte,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () {
              Tacto.ligero();
              onTap();
            },
            child: AnimatedContainer(
              duration: d,
              width: ancho,
              height: 78,
              decoration: BoxDecoration(
                color: elegido
                    ? MatixColors.purple.withValues(alpha: 0.12)
                    : MatixColors.card,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: elegido ? MatixColors.purple : MatixColors.hairline,
                  width: elegido ? 1.5 : 1,
                ),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: color.withValues(
                        alpha: MatixColors.esOscuro ? 0.22 : 0.14,
                      ),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(icono, size: 18, color: color),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    texto,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: MatixColors.text,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
