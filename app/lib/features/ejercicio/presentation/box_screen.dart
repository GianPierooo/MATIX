import 'package:matix/core/sonido/sonido_matix.dart';
import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/movimiento.dart';
import '../../../theme/matix_colors.dart';
import '../../../widgets/animados.dart';
import '../application/acciones_entreno.dart';
import '../application/avisos_entreno.dart';
import '../application/coach_entreno.dart';
import '../domain/combos.dart';
import '../domain/sesion.dart';
import '../domain/temporizador.dart';
import '../providers/ejercicio_providers.dart';
import 'widgets_entreno.dart';

/// Box: temporizador de rounds con campana (también con la pantalla
/// apagada) y registro de la sesión.
class BoxScreen extends ConsumerStatefulWidget {
  const BoxScreen({super.key});

  @override
  ConsumerState<BoxScreen> createState() => _BoxScreenState();
}

class _BoxScreenState extends ConsumerState<BoxScreen>
    with WidgetsBindingObserver {
  ConfigRounds? _c;
  ModalidadBox _modalidad = ModalidadBox.saco;
  DateTime? _inicio;
  DateTime? _pausaDesde;
  Duration _pausado = Duration.zero;
  Timer? _tic;
  (FaseRound, int)? _faseAnterior;
  bool _avisoUltimos = false;
  late final AvisosEntreno _avisos = ref.read(avisosEntrenoProvider);
  late final VozEntreno _voz = ref.read(vozEntrenoProvider);
  final _rnd = Random();

  /// Combo que se está cantando (se queda en pantalla hasta el siguiente).
  Combo? _combo;
  String? _llamadaDicha;

  void _decir(String t) {
    if (ref.read(vozActivaProvider)) unawaited(_voz.decir(t));
  }

  bool get _corriendo => _inicio != null;
  bool get _enPausa => _pausaDesde != null;

  Duration _transcurrido(DateTime ahora) {
    if (_inicio == null) return Duration.zero;
    final hasta = _pausaDesde ?? ahora;
    return hasta.difference(_inicio!) - _pausado;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _tic?.cancel();
    if (_corriendo) _avisos.quitarCampanas();
    unawaited(_voz.pantallaEncendida(false));
    unawaited(_voz.callar());
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) setState(() {});
  }

  Future<void> _empezar(ConfigRounds c) async {
    // Sin sonido: la campana del primer round ya avisa.
    Tacto.exito(null);
    final ahora = DateTime.now();
    setState(() {
      _c = c;
      _inicio = ahora;
      _pausado = Duration.zero;
      _pausaDesde = null;
      _faseAnterior = null;
    });
    _tic = Timer.periodic(const Duration(milliseconds: 200), (_) => _alTic());
    unawaited(_voz.pantallaEncendida(true));
    _combo = null;
    _llamadaDicha = null;
    unawaited(
      ref.read(ejercicioRepoProvider).guardarRounds(c).catchError((_) {}),
    );
    await _avisos.campanas(c, ahora);
  }

  void _alTic() {
    if (!mounted || _c == null || _enPausa) return;
    final e = estadoRounds(_c!, _transcurrido(DateTime.now()));
    final fase = (e.fase, e.round);
    if (_faseAnterior != null && fase != _faseAnterior) {
      // Campana: cambio de fase.
      HapticFeedback.heavyImpact();
      unawaited(avisoSonoro(EfectoMatix.finDescanso));
      _avisoUltimos = false;
      _combo = null;
      switch (e.fase) {
        case FaseRound.round:
          _decir('Round ${e.round}. A pelear.');
        case FaseRound.descanso:
          _decir('Tiempo. Respira y suelta los hombros.');
        case FaseRound.terminado:
          _decir('Terminaste. Buen trabajo.');
        case FaseRound.preparacion:
          break;
      }
    }
    if (e.ultimos(_c!.avisoFinalSeg) && !_avisoUltimos) {
      _avisoUltimos = true;
      HapticFeedback.mediumImpact();
      unawaited(avisoSonoro(EfectoMatix.conteo));
      _decir('Últimos ${_c!.avisoFinalSeg}. A tope.');
    }
    // Combos cantados (como las apps de combo callouts).
    if (e.fase == FaseRound.round) {
      final tipo = TipoRound.deNombre(_c!.llamadas);
      final pasado = _c!.roundSeg - e.restante.inSeconds - 1;
      final clave = '${e.round}#$pasado';
      if (clave != _llamadaDicha &&
          segundosDeLlamada(
            tipo,
            _c!.roundSeg,
            ultimos: _c!.avisoFinalSeg,
          ).contains(pasado)) {
        _llamadaDicha = clave;
        _combo = generarCombo(
          tipo,
          NivelCombos.deNombre(_c!.nivelCombos),
          _rnd,
        );
        _decir(_combo!.hablado);
      }
    }
    _faseAnterior = fase;
    if (e.fase == FaseRound.terminado) {
      _tic?.cancel();
      celebrar(context, texto: 'Rounds completos');
      _registrar(e.round);
    }
    setState(() {});
  }

  Future<void> _pausar() async {
    if (_enPausa) {
      final ahora = DateTime.now();
      setState(() {
        _pausado += ahora.difference(_pausaDesde!);
        _pausaDesde = null;
      });
      // Reprograma las campanas como si hubiera empezado más tarde.
      await _avisos.campanas(_c!, ahora.subtract(_transcurrido(ahora)));
    } else {
      setState(() => _pausaDesde = DateTime.now());
      await _avisos.quitarCampanas();
    }
  }

  Future<void> _parar() async {
    final hechos = _c == null
        ? 0
        : roundsHechos(_c!, _transcurrido(DateTime.now()));
    _tic?.cancel();
    await _avisos.quitarCampanas();
    unawaited(_voz.pantallaEncendida(false));
    if (!mounted) return;
    await _registrar(hechos);
  }

  Future<void> _registrar(int rounds) async {
    final c = _c ?? const ConfigRounds();
    final inicio = _inicio;
    final fin = DateTime.now();
    setState(() {
      _inicio = null;
      _pausaDesde = null;
    });
    final res = await showModalBottomSheet<(int, ModalidadBox, String)>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _HojaRegistroBox(
        rounds: rounds == 0 ? c.rounds : rounds,
        modalidad: _modalidad,
      ),
    );
    if (res == null || !mounted) return;
    try {
      await guardarBox(
        ref,
        box: InfoBox(
          modalidad: res.$2,
          rounds: res.$1,
          roundSeg: c.roundSeg,
          descansoSeg: c.descansoSeg,
        ),
        inicio: inicio,
        fin: inicio == null ? null : fin,
        notas: res.$3.trim().isEmpty ? null : res.$3.trim(),
      );
      if (!mounted) return;
      avisar(context, 'Sesión de box guardada: ${res.$1} rounds.');
      Navigator.of(context).pop();
    } catch (e) {
      if (mounted) avisarError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cfg = ref.watch(configEjercicioProvider).valueOrNull;
    _c ??= cfg?.rounds;
    return PopScope(
      canPop: !_corriendo,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _parar();
      },
      child: Scaffold(
        backgroundColor: _corriendo ? _fondoBox : null,
        appBar: _corriendo
            ? AppBar(
                backgroundColor: _rojoProfundo,
                foregroundColor: Colors.white,
                surfaceTintColor: Colors.transparent,
                automaticallyImplyLeading: false,
                leadingWidth: 96,
                leading: TextButton(
                  style: TextButton.styleFrom(
                    foregroundColor: _rojoClaro,
                    textStyle: const TextStyle(fontSize: 15),
                  ),
                  onPressed: _parar,
                  child: const Text('Terminar'),
                ),
                actions: [
                  IconButton(
                    tooltip: ref.watch(vozActivaProvider)
                        ? 'Silenciar los combos'
                        : 'Cantar los combos',
                    onPressed: () =>
                        ref.read(vozActivaProvider.notifier).cambiar(),
                    icon: Icon(
                      ref.watch(vozActivaProvider)
                          ? Icons.volume_up_rounded
                          : Icons.volume_off_rounded,
                      color: _tenueBox,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(right: 16),
                    child: Text(
                      '${_minSeg(_c!.roundSeg)} de round · '
                      '${_minSeg(_c!.descansoSeg)} de descanso',
                      style: const TextStyle(fontSize: 13, color: _tenueBox),
                    ),
                  ),
                ],
              )
            : AppBar(title: const Text('Box')),
        body: SafeArea(
          child: AnimatedSwitcher(
            duration: duracionMov(context, MovMatix.media),
            child: _corriendo
                ? _VistaRounds(
                    key: const ValueKey('rounds'),
                    c: _c!,
                    estado: estadoRounds(_c!, _transcurrido(DateTime.now())),
                    enPausa: _enPausa,
                    modalidad: _modalidad,
                    cambiarModalidad: (m) => setState(() => _modalidad = m),
                    pausar: _pausar,
                    combo: _combo,
                  )
                : _Configurar(
                    key: const ValueKey('config'),
                    c: _c ?? const ConfigRounds(),
                    modalidad: _modalidad,
                    cambiar: (c) => setState(() => _c = c),
                    cambiarModalidad: (m) => setState(() => _modalidad = m),
                    empezar: () => _empezar(_c ?? const ConfigRounds()),
                    registrarSinTemporizador: () => _registrar(0),
                  ),
          ),
        ),
      ),
    );
  }
}

