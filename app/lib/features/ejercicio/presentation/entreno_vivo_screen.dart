import 'package:matix/core/sonido/sonido_matix.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/formatos.dart';
import '../../../core/movimiento.dart';
import '../../../theme/matix_colors.dart';
import '../../../widgets/animados.dart';
import '../application/acciones_entreno.dart';
import '../application/coach_entreno.dart';
import '../domain/alternativas.dart';
import '../domain/entrenador.dart';
import '../domain/entreno_vivo.dart';
import '../domain/historial.dart';
import '../domain/progresiones.dart';
import '../domain/rutina.dart';
import '../domain/sesion.dart';
import '../domain/temporizador.dart';
import '../providers/ejercicio_providers.dart';
import 'alternativas_sheet.dart';
import 'widgets_entreno.dart';

ThemeData temaVivo(BuildContext context) {
  final base = Theme.of(context);
  final cs = ColorScheme.fromSeed(
    seedColor: ambarVivo,
    brightness: Brightness.dark,
  ).copyWith(primary: ambarVivo, onPrimary: fondoVivo, surface: fondoVivo);
  return base.copyWith(
    colorScheme: cs,
    brightness: Brightness.dark,
    scaffoldBackgroundColor: fondoVivo,
    textTheme: base.textTheme.apply(
      bodyColor: Colors.white,
      displayColor: Colors.white,
    ),
    iconTheme: const IconThemeData(color: Colors.white),
    // Colores propios: la pantalla siempre es oscura, aunque la app esté en
    // modo claro (si no, los chips y botones heredan letra pálida).
    chipTheme: const ChipThemeData(
      backgroundColor: botonVivo,
      selectedColor: ambarVivo,
      disabledColor: botonVivo,
      checkmarkColor: fondoVivo,
      labelStyle: TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
      secondaryLabelStyle: TextStyle(
        color: fondoVivo,
        fontWeight: FontWeight.w700,
      ),
      side: BorderSide(color: Color(0x40FFFFFF)),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: Colors.white,
        disabledForegroundColor: const Color(0x61FFFFFF),
        side: const BorderSide(color: Color(0x66FFFFFF)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: ambarVivo,
        disabledForegroundColor: const Color(0x61FFFFFF),
      ),
    ),
    checkboxTheme: CheckboxThemeData(
      checkColor: const WidgetStatePropertyAll(fondoVivo),
      fillColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? ambarVivo : null,
      ),
      side: const BorderSide(color: Color(0xB3FFFFFF), width: 1.5),
    ),
    listTileTheme: const ListTileThemeData(
      textColor: Colors.white,
      iconColor: Colors.white,
    ),
    dividerColor: const Color(0x33FFFFFF),
  );
}

/// Botón grande de abajo (ámbar con tinta oscura), como en el boceto.
Widget botonGrandeVivo(String texto, VoidCallback? onPressed) => SizedBox(
  height: 58,
  width: double.infinity,
  child: FilledButton(
    style: FilledButton.styleFrom(
      backgroundColor: ambarVivo,
      foregroundColor: fondoVivo,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
    ),
    onPressed: onPressed,
    child: Text(texto),
  ),
);

/// Entreno en vivo: ejercicio actual, serie X de N, registro en un toque y
/// descanso animado que avisa al terminar aunque la pantalla esté apagada.
class EntrenoVivoScreen extends ConsumerStatefulWidget {
  const EntrenoVivoScreen({
    super.key,
    required this.titulo,
    required this.ejercicios,
    this.rutinaId,
    this.enfoque = Enfoque.otro,
    this.calentar = true,
    this.devolver = false,
  });

  final String titulo;
  final String? rutinaId;
  final List<EjercicioRutina> ejercicios;

  /// Para el calentamiento que toca (empuje, tirón, piernas, core).
  final Enfoque enfoque;

  /// Pasar por el calentamiento antes de la primera serie.
  final bool calentar;

  /// Parte de una salida (trote y barras): al terminar no guarda, devuelve
  /// el [EntrenoVivo] para que todo quede en una sola sesión.
  final bool devolver;

  @override
  ConsumerState<EntrenoVivoScreen> createState() => _EntrenoVivoState();
}

