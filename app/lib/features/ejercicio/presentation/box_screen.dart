import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/movimiento.dart';
import '../../../theme/matix_colors.dart';
import '../../../widgets/animados.dart';
import '../application/acciones_entreno.dart';
import '../application/avisos_entreno.dart';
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
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) setState(() {});
  }

  Future<void> _empezar(ConfigRounds c) async {
    Tacto.exito();
    final ahora = DateTime.now();
    setState(() {
      _c = c;
      _inicio = ahora;
      _pausado = Duration.zero;
      _pausaDesde = null;
      _faseAnterior = null;
    });
    _tic = Timer.periodic(const Duration(milliseconds: 200), (_) => _alTic());
    unawaited(ref.read(ejercicioRepoProvider).guardarRounds(c).catchError((_) {}));
    await _avisos.campanas(c, ahora);
  }

  void _alTic() {
    if (!mounted || _c == null || _enPausa) return;
    final e = estadoRounds(_c!, _transcurrido(DateTime.now()));
    final fase = (e.fase, e.round);
    if (_faseAnterior != null && fase != _faseAnterior) {
      // Campana: cambio de fase.
      HapticFeedback.heavyImpact();
      SystemSound.play(SystemSoundType.alert);
      _avisoUltimos = false;
    }
    if (e.ultimos(_c!.avisoFinalSeg) && !_avisoUltimos) {
      _avisoUltimos = true;
      HapticFeedback.mediumImpact();
      SystemSound.play(SystemSoundType.click);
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
    final hechos = _c == null ? 0 : roundsHechos(_c!, _transcurrido(DateTime.now()));
    _tic?.cancel();
    await _avisos.quitarCampanas();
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
        appBar: AppBar(title: const Text('Box')),
        body: SafeArea(
          child: AnimatedSwitcher(
            duration: duracionMov(context, MovMatix.media),
            child: _corriendo
                ? _VistaRounds(
                    key: const ValueKey('rounds'),
                    c: _c!,
                    estado: estadoRounds(_c!, _transcurrido(DateTime.now())),
                    enPausa: _enPausa,
                    pausar: _pausar,
                    parar: _parar,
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
      children: [
        TarjetaEntreno(
          child: Column(
            children: [
              fila(
                'Rounds',
                '${c.rounds}',
                () => cambiar(c.copyWith(rounds: (c.rounds - 1).clamp(1, kMaxRoundsAviso))),
                () => cambiar(c.copyWith(rounds: (c.rounds + 1).clamp(1, kMaxRoundsAviso))),
              ),
              fila(
                'Duración del round',
                mmss(Duration(seconds: c.roundSeg)),
                () => cambiar(c.copyWith(roundSeg: (c.roundSeg - 30).clamp(30, 600))),
                () => cambiar(c.copyWith(roundSeg: (c.roundSeg + 30).clamp(30, 600))),
              ),
              fila(
                'Descanso',
                mmss(Duration(seconds: c.descansoSeg)),
                () => cambiar(c.copyWith(descansoSeg: (c.descansoSeg - 15).clamp(0, 300))),
                () => cambiar(c.copyWith(descansoSeg: (c.descansoSeg + 15).clamp(0, 300))),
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
      ],
    );
  }
}

class _VistaRounds extends StatelessWidget {
  const _VistaRounds({
    super.key,
    required this.c,
    required this.estado,
    required this.enPausa,
    required this.pausar,
    required this.parar,
  });
  final ConfigRounds c;
  final EstadoRounds estado;
  final bool enPausa;
  final VoidCallback pausar;
  final VoidCallback parar;

  @override
  Widget build(BuildContext context) {
    final ultimos = estado.ultimos(c.avisoFinalSeg);
    final (titulo, color) = switch (estado.fase) {
      FaseRound.preparacion => ('Prepárate', MatixColors.muted),
      FaseRound.round => (
        'Round ${estado.round} de ${c.rounds}',
        ultimos ? MatixColors.red : colorEntreno,
      ),
      FaseRound.descanso => ('Descanso', MatixColors.teal),
      FaseRound.terminado => ('Terminaste', MatixColors.green),
    };
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              titulo,
              style: TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
            if (estado.fase == FaseRound.descanso)
              Text(
                'Sigue el round ${estado.round}',
                style: TextStyle(color: MatixColors.muted),
              ),
            const SizedBox(height: 20),
            AnilloAnimado(
              valor: 1 - estado.progreso,
              size: 260,
              grosor: 18,
              color: color,
              child: Text(
                mmss(estado.restante + const Duration(milliseconds: 999)),
                style: TextStyle(
                  fontSize: 68,
                  fontWeight: FontWeight.w800,
                  color: MatixColors.text,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 1; i <= c.rounds; i++)
                  Container(
                    width: 10,
                    height: 10,
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: i < estado.round ||
                              estado.fase == FaseRound.terminado
                          ? colorEntreno
                          : MatixColors.hairline,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 28),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                OutlinedButton.icon(
                  onPressed: pausar,
                  icon: Icon(enPausa ? Icons.play_arrow : Icons.pause),
                  label: Text(enPausa ? 'Seguir' : 'Pausa'),
                ),
                const SizedBox(width: 12),
                FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: colorEntreno),
                  onPressed: parar,
                  icon: const Icon(Icons.stop),
                  label: const Text('Terminar'),
                ),
              ],
            ),
          ],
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
                onPressed: () => setState(() => _rounds = (_rounds - 1).clamp(1, 30)),
                icon: const Icon(Icons.remove_circle_outline),
              ),
              Text(
                '$_rounds',
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
              IconButton(
                tooltip: 'Más',
                onPressed: () => setState(() => _rounds = (_rounds + 1).clamp(1, 30)),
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
              onPressed: () => Navigator.pop(context, (_rounds, _m, _notas.text)),
              child: const Text('Guardar'),
            ),
          ),
        ],
      ),
    );
  }
}
