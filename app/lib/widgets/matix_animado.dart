import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../core/movimiento.dart';
import 'matix_personaje.dart';

/// Lo que hace Matix animado. Cada estado tiene su animación (WebP animado
/// con transparencia en `assets/mascota/anim/`) y la pose fija que se ve
/// antes, después o en su lugar. Igual que `ESTADOS` de `matix.js`.
enum EstadoMatix {
  entrada('entrada', GestoMatix.normal, unaVez: true),
  saluda('saluda', GestoMatix.normal),
  explica('explica', GestoMatix.normal),
  piensa('piensa', GestoMatix.piensa),
  celebra('celebra', GestoMatix.celebra);

  const EstadoMatix(this.anim, this.fija, {this.unaVez = false});

  final String anim;
  final GestoMatix fija;

  /// Entrada solo tiene sentido una vez: al terminar, encadena con saluda.
  final bool unaVez;

  String get asset => 'assets/mascota/anim/$anim.webp';
}

/// Cómo se dibuja cada animación respecto de la pose fija: la animación viene
/// recortada más holgada (Matix se mueve), así que se agranda `escala` veces
/// y se corre (`izq`, `arr`, en fracciones del lado) para que Matix quede del
/// mismo tamaño y en el mismo sitio. Los números salen de
/// `tools/mascota/generar_mascota.py`.
class EncuadreMatix {
  const EncuadreMatix(this.escala, this.izq, this.arr);
  final double escala;
  final double izq;
  final double arr;
}

const kEncuadresMatix = <EstadoMatix, EncuadreMatix>{
  EstadoMatix.entrada: EncuadreMatix(1.156, -0.078, -0.077),
  EstadoMatix.saluda: EncuadreMatix(1.156, -0.078, -0.077),
  EstadoMatix.explica: EncuadreMatix(1.156, -0.078, -0.077),
  EstadoMatix.piensa: EncuadreMatix(1.156, -0.078, -0.077),
  EstadoMatix.celebra: EncuadreMatix(1.411, -0.127, -0.275),
};

/// Debajo de este lado Matix va siempre en pose fija: la animación no se
/// notaría y gastaría batería.
const kMinLadoAnimado = 64.0;

/// Matix animado, con respaldo en pose fija.
///
/// - Muestra la pose fija hasta que el primer cuadro está listo, y entonces
///   la animación entra con un fundido corto.
/// - Pose fija en vez de animación con "reducir movimiento", si mide menos de
///   [kMinLadoAnimado], si su pestaña no se ve (TickerMode) o si la animación
///   no carga. Nunca deja un hueco.
/// - Las animaciones de una vez terminan en su pose fija; entrada encadena con
///   saluda. [repetir] la deja en bucle (piensa mientras algo se procesa).
/// - Los cuadros se decodifican de a uno, fuera del hilo de la UI, y todo se
///   suelta al salir de la pantalla.
class MatixAnimado extends StatefulWidget {
  const MatixAnimado({
    super.key,
    this.estado = EstadoMatix.saluda,
    this.size = 120,
    this.repetir = false,
    this.alTerminar,
    this.semanticLabel,
  });

  final EstadoMatix estado;
  final double size;
  final bool repetir;
  final VoidCallback? alTerminar;
  final String? semanticLabel;

  static final Map<String, Future<Uint8List?>> _bytes = {};

  /// Deja listos los bytes de unas animaciones (por ejemplo, la bienvenida
  /// precarga entrada y saluda). No decodifica nada: no traba la UI.
  static void precargar(Iterable<EstadoMatix> estados) {
    for (final e in estados) {
      _cargar(e.asset);
    }
  }

  static Future<Uint8List?> _cargar(String asset) => _bytes.putIfAbsent(
    asset,
    () => rootBundle
        .load(asset)
        .then<Uint8List?>((d) => d.buffer.asUint8List())
        .catchError((Object _) {
          _bytes.remove(asset);
          return null;
        }),
  );

  @override
  State<MatixAnimado> createState() => _MatixAnimadoState();
}

class _MatixAnimadoState extends State<MatixAnimado> {
  late EstadoMatix _estado = widget.estado;
  ui.Codec? _codec;
  ui.Image? _cuadro;
  Timer? _siguiente;
  bool _terminado = false;
  bool _activo = false;
  int _carga = 0;