class _EntrenoVivoState extends ConsumerState<EntrenoVivoScreen>
    with WidgetsBindingObserver {
  late EntrenoVivo _v = EntrenoVivo.empezar(
    widget.titulo,
    widget.ejercicios,
    DateTime.now(),
    rutinaId: widget.rutinaId,
  );
  Timer? _tic;
  int _valor = 0;
  double _lastre = 0;
  String _claveValor = '';
  DateTime? _cuentaInicio; // ejercicios de tiempo
  bool _guardando = false;
  ResultadoEntreno? _resultado;
  Object? _errorGuardar;
  bool _avisoDescansoDado = false;
  late final _avisos = ref.read(avisosEntrenoProvider);
  late final _voz = ref.read(vozEntrenoProvider);

  /// Calentamiento de 5 min antes de la primera serie (se puede saltar).
  late bool _calentando = widget.calentar && widget.ejercicios.isNotEmpty;
  final _calentado = <int>{};

  /// Último número de la cuenta 3-2-1 que se cantó en este descanso.
  int? _conteoDicho;
  MetaSerie? _meta;

  bool get _vozActiva => ref.read(vozActivaProvider);

  void _decir(String t) {
    if (_vozActiva) unawaited(_voz.decir(t));
  }

  /// "Vamos: dominada, serie 2 de 3. Meta 10."
  void _anunciarSerie() {
    final e = _v.actual;
    if (e == null) return;
    final meta = _meta == null ? '' : ' Meta ${_meta!.valor}.';
    _decir('Vamos: ${e.nombre}, ${_v.textoSerie.toLowerCase()}.$meta');
  }

  @override
  void initState() {
    super.initState();
    unawaited(_voz.pantallaEncendida(true));
    _avisos.quitarDescanso();
    WidgetsBinding.instance.addObserver(this);
    _tic = Timer.periodic(const Duration(milliseconds: 250), (_) => _alTic());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _tic?.cancel();
    _avisos.quitarDescanso();
    unawaited(_voz.pantallaEncendida(false));
    unawaited(_voz.callar());
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _alTic();
  }

  void _alTic() {
    if (!mounted) return;
    final ahora = DateTime.now();
    final d = _v.descanso;
    if (d != null && d.terminado(ahora)) {
      if (!_avisoDescansoDado) {
        _avisoDescansoDado = true;
        HapticFeedback.heavyImpact();
        unawaited(avisoSonoro(EfectoMatix.finDescanso));
      }
      setState(() => _v = _v.sinDescanso());
      _conteoDicho = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _anunciarSerie();
      });
      return;
    }
    if (d != null) {
      // Cuenta 3-2-1 en voz, como un coach al lado.
      final quedan = (d.restante(ahora).inMilliseconds / 1000).ceil();
      if (quedan >= 1 && quedan <= 3 && _conteoDicho != quedan) {
        _conteoDicho = quedan;
        _decir(const {3: 'tres', 2: 'dos', 1: 'uno'}[quedan]!);
      }
    }
    final e = _v.actual;
    if (_cuentaInicio != null && e != null) {
      final pasado = ahora.difference(_cuentaInicio!).inSeconds;
      if (pasado >= e.segundos) {
        HapticFeedback.heavyImpact();
        unawaited(avisoSonoro(EfectoMatix.finDescanso));
        setState(() {
          _valor = e.segundos;
          _cuentaInicio = null;
        });
        return;
      }
    }
    if (d != null || _cuentaInicio != null) setState(() {});
  }

  /// Prellena el contador al cambiar de serie o de ejercicio.
  void _prepararValor(List<Sesion> sesiones) {
    final e = _v.actual;
    if (e == null) return;
    final clave = '${_v.indice}#${_v.serie}';
    if (clave == _claveValor) return;
    _claveValor = clave;
    final ult = ultimaVez(sesiones, e.nombre);
    // Meta de hoy (doble progresión): la vez pasada + 1 en esta serie.
    _meta = metaDeHoy(e, ult, _v.serie);
    // Lo de la serie anterior de HOY manda sobre la vez pasada.
    final hoyMismo = _v.registros.where((r) => r.orden == _v.indice).toList();
    _valor = hoyMismo.isNotEmpty
        ? ((e.tipo == TipoEjercicio.tiempo
                  ? hoyMismo.last.segundos
                  : hoyMismo.last.reps) ??
              _meta!.valor)
        : _meta!.valor;
    if (e.lastre) {
      final conPeso = [...hoyMismo, ...ult].where((s) => s.lastreKg != null);
      _lastre = conPeso.isEmpty ? 0 : conPeso.first.lastreKg!;
    }
    _cuentaInicio = null;
  }

  Future<void> _registrar() async {
    final e = _v.actual;
    if (e == null) return;
    // Sin sonido: cada serie ya termina con el aviso del descanso.
    Tacto.exito(null);
    final ahora = DateTime.now();
    setState(() {
      _v = _v.registrar(
        ahora,
        reps: e.tipo == TipoEjercicio.tiempo ? null : _valor,
        segundos: e.tipo == TipoEjercicio.tiempo ? _valor : null,
        lastreKg: e.lastre ? _lastre : null,
      );
      _avisoDescansoDado = false;
    });
    await _programarDescanso();
    if (_v.terminado) await _guardar();
  }

  Future<void> _programarDescanso() async {
    final avisos = _avisos;
    final d = _v.descanso;
    if (d == null) {
      await avisos.quitarDescanso();
      return;
    }
    final sig = _v.actual;
    await avisos.finDescanso(
      d.fin,
      sig == null
          ? 'lo que sigue'
          : '${sig.nombre}, ${_v.textoSerie.toLowerCase()}',
    );
  }

  Future<void> _guardar() async {
    if (widget.devolver) {
      if (mounted) Navigator.of(context).pop(_v);
      return;
    }
    if (_v.registros.isEmpty) {
      if (mounted) Navigator.of(context).pop();
      return;
    }
    setState(() {
      _guardando = true;
      _errorGuardar = null;
    });
    try {
      final r = await guardarEntreno(ref, _v);
      if (!mounted) return;
      setState(() => _resultado = r);
      celebrar(
        context,
        texto: r.records.isNotEmpty
            ? 'Récord nuevo'
            : _v.seriesHechas >= _v.totalSeries
            ? 'Entreno completo'
            : 'Bien por moverte',
      );
    } catch (e) {
      if (mounted) setState(() => _errorGuardar = e);
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  Future<void> _salir() async {
    if (_resultado != null || _v.registros.isEmpty) {
      Navigator.of(context).pop();
      return;
    }
    final r = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Terminas aquí?'),
        content: Text(
          'Llevas ${_v.seriesHechas} de ${_v.totalSeries} series. '
          '${widget.devolver ? 'Sigues con lo que falta de la salida.' : 'Lo que hiciste se guarda.'}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'seguir'),
            child: const Text('Seguir entrenando'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'descartar'),
            child: Text(
              widget.devolver ? 'Descartar series' : 'Salir sin guardar',
            ),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, 'terminar'),
            child: Text(
              widget.devolver ? 'Pasar a lo que sigue' : 'Terminar y guardar',
            ),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (r == 'terminar') {
      setState(() => _v = _v.terminar());
      await _avisos.quitarDescanso();
      await _guardar();
    } else if (r == 'descartar') {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final sesiones = ref.watch(sesionesProvider).valueOrNull ?? const [];
    _prepararValor(sesiones);
    final terminado = _v.terminado;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _salir();
      },
      child: Theme(
        data: temaVivo(context),
        child: Scaffold(
          backgroundColor: fondoVivo,
          appBar: AppBar(
            backgroundColor: fondoVivo,
            foregroundColor: Colors.white,
            surfaceTintColor: Colors.transparent,
            automaticallyImplyLeading: false,
            leadingWidth: 104,
            leading: TextButton(
              style: TextButton.styleFrom(
                foregroundColor: const Color(0xFFB9AEFF),
                textStyle: const TextStyle(fontSize: 15),
              ),
              onPressed: _salir,
              child: const Text('Terminar'),
            ),
            actions: [
              IconButton(
                tooltip: ref.watch(vozActivaProvider)
                    ? 'Silenciar la voz'
                    : 'Activar la voz',
                onPressed: () => ref.read(vozActivaProvider.notifier).cambiar(),
                icon: Icon(
                  ref.watch(vozActivaProvider)
                      ? Icons.volume_up_rounded
                      : Icons.volume_off_rounded,
                  color: tenueVivo,
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(right: 16),
                child: Text(
                  terminado
                      ? widget.titulo
                      : '${widget.titulo} · ejercicio ${_v.indice + 1} de ${_v.ejercicios.length}',
                  style: const TextStyle(fontSize: 13, color: tenueVivo),
                ),
              ),
            ],
            bottom: PreferredSize(
              preferredSize: const Size.fromHeight(6),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: BarraAnimada(
                  valor: _v.progreso,
                  color: ambarVivo,
                  fondo: botonVivo,
                  alto: 6,
                ),
              ),
            ),
          ),
          body: SafeArea(
            child: AnimatedSwitcher(
              duration: duracionMov(context, MovMatix.media),
              child: _calentando && !terminado
                  ? _VistaCalentamiento(
                      key: const ValueKey('calentamiento'),
                      pasos: calentamientoPara(widget.enfoque),
                      hechos: _calentado,
                      marcar: (i) => setState(
                        () => _calentado.contains(i)
                            ? _calentado.remove(i)
                            : _calentado.add(i),
                      ),
                      listo: () {
                        setState(() => _calentando = false);
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          if (mounted) _anunciarSerie();
                        });
                      },
                    )
                  : terminado
                  ? ResumenEntreno(
                      key: const ValueKey('resumen'),
                      v: _v,
                      resultado: _resultado,
                      guardando: _guardando,
                      error: _errorGuardar,
                      reintentar: _guardar,
                    )
                  : _v.descanso != null
                  ? _VistaDescanso(
                      key: const ValueKey('descanso'),
                      v: _v,
                      ajustar: (s) {
                        setState(
                          () => _v = _v.ajustarDescanso(DateTime.now(), s),
                        );
                        _programarDescanso();
                      },
                      saltar: () {
                        setState(() => _v = _v.sinDescanso());
                        _programarDescanso();
                        _anunciarSerie();
                      },
                      esfuerzo: _v.registros.isEmpty
                          ? null
                          : Esfuerzo.deRir(_v.registros.last.rir),
                      marcarEsfuerzo: (x) =>
                          setState(() => _v = _v.marcarEsfuerzo(x?.rir)),
                    )
                  : _VistaSerie(
                      key: ValueKey('serie${_v.indice}#${_v.serie}'),
                      v: _v,
                      valor: _valor,
                      lastre: _lastre,
                      ultima: _v.actual == null
                          ? const []
                          : ultimaVez(sesiones, _v.actual!.nombre),
                      record: _v.actual == null
                          ? null
                          : records(sesiones)[_v.actual!.nombre],
                      meta: _meta,
                      cuentaInicio: _cuentaInicio,
                      cambiarValor: (x) =>
                          setState(() => _valor = x.clamp(0, 999)),
                      cambiarLastre: (x) =>
                          setState(() => _lastre = x.clamp(0, 200).toDouble()),
                      iniciarCuenta: () =>
                          setState(() => _cuentaInicio = DateTime.now()),
                      pararCuenta: () => setState(() {
                        _valor = DateTime.now()
                            .difference(_cuentaInicio!)
                            .inSeconds;
                        _cuentaInicio = null;
                      }),
                      registrar: _registrar,
                      saltar: () => setState(() {
                        _v = _v.saltarEjercicio();
                        if (_v.terminado) _guardar();
                      }),
                      cambiar: () async {
                        final e = _v.actual;
                        if (e == null) return;
                        final a = await elegirAlternativa(context, e);
                        if (a == null || !mounted) return;
                        setState(() {
                          _v = _v.cambiarActual(cambiarPor(e, a));
                          _claveValor = '';
                        });
                        _anunciarSerie();
                      },
                      deshacer: _v.registros.isEmpty
                          ? null
                          : () {
                              setState(() {
                                _v = _v.deshacer();
                                _claveValor = '';
                              });
                              _programarDescanso();
                            },
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

class _VistaSerie extends StatelessWidget {
  const _VistaSerie({
    super.key,
    required this.v,
    required this.valor,
    required this.lastre,
    required this.ultima,
    this.record,
    this.meta,
    required this.cuentaInicio,
    required this.cambiarValor,
    required this.cambiarLastre,
    required this.iniciarCuenta,
    required this.pararCuenta,
    required this.registrar,
    required this.saltar,
    required this.cambiar,
    required this.deshacer,
  });

  final EntrenoVivo v;
  final int valor;
  final double lastre;
  final List<SerieRegistrada> ultima;
  final Record? record;
  final MetaSerie? meta;
  final DateTime? cuentaInicio;
  final ValueChanged<int> cambiarValor;
  final ValueChanged<double> cambiarLastre;
  final VoidCallback iniciarCuenta;
  final VoidCallback pararCuenta;
  final VoidCallback registrar;
  final VoidCallback saltar;
  final VoidCallback cambiar;
  final VoidCallback? deshacer;

  @override
  Widget build(BuildContext context) {
    final e = v.actual!;
    final tiempo = e.tipo == TipoEjercicio.tiempo;
    final unidad = switch (e.tipo) {
      TipoEjercicio.reps => e.porLado ? 'reps por lado' : 'reps',
      TipoEjercicio.tiempo => e.porLado ? 'segundos por lado' : 'segundos',
      TipoEjercicio.rondas => 'rondas',
    };
    final contando = cuentaInicio != null;
    final transcurrido = contando
        ? DateTime.now().difference(cuentaInicio!).inSeconds
        : 0;
    final mostrado = contando
        ? (e.segundos - transcurrido).clamp(0, 9999)
        : valor;
    final p = progresionDe(e.progresion);
    final rango = switch (e.tipo) {
      TipoEjercicio.reps =>
        e.repsMin == e.repsMax ? '${e.repsMax}' : '${e.repsMin}-${e.repsMax}',
      TipoEjercicio.tiempo => '${e.segundos} s',
      TipoEjercicio.rondas => '${e.repsMax} rondas',
    };
    // "La última vez" de ESTA serie (o la última que hizo) y su récord.
    String? ultimaTexto;
    if (ultima.isNotEmpty) {
      final x = ultima.length >= v.serie ? ultima[v.serie - 1] : ultima.last;
      ultimaTexto = tiempo ? '${x.segundos ?? 0} s' : '${x.reps ?? 0}';
      if (x.lastreKg != null && x.lastreKg! > 0) {
        ultimaTexto = '$ultimaTexto con +${_kg(x.lastreKg!)} kg';
      }
    }
    final rec = record == null
        ? null
        : tiempo
        ? (record!.maxSegundos == null ? null : '${record!.maxSegundos} s')
        : (record!.maxReps == null ? null : '${record!.maxReps}');
    // La vez pasada, el rango y el récord (la meta de hoy ya va arriba).
    final pie = [
      if (ultimaTexto != null) 'La última vez: $ultimaTexto',
      if (e.tipo != TipoEjercicio.tiempo && e.repsMin != e.repsMax)
        'rango $rango',
      if (rec != null) 'récord: $rec',
    ].join(' · ');
    final tecnica = e.nota ?? tecnicaDe(e.progresion);
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
      children: [
        Text(
          e.nombre,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 15, color: tenueVivo),
        ),
        const SizedBox(height: 4),
        Text(
          '${v.textoSerie} · meta ${meta == null ? rango : '${meta!.valor}${tiempo ? ' s' : ''}'}${e.porLado ? ' por lado' : ''}',
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w600,
            color: Colors.white,
          ),
        ),
        if (p != null && e.nivel != null) ...[
          const SizedBox(height: 8),
          Center(
            child: Pildora(
              'Nivel ${e.nivel! + 1} de ${p.niveles.length}',
              color: ambarVivo,
            ),
          ),
        ],
        if (tecnica != null) ...[
          const SizedBox(height: 10),
          Text(
            tecnica,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 13,
              fontStyle: FontStyle.italic,
              color: tenueVivo,
            ),
          ),
        ],
        const SizedBox(height: 28),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _BotonRedondo(
              icono: Icons.remove,
              etiqueta: 'Menos',
              onTap: contando
                  ? null
                  : () => cambiarValor(valor - (tiempo ? 5 : 1)),
            ),
            Expanded(
              child: Column(
                children: [
                  Rebote(
                    clave: mostrado,
                    child: Text(
                      tiempo && contando
                          ? mmss(Duration(seconds: mostrado))
                          : '$mostrado',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 96,
                        height: 1,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -3,
                        color: Colors.white,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  Text(unidad, style: const TextStyle(color: tenueVivo)),
                ],
              ),
            ),
            _BotonRedondo(
              icono: Icons.add,
              etiqueta: 'Más',
              onTap: contando
                  ? null
                  : () => cambiarValor(valor + (tiempo ? 5 : 1)),
            ),
          ],
        ),
        if (tiempo) ...[
          const SizedBox(height: 12),
          Center(
            child: OutlinedButton.icon(
              onPressed: contando ? pararCuenta : iniciarCuenta,
              icon: Icon(contando ? Icons.stop : Icons.timer_outlined),
              label: Text(contando ? 'Parar aquí' : 'Contar ${e.segundos} s'),
            ),
          ),
        ],
        if (e.lastre) ...[
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                tooltip: 'Menos lastre',
                onPressed: () => cambiarLastre(lastre - 2.5),
                icon: const Icon(Icons.remove_circle_outline),
              ),
              Text(
                textoLastre(lastre),
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
              IconButton(
                tooltip: 'Más lastre',
                onPressed: () => cambiarLastre(lastre + 2.5),
                icon: const Icon(Icons.add_circle_outline),
              ),
            ],
          ),
        ],
        if (pie.isNotEmpty) ...[
          const SizedBox(height: 20),
          Text(
            pie,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 13, color: tenueVivo),
          ),
        ],
        const SizedBox(height: 28),
        botonGrandeVivo(
          tiempo
              ? 'Serie hecha: $valor s'
              : 'Serie hecha: $valor ${e.tipo == TipoEjercicio.rondas ? 'rondas' : 'reps'}',
          contando ? null : registrar,
        ),
        const SizedBox(height: 8),
        Wrap(
          alignment: WrapAlignment.center,
          children: [
            TextButton.icon(
              onPressed: deshacer,
              icon: const Icon(Icons.undo),
              label: const Text('Deshacer'),
            ),
            TextButton.icon(
              onPressed: cambiar,
              icon: const Icon(Icons.swap_horiz),
              label: const Text('Cambiar'),
            ),
            TextButton.icon(
              onPressed: saltar,
              icon: const Icon(Icons.skip_next),
              label: const Text('Saltar ejercicio'),
            ),
          ],
        ),
        if (v.siguiente != null) ...[
          const SizedBox(height: 12),
          Text(
            'Después: ${v.siguiente!.nombre} · ${v.siguiente!.prescripcion}',
            textAlign: TextAlign.center,
            style: const TextStyle(color: tenueVivo, fontSize: 13),
          ),
        ],
      ],
    );
  }
}

