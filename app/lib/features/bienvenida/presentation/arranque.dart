/// Arranque de la app: splash animado con la mascota (cada vez que abres) y,
/// la primera vez, la bienvenida. La app de verdad ([child]) se arma debajo
/// desde el inicio, así que el splash no la retrasa.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/movimiento.dart';
import '../../../theme/matix_colors.dart';
import '../../../widgets/matix_personaje.dart';
import '../bienvenida.dart';
import 'bienvenida_screen.dart';

class Arranque extends ConsumerStatefulWidget {
  const Arranque({super.key, required this.child});
  final Widget child;

  @override
  ConsumerState<Arranque> createState() => _ArranqueState();
}

class _ArranqueState extends ConsumerState<Arranque>
    with SingleTickerProviderStateMixin {
  /// 0 → 0.75: la mascota entra; 0.75 → 1: el splash se desvanece.
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );
  bool _splash = true;
  bool _bienvenidaCerrada = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_splash || _c.isAnimating || _c.isCompleted) return;
    if (menosMovimiento(context)) {
      _splash = false;
      return;
    }
    _c.forward().whenComplete(() {
      if (mounted) setState(() => _splash = false);
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final vista = ref.watch(bienvenidaVistaProvider).valueOrNull ?? true;
    final verBienvenida = !vista && !_bienvenidaCerrada;
    return Stack(
      children: [
        widget.child,
        if (verBienvenida)
          Positioned.fill(
            child: BienvenidaScreen(
              alTerminar: () => setState(() => _bienvenidaCerrada = true),
            ),
          ),
        if (_splash)
          Positioned.fill(
            child: IgnorePointer(child: _Splash(animacion: _c)),
          ),
      ],
    );
  }
}

class _Splash extends StatelessWidget {
  const _Splash({required this.animacion});
  final Animation<double> animacion;

  @override
  Widget build(BuildContext context) {
    final entra = CurvedAnimation(
      parent: animacion,
      curve: const Interval(0, 0.5, curve: MovMatix.resorte),
    );
    final texto = CurvedAnimation(
      parent: animacion,
      curve: const Interval(0.25, 0.6, curve: MovMatix.curva),
    );
    final sale = CurvedAnimation(
      parent: animacion,
      curve: const Interval(0.75, 1, curve: MovMatix.salida),
    );
    return AnimatedBuilder(
      animation: animacion,
      builder: (context, _) => Opacity(
        opacity: 1 - sale.value,
        child: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color(0xFF7A5CF0),
                MatixColors.moradoFuerte,
                Color(0xFF3A2A8C),
              ],
            ),
          ),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Transform.scale(
                  scale: 0.6 + 0.4 * entra.value + 0.08 * sale.value,
                  child: Opacity(
                    opacity: entra.value.clamp(0.0, 1.0),
                    child: Container(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFFB9A6FF).withValues(
                              alpha: 0.45 * entra.value.clamp(0.0, 1.0),
                            ),
                            blurRadius: 60,
                            spreadRadius: 6,
                          ),
                        ],
                      ),
                      child: const MatixPersonaje(
                        gesto: GestoMatix.feliz,
                        size: 132,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Opacity(
                  opacity: texto.value,
                  child: Transform.translate(
                    offset: Offset(0, 10 * (1 - texto.value)),
                    child: const Text(
                      'Matix',
                      style: TextStyle(
                        fontSize: 34,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.8,
                        color: Colors.white,
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