  bool get _puedeAnimar =>
      widget.size >= kMinLadoAnimado &&
      !menosMovimiento(context) &&
      TickerMode.valuesOf(context).enabled;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _ajustar();
  }

  @override
  void didUpdateWidget(MatixAnimado old) {
    super.didUpdateWidget(old);
    if (old.estado != widget.estado) {
      _estado = widget.estado;
      _terminado = false;
      _soltar();
    }
    _ajustar();
  }

  /// Arranca, pausa o suelta según si hoy se puede animar.
  void _ajustar() {
    final puede = _puedeAnimar && !_terminado;
    if (puede && !_activo) {
      _activo = true;
      if (_codec == null) {
        _abrir();
      } else {
        _programar(Duration.zero);
      }
    } else if (!puede && _activo) {
      _activo = false;
      _siguiente?.cancel();
      if (menosMovimiento(context)) _soltar();
    }
  }

  Future<void> _abrir() async {
    final carga = ++_carga;
    final bytes = await MatixAnimado._cargar(_estado.asset);
    if (!mounted || carga != _carga || !_activo) return;
    if (bytes == null) return _terminar(avisar: false);
    try {
      final codec = await ui.instantiateImageCodec(bytes);
      if (!mounted || carga != _carga || !_activo) {
        codec.dispose();
        return;
      }
      _codec = codec;
      _programar(Duration.zero);
    } catch (_) {
      _terminar(avisar: false);
    }
  }

  void _programar(Duration espera) {
    _siguiente?.cancel();
    _siguiente = Timer(espera, _avanzar);
  }

  Future<void> _avanzar() async {
    final codec = _codec;
    if (codec == null || !_activo) return;
    final carga = _carga;
    try {
      final f = await codec.getNextFrame();
      if (!mounted || carga != _carga || !_activo) {
        f.image.dispose();
        return;
      }
      setState(() {
        _cuadro?.dispose();
        _cuadro = f.image;
      });
      // El códec vuelve solo al primer cuadro; contamos para saber cuándo
      // se cierra la vuelta.
      _vistos++;
      final cierra = codec.frameCount > 1 && _vistos % codec.frameCount == 0;
      if (cierra && !widget.repetir) {
        _siguiente?.cancel();
        _siguiente = Timer(f.duration, _alCerrarVuelta);
      } else {
        _programar(f.duration);
      }
    } catch (_) {
      _terminar(avisar: false);
    }
  }

  int _vistos = 0;

  void _alCerrarVuelta() {
    if (!mounted) return;
    if (_estado.unaVez) {
      // Entrada encadena con saluda, como la bienvenida de Logimatix.
      _soltar();
      _activo = false;
      setState(() => _estado = EstadoMatix.saluda);
      _ajustar();
      return;
    }
    _terminar(avisar: true);
  }

  void _terminar({required bool avisar}) {
    _terminado = true;
    _activo = false;
    _soltar();
    if (mounted) setState(() {});
    if (avisar) widget.alTerminar?.call();
  }

  /// Suelta el códec y el cuadro (memoria de la GPU).
  void _soltar() {
    _carga++;
    _siguiente?.cancel();
    _siguiente = null;
    _codec?.dispose();
    _codec = null;
    _cuadro?.dispose();
    _cuadro = null;
    _vistos = 0;
  }

  @override
  void dispose() {
    _activo = false;
    _soltar();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.size;
    final cuadro = _cuadro;
    final enc = kEncuadresMatix[_estado]!;
    final lado = s * enc.escala;
    return Semantics(
      label: widget.semanticLabel,
      image: widget.semanticLabel != null,
      excludeSemantics: true,
      child: SizedBox(
        width: s,
        height: s,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            AnimatedOpacity(
              opacity: cuadro == null ? 1 : 0,
              duration: MovMatix.corta,
              child: MatixPersonaje(gesto: _estado.fija, size: s),
            ),
            if (cuadro != null)
              Positioned(
                left: s * enc.izq,
                top: s * enc.arr,
                width: lado,
                height: lado,
                child: RawImage(
                  image: cuadro,
                  fit: BoxFit.contain,
                  filterQuality: FilterQuality.medium,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