String _kg(double v) => numeroMatix(v, hastaDecimales: 1);

/// Lo que se lee entre los botones de lastre: "Sin lastre" o
/// "+72.5 kg de lastre" (decimales con punto, como en toda la app).
String textoLastre(double kg) =>
    kg == 0 ? 'Sin lastre' : '+${_kg(kg)} kg de lastre';

class _BotonRedondo extends StatelessWidget {
  const _BotonRedondo({
    required this.icono,
    required this.etiqueta,
    this.onTap,
  });
  final IconData icono;
  final String etiqueta;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: etiqueta,
      child: Material(
        color: botonVivo,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap == null
              ? null
              : () {
                  Tacto.ligero();
                  onTap!();
                },
          child: SizedBox(
            width: 64,
            height: 64,
            child: Icon(icono, size: 32, color: Colors.white),
          ),
        ),
      ),
    );
  }
}

class _VistaDescanso extends StatelessWidget {
  const _VistaDescanso({
    super.key,
    required this.v,
    required this.ajustar,
    required this.saltar,
    this.esfuerzo,
    required this.marcarEsfuerzo,
  });
  final EntrenoVivo v;
  final ValueChanged<int> ajustar;
  final VoidCallback saltar;
  final Esfuerzo? esfuerzo;
  final ValueChanged<Esfuerzo?> marcarEsfuerzo;

