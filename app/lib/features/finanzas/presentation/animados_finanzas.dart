import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../theme/matix_colors.dart';
import 'formato_finanzas.dart';

/// Monto que sube contando desde donde estaba hasta [monto] cuando cambia.
class MontoAnimado extends StatelessWidget {
  const MontoAnimado(this.monto, {super.key, this.style});
  final double monto;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(end: monto),
      duration: const Duration(milliseconds: 600),
      curve: Curves.easeOutCubic,
      builder: (_, v, _) => Text(montoSoles(v), style: style),
    );
  }
}

/// Anillo de progreso que se llena animado hasta [fraccion] (0..1), con
/// [centro] adentro (el porcentaje, un ícono).
class AnilloAnimado extends StatelessWidget {
  const AnilloAnimado({
    super.key,
    required this.fraccion,
    required this.color,
    this.size = 64,
    this.grosor = 7,
    this.centro,
  });

  final double fraccion;
  final Color color;
  final double size;
  final double grosor;
  final Widget? centro;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: fraccion.clamp(0, 1).toDouble()),
      duration: const Duration(milliseconds: 900),
      curve: Curves.easeOutCubic,
      builder: (_, f, child) => SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: _Anillo(f, color, MatixColors.hairline, grosor),
          child: Center(child: child),
        ),
      ),
      child: centro,
    );
  }
}

class _Anillo extends CustomPainter {
  _Anillo(this.f, this.color, this.fondo, this.grosor);
  final double f;
  final Color color;
  final Color fondo;
  final double grosor;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Rect.fromLTWH(
      grosor / 2,
      grosor / 2,
      size.width - grosor,
      size.height - grosor,
    );
    final base = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = grosor
      ..color = fondo;
    canvas.drawArc(r, 0, 2 * math.pi, false, base);
    if (f <= 0) return;
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = grosor
      ..strokeCap = StrokeCap.round
      ..color = color;
    canvas.drawArc(r, -math.pi / 2, 2 * math.pi * f, false, p);
  }

  @override
  bool shouldRepaint(_Anillo o) =>
      o.f != f || o.color != color || o.fondo != fondo || o.grosor != grosor;
}

/// Barra simple que se llena animada.
class BarraProgreso extends StatelessWidget {
  const BarraProgreso({super.key, required this.fraccion, required this.color});
  final double fraccion;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: fraccion.clamp(0, 1).toDouble()),
      duration: const Duration(milliseconds: 800),
      curve: Curves.easeOutCubic,
      builder: (_, f, _) => ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: LinearProgressIndicator(
          value: f,
          minHeight: 8,
          color: color,
          backgroundColor: MatixColors.hairline,
        ),
      ),
    );
  }
}
