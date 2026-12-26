/// Matix protagonista de Hoy: grande, vivo y con algo útil que decir.
///
/// - Reacciona a la hora y a tu día ([estadoMatixHoy]): saluda de mañana,
///   celebra cuando cierras todo, se preocupa con lo atrasado y duerme de
///   noche.
/// - Flota y su halo respira; al tocarlo rebota, hace un gesto y cambia la
///   frase (todas con tus datos, sin IA).
/// - Con "reducir movimiento" queda quieto, en su pose. Con la pestaña
///   oculta, los tickers se silencian (TickerMode) y la animación del
///   personaje se pausa ([MatixAnimado]).
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/movimiento.dart';
import '../../../theme/matix_colors.dart';
import '../../../widgets/matix_animado.dart';
import '../../../widgets/matix_personaje.dart';
import '../domain/animo_matix.dart';

/// Lado del personaje en la tarjeta (sobre [kMinLadoAnimado]: se anima).
const kLadoMatixHoy = 88.0;

class MatixHoy extends StatefulWidget {
  const MatixHoy({super.key, required this.saludo, required this.estado});

  /// "Buenos días, Gian".
  final String saludo;
  final EstadoMatixHoy estado;

  @override
  State<MatixHoy> createState() => _MatixHoyState();
}

class _MatixHoyState extends State<MatixHoy> with TickerProviderStateMixin {
  /// Ciclo de reposo: flotar, halo que respira y las "z" de la noche.
  late final AnimationController _vida = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 4200),
  );

  /// El gesto de un toque o de un cambio de ánimo (rebote o temblor).
  late final AnimationController _gesto = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 650),
    value: 1,
  );

  int _frase = 0;
  int _toques = 0;
  EstadoMatix? _animacion;

  @override
  void initState() {
    super.initState();
    _animacion = _animacionDe(widget.estado.animo);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (menosMovimiento(context)) {
      _vida.stop();
      _vida.value = 0;
    } else if (!_vida.isAnimating) {
      _vida.repeat();
    }
  }

  @override
  void didUpdateWidget(MatixHoy old) {
    super.didUpdateWidget(old);
    if (old.estado.animo != widget.estado.animo) {
      // Cambió su día (cerraste lo último, se hizo de noche): otro gesto.
      _frase = 0;
      _animacion = _animacionDe(widget.estado.animo);
      _toques++;
      if (!menosMovimiento(context)) _gesto.forward(from: 0);
    } else if (_frase >= widget.estado.frases.length) {
      _frase = 0;
    }
  }

  @override
  void dispose() {
    _vida.dispose();
    _gesto.dispose();
    super.dispose();
  }

  static EstadoMatix? _animacionDe(AnimoMatix a) => switch (a) {
    AnimoMatix.saluda => EstadoMatix.saluda,
    AnimoMatix.celebra => EstadoMatix.celebra,
    _ => null,
  };

  static GestoMatix _poseDe(AnimoMatix a) => switch (a) {
    AnimoMatix.saluda => GestoMatix.feliz,
    AnimoMatix.atento => GestoMatix.feliz,
    AnimoMatix.preocupado => GestoMatix.sorpresa,
    AnimoMatix.celebra => GestoMatix.celebra,
    AnimoMatix.duerme => GestoMatix.duerme,
  };

  /// El color del halo según el ánimo.
  static Color _tono(AnimoMatix a) => switch (a) {
    AnimoMatix.preocupado => MatixColors.amber,
    AnimoMatix.celebra => MatixColors.green,
    AnimoMatix.duerme => const Color(0xFF5B6BD8),
    _ => MatixColors.purple,
  };

  void _tocar() {
    Tacto.ligero();
    setState(() {
      final n = widget.estado.frases.length;
      _frase = n == 0 ? 0 : (_frase + 1) % n;
      _toques++;
      // Al tocarlo hace un gesto: explica si está atento, saluda de mañana,
      // celebra otra vez si ya cerraste todo. Dormido o preocupado, solo
      // rebota (no se pone a bailar con algo atrasado).
      _animacion = switch (widget.estado.animo) {
        AnimoMatix.atento => EstadoMatix.explica,
        AnimoMatix.saluda => EstadoMatix.saluda,
        AnimoMatix.celebra => EstadoMatix.celebra,
        _ => null,
      };
    });
    if (!menosMovimiento(context)) _gesto.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final estado = widget.estado;
    final animo = estado.animo;
    final tono = _tono(animo);
    final oscuro = MatixColors.esOscuro;
    final frase = estado.frases[_frase.clamp(0, estado.frases.length - 1)];
    // Fondo opaco (mezclado con la tarjeta): la sombra no se ve a través.
    final arriba = Color.alphaBlend(
      tono.withValues(alpha: oscuro ? 0.24 : 0.14),
      MatixColors.card,
    );
    final abajo = Color.alphaBlend(
      MatixColors.purple.withValues(alpha: oscuro ? 0.10 : 0.04),
      MatixColors.card,
    );
    final corta = duracionMov(context, MovMatix.media);
    return Semantics(
      button: true,
      label: 'Matix. $frase',
      hint: estado.frases.length > 1 ? 'Toca para otra' : null,
      excludeSemantics: true,
      child: AnimatedContainer(
        duration: duracionMov(context, MovMatix.larga),
        curve: MovMatix.curva,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [arriba, abajo],
          ),
          border: Border.all(
            color: Color.alphaBlend(
              tono.withValues(alpha: 0.30),
              MatixColors.hairline,
            ),
          ),
          boxShadow: [
            BoxShadow(
              color: tono.withValues(alpha: oscuro ? 0.18 : 0.14),
              blurRadius: 24,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Material(
          type: MaterialType.transparency,
          borderRadius: BorderRadius.circular(24),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: _tocar,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 10, 16, 10),
              child: Row(
                children: [
                  _escenario(animo, tono),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            widget.saludo,
                            key: const ValueKey('hoy-saludo'),
                            maxLines: 1,
                            softWrap: false,
                            style: TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.5,
                              color: MatixColors.text,
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        AnimatedSwitcher(
                          duration: corta,
                          switchInCurve: MovMatix.curva,
                          switchOutCurve: MovMatix.salida,
                          layoutBuilder: (actual, previos) => Stack(
                            alignment: Alignment.topLeft,
                            children: [...previos, if (actual != null) actual],
                          ),
                          transitionBuilder: (hijo, a) => FadeTransition(
                            opacity: a,
                            child: SlideTransition(
                              position: Tween(
                                begin: const Offset(0, 0.25),
                                end: Offset.zero,
                              ).animate(a),
                              child: hijo,
                            ),
                          ),
                          child: Text(
                            frase,
                            key: ValueKey('frase-$frase'),
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14,
                              height: 1.35,
                              fontWeight: FontWeight.w500,
                              color: MatixColors.text.withValues(alpha: 0.82),
                            ),
                          ),
                        ),
                        if (estado.frases.length > 1) ...[
                          const SizedBox(height: 8),
                          _Puntos(
                            total: estado.frases.length,
                            actual: _frase,
                            color: tono,
                          ),
                        ],
                      ],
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

  /// Matix con su halo, flotando; de noche, con sus "z".
  Widget _escenario(AnimoMatix animo, Color tono) {
    const lado = kLadoMatixHoy;
    final anim = _animacion;
    final personaje = anim != null
        ? MatixAnimado(
            key: ValueKey('anim-$_toques-${anim.name}'),
            estado: anim,
            size: lado,
          )
        : MatixPersonaje(
            key: ValueKey('pose-${_poseDe(animo).name}'),
            gesto: _poseDe(animo),
            size: lado,
          );
    return SizedBox(
      width: lado + 16,
      height: lado + 16,
      child: AnimatedBuilder(
        animation: Listenable.merge([_vida, _gesto]),
        builder: (context, hijo) {
          final v = _vida.value;
          final g = _gesto.value;
          final enGesto = g < 1;
          // Dormido flota más lento y más bajo.
          final amplitud = animo == AnimoMatix.duerme ? 2.0 : 4.0;
          final flota = math.sin(2 * math.pi * v) * amplitud;
          final respira = 0.92 + 0.08 * (0.5 + 0.5 * math.sin(2 * math.pi * v));
          // Rebote al tocar (sube y se estira); preocupado tiembla.
          final salto = enGesto ? math.sin(math.pi * g) : 0.0;
          final temblor = enGesto && animo == AnimoMatix.preocupado
              ? math.sin(g * math.pi * 6) * (1 - g) * 0.12
              : 0.0;
          return Stack(
            alignment: Alignment.center,
            clipBehavior: Clip.none,
            children: [
              Transform.scale(
                scale: respira,
                child: Container(
                  width: lado + 12,
                  height: lado + 12,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        tono.withValues(alpha: 0.38),
                        tono.withValues(alpha: 0.0),
                      ],
                    ),
                  ),
                ),
              ),
              Transform.translate(
                offset: Offset(0, flota - 10 * salto),
                child: Transform.rotate(
                  angle: temblor,
                  child: Transform.scale(
                    scaleX: 1 + 0.06 * salto,
                    scaleY: 1 - 0.04 * salto,
                    child: hijo,
                  ),
                ),
              ),
              if (animo == AnimoMatix.duerme && !menosMovimiento(context))
                for (var i = 0; i < 3; i++) _zeta(i, v, tono),
            ],
          );
        },
        child: AnimatedSwitcher(
          duration: duracionMov(context, MovMatix.media),
          child: personaje,
        ),
      ),
    );
  }

  /// Una "z" que sube y se desvanece, desfasada de las otras.
  Widget _zeta(int i, double v, Color tono) {
    final p = (v + i / 3) % 1;
    return Positioned(
      right: 14 + 7.0 * i - 4 * p,
      top: 24 - 22 * p,
      child: Opacity(
        opacity: (math.sin(math.pi * p)).clamp(0.0, 1.0),
        child: Text(
          'z',
          style: TextStyle(
            fontSize: 12 + 4.0 * i,
            fontWeight: FontWeight.w800,
            color: Color.alphaBlend(
              tono.withValues(alpha: 0.85),
              MatixColors.text,
            ),
          ),
        ),
      ),
    );
  }
}

/// Puntos que dicen cuántas frases hay y en cuál vas.
class _Puntos extends StatelessWidget {
  const _Puntos({
    required this.total,
    required this.actual,
    required this.color,
  });
  final int total;
  final int actual;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final d = duracionMov(context, MovMatix.corta);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < total; i++)
          AnimatedContainer(
            duration: d,
            curve: MovMatix.curva,
            margin: const EdgeInsets.only(right: 4),
            width: i == actual ? 14 : 5,
            height: 5,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(3),
              color: i == actual
                  ? color
                  : MatixColors.muted.withValues(alpha: 0.35),
            ),
          ),
      ],
    );
  }
}