  @override
  Widget build(BuildContext context) {
    final ahora = DateTime.now();
    final d = v.descanso!;
    final restante = d.restante(ahora);
    final sig = v.actual;
    final ultimos = restante.inSeconds < 10;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
      child: Column(
        children: [
          if (sig != null)
            Text(
              'Sigue: ${sig.nombre} · ${v.textoSerie}',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: Colors.white,
              ),
            ),
          Expanded(
            child: Center(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AnilloAnimado(
                      valor: 1 - d.progreso(ahora),
                      size: 220,
                      grosor: 14,
                      color: ultimos ? const Color(0xFFFCA5A5) : ambarVivo,
                      fondo: botonVivo,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text(
                            'Descanso',
                            style: TextStyle(fontSize: 13, color: tenueVivo),
                          ),
                          Text(
                            mmss(restante + const Duration(milliseconds: 999)),
                            style: const TextStyle(
                              fontSize: 52,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Te aviso al terminar aunque apagues la pantalla',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 13, color: tenueVivo),
                    ),
                    const SizedBox(height: 18),
                    const Text(
                      '¿Cómo estuvo la serie?',
                      style: TextStyle(fontSize: 13, color: tenueVivo),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 8,
                      children: [
                        for (final x in Esfuerzo.values)
                          ChoiceChip(
                            label: Text(
                              x.etiqueta,
                              style: TextStyle(
                                color: esfuerzo == x ? fondoVivo : Colors.white,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            backgroundColor: botonVivo,
                            selectedColor: ambarVivo,
                            checkmarkColor: fondoVivo,
                            side: const BorderSide(color: Color(0x40FFFFFF)),
                            selected: esfuerzo == x,
                            onSelected: (si) => marcarEsfuerzo(si ? x : null),
                          ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        OutlinedButton(
                          onPressed: () => ajustar(-15),
                          child: const Text('-15 s'),
                        ),
                        const SizedBox(width: 8),
                        OutlinedButton(
                          onPressed: () => ajustar(15),
                          child: const Text('+15 s'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
          botonGrandeVivo('Saltar descanso', saltar),
        ],
      ),
    );
  }
}

class ResumenEntreno extends ConsumerStatefulWidget {
  const ResumenEntreno({
    super.key,
    required this.v,
    required this.resultado,
    required this.guardando,
    required this.error,
    required this.reintentar,
    this.troteMin = 0,
    this.minutos,
  });
  final EntrenoVivo v;

  /// Minutos trotados en la salida (0: no hubo).
  final int troteMin;

  /// Lo que duró todo, si ya se sabe.
  final int? minutos;
  final ResultadoEntreno? resultado;
  final bool guardando;
  final Object? error;
  final VoidCallback reintentar;

  @override
  ConsumerState<ResumenEntreno> createState() => _ResumenState();
}

class _ResumenState extends ConsumerState<ResumenEntreno> {
  final _subidas = <String>{};

  /// Doble progresión: qué cambiar la próxima vez en cada ejercicio.
  List<String> get _consejos {
    final v = widget.v;
    return [
      for (final (i, e) in v.ejercicios.indexed)
        ?consejoProximaVez(e, v.registros.where((s) => s.orden == i).toList()),
    ];
  }

  Future<void> _subir(SugerenciaNivel s) async {
    try {
      await ref
          .read(ejercicioRepoProvider)
          .ponerNivel(s.progresion.clave, s.hacia);
      ref.invalidate(nivelesProvider);
      if (!mounted) return;
      setState(() => _subidas.add(s.progresion.clave));
      celebrar(
        context,
        texto: 'Subiste a ${s.progresion.nivel(s.hacia).nombre}',
      );
    } catch (e) {
      if (mounted) avisarError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final v = widget.v;
    final r = widget.resultado;
    final minutos =
        widget.minutos ?? DateTime.now().difference(v.inicio).inMinutes;
    final reps = v.registros.fold(0, (a, s) => a + (s.reps ?? 0));
    const grande = TextStyle(
      fontSize: 26,
      fontWeight: FontWeight.w800,
      color: Colors.white,
    );
    Widget dato(num n, String t) => Expanded(
      child: Column(
        children: [
          ContadorAnimado(valor: n, style: grande),
          Text(t, style: const TextStyle(color: tenueVivo, fontSize: 12)),
        ],
      ),
    );
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(
          widget.guardando
              ? 'Guardando tu entreno…'
              : widget.error != null
              ? 'No se pudo guardar'
              : tituloResumen(v.seriesHechas, v.totalSeries).titulo,
          style: const TextStyle(
            fontSize: 26,
            fontWeight: FontWeight.w800,
            color: Colors.white,
          ),
        ),
        if (!widget.guardando &&
            widget.error == null &&
            tituloResumen(v.seriesHechas, v.totalSeries).nota != null) ...[
          const SizedBox(height: 4),
          Text(
            tituloResumen(v.seriesHechas, v.totalSeries).nota!,
            style: const TextStyle(fontSize: 14, color: tenueVivo),
          ),
        ],
        const SizedBox(height: 16),
        TarjetaEntreno(
          color: botonVivo,
          child: Row(
            children: [
              dato(minutos, 'minutos'),
              if (widget.troteMin > 0) dato(widget.troteMin, 'de trote'),
              dato(v.seriesHechas, 'series'),
              dato(reps, widget.troteMin > 0 ? 'reps' : 'repeticiones'),
            ],
          ),
        ),
        if (widget.error != null) ...[
          const SizedBox(height: 12),
          Text(
            'Revisa tu conexión. Lo que hiciste sigue aquí.',
            style: TextStyle(color: tenueVivo),
          ),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: widget.reintentar,
            child: const Text('Reintentar'),
          ),
        ],
        if (r != null && r.records.isNotEmpty) ...[
          const _TituloVivo('Récords nuevos'),
          for (final t in r.records)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  Icon(Icons.emoji_events_outlined, color: MatixColors.amber),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(t, style: const TextStyle(color: Colors.white)),
                  ),
                ],
              ),
            ),
        ],
        if (_consejos.isNotEmpty) ...[
          const _TituloVivo('Para la próxima'),
          for (final t in _consejos)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.trending_up_rounded, color: ambarVivo),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(t, style: const TextStyle(color: Colors.white)),
                  ),
                ],
              ),
            ),
        ],
        if (r != null && r.sugerencias.isNotEmpty) ...[
          const _TituloVivo('Listo para subir de nivel'),
          for (final s in r.sugerencias)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: TarjetaEntreno(
                color: botonVivo,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(s.texto, style: const TextStyle(color: Colors.white)),
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerRight,
                      child: _subidas.contains(s.progresion.clave)
                          ? Text(
                              'Hecho, la próxima vez va ${s.progresion.nivel(s.hacia).nombre}.',
                              style: TextStyle(color: MatixColors.green),
                            )
                          : FilledButton(
                              style: FilledButton.styleFrom(
                                backgroundColor: ambarVivo,
                                foregroundColor: fondoVivo,
                              ),
                              onPressed: () => _subir(s),
                              child: const Text('Subir de nivel'),
                            ),
                    ),
                  ],
                ),
              ),
            ),
        ],
        const SizedBox(height: 20),
        botonGrandeVivo(
          'Listo',
          widget.guardando ? null : () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}

