import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:matix/core/sonido/sonido_matix.dart';

import '../../../core/comandos/fechas_es.dart' show ahoraLima;
import '../../../core/movimiento.dart';
import '../../../widgets/animados.dart';
import '../application/acciones_entreno.dart';
import '../application/coach_entreno.dart';
import '../domain/entreno_vivo.dart';
import '../domain/propuesta_hoy.dart';
import '../domain/rutina.dart';
import '../domain/sesion.dart';
import '../domain/temporizador.dart';
import '../providers/ejercicio_providers.dart';
import 'cierre_salida.dart';
import 'entreno_vivo_screen.dart';
import 'widgets_entreno.dart';

enum _Fase { ida, bloque, vuelta, cierre, resumen }

/// La salida completa en vivo: trote de ida, barras y trote de vuelta. Todo
/// queda en una sola sesión, con cómo te sentiste. Los relojes van contra la
/// hora real, así que apagar la pantalla no los atrasa.
class SalidaVivoScreen extends ConsumerStatefulWidget {
  const SalidaVivoScreen({super.key, required this.propuesta});
  final Propuesta propuesta;

  @override
  ConsumerState<SalidaVivoScreen> createState() => _SalidaVivoState();
}

class _SalidaVivoState extends ConsumerState<SalidaVivoScreen>
    with WidgetsBindingObserver {
  Propuesta get _p => widget.propuesta;

  late _Fase _fase = _p.ida > 0 ? _Fase.ida : _Fase.bloque;
  final _inicio = DateTime.now();
  Timer? _tic;

  // Reloj del trote en curso.
  Duration _acumulado = Duration.zero;
  DateTime? _desde;
  bool _cumplido = false;

  Duration _troteHecho = Duration.zero;
  EntrenoVivo? _vivo;
  bool _abriendo = false;

  bool _guardando = false;
  Object? _error;
  ResultadoEntreno? _resultado;
  int _minutos = 0;
  late final _avisos = ref.read(avisosEntrenoProvider);
  late final _voz = ref.read(vozEntrenoProvider);

  int get _meta => _fase == _Fase.vuelta ? _p.vuelta : _p.ida;
  Duration get _corrido =>
      _acumulado +
      (_desde == null ? Duration.zero : DateTime.now().difference(_desde!));

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_voz.pantallaEncendida(true));
    _tic = Timer.periodic(const Duration(milliseconds: 500), (_) => _alTic());
    if (_fase == _Fase.ida) {
      _desde = DateTime.now();
      unawaited(_programar());
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) => _abrirBloque());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _tic?.cancel();
    unawaited(_avisos.quitarDescanso());
    unawaited(_voz.pantallaEncendida(false));
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _alTic();
  }

  bool get _trotando => _fase == _Fase.ida || _fase == _Fase.vuelta;

  void _alTic() {
    if (!mounted || !_trotando || _desde == null) return;
    if (!_cumplido && _corrido.inSeconds >= _meta * 60) {
      _cumplido = true;
      unawaited(avisoSonoro(EfectoMatix.finDescanso));
      if (ref.read(vozActivaProvider)) {
        unawaited(_voz.decir('Trote cumplido. $_siguiente'));
      }
    }
    setState(() {});
  }

  String get _siguiente => _fase == _Fase.vuelta
      ? 'Camina un poco para bajar el pulso.'
      : _p.tipo == TipoPropuesta.trote
      ? 'Camina un poco y estira.'
      : 'Vamos a las barras.';

  Future<void> _programar() async {
    if (_desde == null || _cumplido) {
      await _avisos.quitarDescanso();
      return;
    }
    await _avisos.finTrote(
      DateTime.now().add(Duration(minutes: _meta) - _corrido),
      _siguiente,
    );
  }

  void _pausar() {
    Tacto.ligero();
    setState(() {
      if (_desde == null) {
        _desde = DateTime.now();
      } else {
        _acumulado = _corrido;
        _desde = null;
      }
    });
    unawaited(_programar());
  }

  void _cerrarTrote() {
    _troteHecho += _corrido;
    _acumulado = Duration.zero;
    _desde = null;
    _cumplido = false;
    unawaited(_avisos.quitarDescanso());
  }

  Future<void> _seguir() async {
    Tacto.exito(null);
    final eraIda = _fase == _Fase.ida;
    _cerrarTrote();
    if (eraIda && _p.ejercicios.isNotEmpty) {
      setState(() => _fase = _Fase.bloque);
      await _abrirBloque();
    } else {
      setState(() => _fase = _Fase.cierre);
    }
  }

  Future<void> _abrirBloque() async {
    if (_abriendo || !mounted) return;
    _abriendo = true;
    final fuerza = _p.tipo == TipoPropuesta.fuerza;
    final v = await Navigator.of(context).push<EntrenoVivo>(
      MaterialPageRoute(
        builder: (_) => EntrenoVivoScreen(
          titulo: fuerza ? _p.titulo : tituloMovilidad,
          ejercicios: _p.ejercicios,
          rutinaId: _p.rutinaId,
          enfoque: Enfoque.completo,
          calentar: fuerza,
          devolver: true,
        ),
      ),
    );
    _abriendo = false;
    if (!mounted) return;
    unawaited(_voz.pantallaEncendida(true));
    _vivo = v;
    // Salió sin hacer nada y no había trotado: no hay nada que guardar.
    if ((v?.registros.isEmpty ?? true) && _troteHecho.inSeconds < 60) {
      if (_p.vuelta == 0 || v == null) {
        Navigator.of(context).pop();
        return;
      }
    }
    setState(() {
      if (_p.vuelta > 0) {
        _fase = _Fase.vuelta;
        _desde = DateTime.now();
      } else {
        _fase = _Fase.cierre;
      }
    });
    if (_fase == _Fase.vuelta) unawaited(_programar());
  }

  Future<void> _guardar(DatosCierre d) async {
    setState(() {
      _guardando = true;
      _error = null;
    });
    final fin = DateTime.now();
    final soloEstiro = _p.tipo == TipoPropuesta.trote;
    final registros = _vivo?.registros ?? const <SerieRegistrada>[];
    // El estiramiento del día de trote no es fuerza: no va como series.
    final series = soloEstiro && d.troteMin > 0
        ? const <SerieRegistrada>[]
        : registros;
    _minutos = fin.difference(_inicio).inMinutes;
    try {
      final r = await guardarSesionHecha(
        ref,
        sesionDeSalida(
          titulo: soloEstiro && d.troteMin == 0 ? tituloMovilidad : _p.titulo,
          dia: ahoraLima(),
          inicio: _inicio,
          fin: fin,
          minutos: _minutos,
          rutinaId: _p.rutinaId,
          troteMin: d.troteMin,
          km: d.km,
          sensacion: d.sensacion,
          series: series,
        ),
      );
      if (!mounted) return;
      celebrar(
        context,
        texto: r.records.isNotEmpty ? 'Récord nuevo' : 'Salida registrada',
      );
      if (series.isEmpty || _p.tipo != TipoPropuesta.fuerza) {
        Navigator.of(context).pop();
        return;
      }
      setState(() {
        _resultado = r;
        _fase = _Fase.resumen;
        _troteHecho = Duration(minutes: d.troteMin);
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  Future<void> _salir() async {
    final nav = Navigator.of(context);
    if (_fase == _Fase.resumen) return nav.pop();
    final corrido = _troteHecho + (_trotando ? _corrido : Duration.zero);
    final nada = (_vivo?.registros.isEmpty ?? true) && corrido.inSeconds < 60;
    if (nada) return nav.pop();
    final r = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Terminas aquí?'),
        content: const Text('Lo que ya hiciste cuenta igual.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Seguir'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'salir'),
            child: const Text('Salir sin guardar'),
          ),
          if (_fase != _Fase.cierre)
            FilledButton(
              onPressed: () => Navigator.pop(ctx, 'cerrar'),
              child: const Text('Terminar y guardar'),
            ),
        ],
      ),
    );
    if (!mounted) return;
    if (r == 'salir') nav.pop();
    if (r == 'cerrar') {
      if (_trotando) _cerrarTrote();
      setState(() => _fase = _Fase.cierre);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) unawaited(_salir());
      },
      child: Theme(
        data: temaVivo(context),
        child: Scaffold(
          backgroundColor: fondoVivo,
          appBar: AppBar(
            backgroundColor: fondoVivo,
            foregroundColor: Colors.white,
            surfaceTintColor: Colors.transparent,
            leading: IconButton(
              tooltip: 'Salir',
              onPressed: _salir,
              icon: const Icon(Icons.close_rounded),
            ),
            title: Text(
              _p.titulo,
              style: const TextStyle(fontSize: 16, color: Colors.white),
            ),
          ),
          body: SafeArea(
            child: AnimatedSwitcher(
              duration: duracionMov(context, MovMatix.media),
              child: switch (_fase) {
                _Fase.ida || _Fase.vuelta => _VistaTrote(
                  key: ValueKey(_fase),
                  vuelta: _fase == _Fase.vuelta,
                  corrido: _corrido,
                  meta: _meta,
                  pausado: _desde == null,
                  boton: _fase == _Fase.vuelta
                      ? 'Terminé'
                      : _p.tipo == TipoPropuesta.trote
                      ? 'Terminé el trote'
                      : 'Llegué a las barras',
                  pausar: _pausar,
                  seguir: _seguir,
                ),
                _Fase.bloque => const SizedBox.expand(),
                _Fase.cierre => ListView(
                  key: const ValueKey('cierre'),
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                  children: [
                    CierreSalida(
                      oscuro: true,
                      troteMin: (_troteHecho.inSeconds / 60).round(),
                      conTrote: _p.trote > 0,
                      guardando: _guardando,
                      error: _error,
                      alGuardar: _guardar,
                    ),
                  ],
                ),
                _Fase.resumen => ResumenEntreno(
                  key: const ValueKey('resumen'),
                  v: _vivo!,
                  resultado: _resultado,
                  guardando: false,
                  error: null,
                  reintentar: () {},
                  troteMin: _troteHecho.inMinutes,
                  minutos: _minutos,
                ),
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _VistaTrote extends StatelessWidget {
  const _VistaTrote({
    super.key,
    required this.vuelta,
    required this.corrido,
    required this.meta,
    required this.pausado,
    required this.boton,
    required this.pausar,
    required this.seguir,
  });
  final bool vuelta;
  final Duration corrido;
  final int meta;
  final bool pausado;
  final String boton;
  final VoidCallback pausar;
  final VoidCallback seguir;

  @override
  Widget build(BuildContext context) {
    final valor = meta <= 0 ? 1.0 : corrido.inSeconds / (meta * 60);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
      child: Column(
        children: [
          Expanded(
            child: Center(
              child: SingleChildScrollView(
                child: Column(
                  children: [
                    AnilloAnimado(
                      valor: valor.clamp(0.0, 1.0),
                      size: 260,
                      grosor: 12,
                      color: naranjaVivo,
                      fondo: botonVivo,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            pausado
                                ? 'En pausa'
                                : (vuelta ? 'De vuelta' : 'Trotando'),
                            style: const TextStyle(
                              fontSize: 14,
                              color: tenueVivo,
                            ),
                          ),
                          Text(
                            mmss(corrido),
                            style: const TextStyle(
                              fontSize: 64,
                              height: 1.1,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -2,
                              color: Colors.white,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                          Text(
                            valor >= 1 ? 'Meta cumplida' : 'Meta $meta min',
                            style: const TextStyle(
                              fontSize: 14,
                              color: tenueVivo,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 28),
                    const Text(
                      'Ve a un ritmo en el que puedas conversar, pero no '
                      'cantar. Si te falta el aire, camina un rato.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 15, color: Colors.white),
                    ),
                    const SizedBox(height: 16),
                    TextButton.icon(
                      onPressed: pausar,
                      icon: Icon(
                        pausado
                            ? Icons.play_arrow_rounded
                            : Icons.pause_rounded,
                      ),
                      label: Text(pausado ? 'Seguir' : 'Pausar'),
                    ),
                  ],
                ),
              ),
            ),
          ),
          botonGrandeVivo(boton, seguir),
        ],
      ),
    );
  }
}