class _Configurar extends StatelessWidget {
  const _Configurar({
    super.key,
    required this.c,
    required this.modalidad,
    required this.cambiar,
    required this.cambiarModalidad,
    required this.empezar,
    required this.registrarSinTemporizador,
  });
  final ConfigRounds c;
  final ModalidadBox modalidad;
  final ValueChanged<ConfigRounds> cambiar;
  final ValueChanged<ModalidadBox> cambiarModalidad;
  final VoidCallback empezar;
  final VoidCallback registrarSinTemporizador;

  @override
  Widget build(BuildContext context) {
    Widget fila(String t, String valor, VoidCallback menos, VoidCallback mas) =>
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            children: [
              Expanded(
                child: Text(t, style: TextStyle(color: MatixColors.text)),
              ),
              IconButton(
                tooltip: 'Menos',
                onPressed: menos,
                icon: const Icon(Icons.remove_circle_outline),
              ),
              SizedBox(
                width: 72,
                child: Text(
                  valor,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Más',
                onPressed: mas,
                icon: const Icon(Icons.add_circle_outline),
              ),
            ],
          ),
        );
    return ListView(
      padding: const EdgeInsets.all(20),
      // La entrada a Box: cada bloque aparece en escalón.
      children: [
        for (final (i, w) in <Widget>[
          TarjetaEntreno(
            child: Column(
              children: [
                fila(
                  'Rounds',
                  '${c.rounds}',
                  () => cambiar(
                    c.copyWith(
                      rounds: (c.rounds - 1).clamp(1, kMaxRoundsAviso),
                    ),
                  ),
                  () => cambiar(
                    c.copyWith(
                      rounds: (c.rounds + 1).clamp(1, kMaxRoundsAviso),
                    ),
                  ),
                ),
                fila(
                  'Duración del round',
                  mmss(Duration(seconds: c.roundSeg)),
                  () => cambiar(
                    c.copyWith(roundSeg: (c.roundSeg - 30).clamp(30, 600)),
                  ),
                  () => cambiar(
                    c.copyWith(roundSeg: (c.roundSeg + 30).clamp(30, 600)),
                  ),
                ),
                fila(
                  'Descanso',
                  mmss(Duration(seconds: c.descansoSeg)),
                  () => cambiar(
                    c.copyWith(descansoSeg: (c.descansoSeg - 15).clamp(0, 300)),
                  ),
                  () => cambiar(
                    c.copyWith(descansoSeg: (c.descansoSeg + 15).clamp(0, 300)),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            children: [
              for (final m in ModalidadBox.values)
                ChoiceChip(
                  label: Text(m.etiqueta),
                  selected: m == modalidad,
                  onSelected: (_) => cambiarModalidad(m),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            'Combos cantados',
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: MatixColors.text,
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final t in TipoRound.values)
                ChoiceChip(
                  label: Text(t.etiqueta),
                  tooltip: t.detalle,
                  selected: t.name == c.llamadas,
                  onSelected: (_) => cambiar(c.copyWith(llamadas: t.name)),
                ),
            ],
          ),
          if (c.llamadas != TipoRound.libre.name) ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              children: [
                for (final n in NivelCombos.values)
                  ChoiceChip(
                    label: Text(n.etiqueta),
                    selected: n.name == c.nivelCombos,
                    onSelected: (_) => cambiar(c.copyWith(nivelCombos: n.name)),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              '${TipoRound.deNombre(c.llamadas).detalle}. Números: 1 jab, '
              '2 cruzado, 3 gancho de izquierda, 4 gancho de derecha, '
              '5 y 6 uppercuts.',
              style: TextStyle(fontSize: 12, color: MatixColors.muted),
            ),
          ],
          const SizedBox(height: 12),
          Text(
            'Total: ${c.total.inMinutes} min. Suena la campana al empezar y '
            'terminar cada round, y te aviso en los últimos ${c.avisoFinalSeg} '
            'segundos, aunque bloquees el teléfono.',
            style: TextStyle(color: MatixColors.muted),
          ),
          const SizedBox(height: 20),
          SizedBox(
            height: 56,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: colorEntreno),
              onPressed: empezar,
              icon: const Icon(Icons.play_arrow_rounded),
              label: const Text('Empezar'),
            ),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: registrarSinTemporizador,
            child: const Text('Registrar una sesión que ya hice'),
          ),
        ].indexed)
          Aparecer(orden: i, child: w),
      ],
    );
  }
}

/// Colores del boceto "Box: rounds": rojo profundo que baja a la noche.
const _rojoProfundo = Color(0xFF3B0A0A);
const _fondoBox = Color(0xFF141722);
const _rojo = Color(0xFFDC2626);
const _rojoClaro = Color(0xFFFCA5A5);
const _tenueBox = Color(0xBFFFFFFF);

/// "3 min", "1 min", "90 s", "1:30 min".
String _minSeg(int seg) {
  if (seg < 60) return '$seg s';
  if (seg % 60 == 0) return '${seg ~/ 60} min';
  return '${mmss(Duration(seconds: seg))} min';
}

class _VistaRounds extends StatelessWidget {
  const _VistaRounds({
    super.key,
    required this.c,
    required this.estado,
    required this.enPausa,
    required this.modalidad,
    required this.cambiarModalidad,
    required this.pausar,
    this.combo,
  });
  final ConfigRounds c;
  final EstadoRounds estado;
  final bool enPausa;
  final Combo? combo;
  final ModalidadBox modalidad;
  final ValueChanged<ModalidadBox> cambiarModalidad;
  final VoidCallback pausar;