class _TituloVivo extends StatelessWidget {
  const _TituloVivo(this.texto);
  final String texto;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 18, 0, 8),
    child: Text(
      texto,
      style: const TextStyle(
        fontSize: 17,
        fontWeight: FontWeight.w700,
        color: Colors.white,
      ),
    ),
  );
}

/// Calentamiento de 5 minutos (lo que se salta y luego duele): toca cada
/// paso al hacerlo, o sáltalo si ya calentaste.
class _VistaCalentamiento extends StatelessWidget {
  const _VistaCalentamiento({
    super.key,
    required this.pasos,
    required this.hechos,
    required this.marcar,
    required this.listo,
  });
  final List<String> pasos;
  final Set<int> hechos;
  final ValueChanged<int> marcar;
  final VoidCallback listo;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Calentamiento · 5 min',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Muñecas y hombros primero: es donde más se lesiona en calistenia.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: tenueVivo),
          ),
          const SizedBox(height: 16),
          Expanded(
            child: ListView(
              children: [
                for (final (i, t) in pasos.indexed)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Material(
                      color: botonVivo,
                      borderRadius: BorderRadius.circular(14),
                      child: CheckboxListTile(
                        value: hechos.contains(i),
                        onChanged: (_) => marcar(i),
                        activeColor: ambarVivo,
                        checkColor: fondoVivo,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        title: Text(
                          t,
                          style: const TextStyle(color: Colors.white),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          botonGrandeVivo(
            hechos.length == pasos.length ? 'Listo, a entrenar' : 'Empezar ya',
            listo,
          ),
        ],
      ),
    );
  }
}

/// Título honesto del resumen: "completo" solo si hiciste todas las
/// series; si no, cuántas y una frase amable.
({String titulo, String? nota}) tituloResumen(int hechas, int total) {
  if (total == 0 || hechas >= total) {
    return (titulo: 'Entreno completo', nota: null);
  }
  final titulo = 'Hiciste $hechas de $total series';
  if (hechas * 2 >= total) {
    return (titulo: titulo, nota: 'Buen trabajo. Cuenta para tu semana.');
  }
  return (
    titulo: titulo,
    nota:
        'Algo es mejor que nada, y cuenta para tu semana. La próxima vas por más.',
  );
}
