/// Tarjeta base de Matix: esquinas 20, un degradado suave del color del área
/// en la esquina de arriba, sombra leve en modo claro y un "hundirse" chico
/// al tocarla. Úsala para tarjetas tocables de resumen (Vida, Hoy, Metas).
library;

import 'package:flutter/material.dart';

import '../core/movimiento.dart';
import '../theme/area_colors.dart';
import '../theme/matix_colors.dart';

class TarjetaMatix extends StatefulWidget {
  const TarjetaMatix({
    super.key,
    required this.child,
    this.onTap,
    this.area,
    this.padding = const EdgeInsets.all(16),
  });

  final Widget child;
  final VoidCallback? onTap;

  /// Tiñe la esquina de arriba con el color del área. Sin área, lisa.
  final AreaMatix? area;
  final EdgeInsetsGeometry padding;

  @override
  State<TarjetaMatix> createState() => _TarjetaMatixState();
}

class _TarjetaMatixState extends State<TarjetaMatix> {
  bool _hundida = false;

  void _hundir(bool v) {
    if (widget.onTap == null || _hundida == v) return;
    setState(() => _hundida = v);
  }

  @override
  Widget build(BuildContext context) {
    final area = widget.area;
    final radio = BorderRadius.circular(20);
    return AnimatedScale(
      scale: _hundida ? 0.98 : 1,
      duration: duracionMov(context, MovMatix.corta),
      curve: MovMatix.curva,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radio,
          boxShadow: MatixColors.esOscuro
              ? null
              : [
                  BoxShadow(
                    color: MatixColors.shadowSoft,
                    blurRadius: 18,
                    offset: const Offset(0, 6),
                  ),
                ],
        ),
        child: Material(
          color: MatixColors.card,
          shape: RoundedRectangleBorder(
            borderRadius: radio,
            side: BorderSide(color: MatixColors.hairline),
          ),
          clipBehavior: Clip.antiAlias,
          child: Ink(
            decoration: area == null
                ? null
                : BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      stops: const [0, 0.55],
                      colors: [
                        area.bg.withValues(
                          alpha: MatixColors.esOscuro ? 0.55 : 0.75,
                        ),
                        MatixColors.card,
                      ],
                    ),
                  ),
            child: InkWell(
              onTap: widget.onTap,
              onHighlightChanged: _hundir,
              child: Padding(padding: widget.padding, child: widget.child),
            ),
          ),
        ),
      ),
    );
  }
}

/// Fondo de pantalla principal: un velo suave de [color] arriba que se
/// funde con el fondo. Da calidez sin competir con el contenido.
class FondoMatix extends StatelessWidget {
  const FondoMatix({super.key, required this.child, this.color});
  final Widget child;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = color ?? MatixColors.purple;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: const [0, 0.32],
          colors: [
            c.withValues(alpha: MatixColors.esOscuro ? 0.14 : 0.10),
            MatixColors.bg,
          ],
        ),
      ),
      child: child,
    );
  }
}