  @override
  Widget build(BuildContext context) {
    final ultimos = estado.ultimos(c.avisoFinalSeg);
    final (fase, colorFase) = switch (estado.fase) {
      FaseRound.preparacion => ('PREPÁRATE', _tenueBox),
      FaseRound.round =>
        ultimos
            ? ('ÚLTIMOS ${c.avisoFinalSeg}', _rojoClaro)
            : ('PELEA', Colors.white),
      FaseRound.descanso => ('DESCANSO', const Color(0xFF7DD3C0)),
      FaseRound.terminado => ('TERMINASTE', const Color(0xFF86EFAC)),
    };
    final terminado = estado.fase == FaseRound.terminado;
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: [0, 0.6],
          colors: [_rojoProfundo, _fondoBox],
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        child: Column(
          children: [
            Semantics(
              label: 'Round ${estado.round} de ${c.rounds}',
              excludeSemantics: true,
              child: Wrap(
                alignment: WrapAlignment.center,
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (var i = 1; i <= c.rounds; i++)
                    AnimatedContainer(
                      duration: duracionMov(context, MovMatix.media),
                      width: c.rounds > 10 ? 18 : 30,
                      height: 8,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(4),
                        color: i < estado.round || terminado
                            ? _rojo
                            : i == estado.round
                            ? _rojoClaro
                            : Colors.white.withValues(alpha: 0.2),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        enPausa ? 'EN PAUSA' : fase,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 2,
                          color: enPausa ? _tenueBox : colorFase,
                        ),
                      ),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          mmss(
                            estado.restante + const Duration(milliseconds: 999),
                          ),
                          style: const TextStyle(
                            fontSize: 104,
                            height: 1.1,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -3,
                            color: Colors.white,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                      Text(
                        estado.fase == FaseRound.descanso
                            ? 'Sigue el round ${estado.round} de ${c.rounds}'
                            : 'Round ${estado.round} de ${c.rounds}',
                        style: const TextStyle(fontSize: 14, color: _tenueBox),
                      ),
                      SizedBox(
                        height: 88,
                        child: AnimatedSwitcher(
                          duration: duracionMov(context, MovMatix.corta),
                          child: combo == null || estado.fase != FaseRound.round
                              ? const SizedBox.shrink()
                              : Column(
                                  key: ValueKey(combo),
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Text(
                                      combo!.numeros,
                                      style: const TextStyle(
                                        fontSize: 40,
                                        fontWeight: FontWeight.w800,
                                        color: _rojoClaro,
                                      ),
                                    ),
                                    Text(
                                      combo!.nombres,
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        fontSize: 13,
                                        color: _tenueBox,
                                      ),
                                    ),
                                  ],
                                ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        alignment: WrapAlignment.center,
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final m in ModalidadBox.values)
                            _ChipModalidad(
                              texto: m.etiqueta,
                              activo: m == modalidad,
                              onTap: () => cambiarModalidad(m),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
            SizedBox(
              height: 58,
              width: double.infinity,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: _rojo,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  textStyle: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                onPressed: terminado ? null : pausar,
                child: Text(enPausa ? 'Seguir' : 'Pausar'),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Campana al inicio y al final · aviso a los ${c.avisoFinalSeg} segundos',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12, color: Color(0xA6FFFFFF)),
            ),
          ],
        ),
      ),
    );
  }
}

class _ChipModalidad extends StatelessWidget {
  const _ChipModalidad({
    required this.texto,
    required this.activo,
    required this.onTap,
  });
  final String texto;
  final bool activo;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: activo,
      child: Material(
        color: activo ? _rojo.withValues(alpha: 0.35) : Colors.transparent,
        shape: StadiumBorder(
          side: BorderSide(
            color: activo ? _rojo : Colors.white.withValues(alpha: 0.3),
          ),
        ),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Container(
            height: 36,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            alignment: Alignment.center,
            child: Text(
              texto,
              style: const TextStyle(fontSize: 13, color: Colors.white),
            ),
          ),
        ),
      ),
    );
  }
}

class _HojaRegistroBox extends StatefulWidget {
  const _HojaRegistroBox({required this.rounds, required this.modalidad});
  final int rounds;
  final ModalidadBox modalidad;

  @override
  State<_HojaRegistroBox> createState() => _HojaRegistroBoxState();
}

class _HojaRegistroBoxState extends State<_HojaRegistroBox> {
  late int _rounds = widget.rounds;
  late ModalidadBox _m = widget.modalidad;
  final _notas = TextEditingController();

  @override
  void dispose() {
    _notas.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Guardar sesión de box',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            children: [
              for (final m in ModalidadBox.values)
                ChoiceChip(
                  label: Text(m.etiqueta),
                  selected: m == _m,
                  onSelected: (_) => setState(() => _m = m),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              const Expanded(child: Text('Rounds hechos')),
              IconButton(
                tooltip: 'Menos',
                onPressed: () =>
                    setState(() => _rounds = (_rounds - 1).clamp(1, 30)),
                icon: const Icon(Icons.remove_circle_outline),
              ),
              Text(
                '$_rounds',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              IconButton(
                tooltip: 'Más',
                onPressed: () =>
                    setState(() => _rounds = (_rounds + 1).clamp(1, 30)),
                icon: const Icon(Icons.add_circle_outline),
              ),
            ],
          ),
          TextField(
            controller: _notas,
            decoration: const InputDecoration(
              labelText: 'Notas (opcional)',
              hintText: 'Cómo te sentiste, qué trabajaste',
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              style: FilledButton.styleFrom(backgroundColor: colorEntreno),
              onPressed: () =>
                  Navigator.pop(context, (_rounds, _m, _notas.text)),
              child: const Text('Guardar'),
            ),
          ),
        ],
      ),
    );
  }
}
