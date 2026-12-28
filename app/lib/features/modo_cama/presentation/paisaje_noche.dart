import 'dart:math' as math;

import 'package:flutter/material.dart';

/// El cielo detrás de Matix: estrellas, una luna que cruza la pantalla a lo
/// largo de la noche y, si suena algo, lo que suena (lluvia, olas o
/// luciérnagas). Todo muy tenue: acompaña, no alumbra ni tapa las letras.
class PaisajeNoche extends StatefulWidget {
  const PaisajeNoche({
    super.key,
    required this.avance,
    this.sonido,
    this.quieto = false,
  });

  /// Cuánto va de la noche, de 0 a 1 (null = sin luna, es de día).
  final double? avance;

  /// La clave del ambiente que suena.
  final String? sonido;

  /// Pantalla atenuada o dormida: no se mueve (cero repintados).
  final bool quieto;

  @override
  State<PaisajeNoche> createState() => _PaisajeNocheState();
}

class _PaisajeNocheState extends State<PaisajeNoche>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 24),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _animar();
  }

  @override
  void didUpdateWidget(PaisajeNoche old) {
    super.didUpdateWidget(old);
    if (old.quieto != widget.quieto) _animar();
  }

  void _animar() {
    if (widget.quieto ||
        (MediaQuery.maybeDisableAnimationsOf(context) ?? false)) {
      _c.stop();
    } else {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: RepaintBoundary(
      child: CustomPaint(
        size: Size.infinite,
        painter: _Cielo(_c, widget.avance, widget.sonido),
      ),
    ),
  );
}

/// Un número fijo entre 0 y 1 para la pieza [i]: siempre el mismo cielo.
double _fijo(int i, int sal) {
  final x = math.sin(i * 127.1 + sal * 311.7) * 43758.5453;
  return x - x.floorToDouble();
}

class _Cielo extends CustomPainter {
  _Cielo(this.t, this.avance, this.sonido) : super(repaint: t);

  final Animation<double> t;
  final double? avance;
  final String? sonido;

  static const _calido = Color(0xFFFFD9A8);
  static const _agua = Color(0xFF8FB4D9);

  @override
  void paint(Canvas canvas, Size s) {
    final v = t.value;
    _estrellas(canvas, s, v);
    if (avance != null) _luna(canvas, s, avance!.clamp(0.0, 1.0));
    switch (sonido) {
      case 'lluvia':
        _lluvia(canvas, s, v);
      case 'mar':
        _mar(canvas, s, v);
      case 'noche':
        _luciernagas(canvas, s, v);
    }
  }

  void _estrellas(Canvas canvas, Size s, double v) {
    final p = Paint();
    for (var i = 0; i < 42; i++) {
      // Vueltas enteras por ciclo: al repetir no se nota el salto.
      final titila =
          0.5 + 0.5 * math.sin(2 * math.pi * (v * (1 + i % 3) + _fijo(i, 3)));
      p.color = _calido.withValues(alpha: 0.06 + 0.2 * titila);
      canvas.drawCircle(
        Offset(_fijo(i, 1) * s.width, _fijo(i, 2) * s.height),
        0.7 + _fijo(i, 4),
        p,
      );
    }
  }

  /// Sale por la izquierda y se va por la derecha, en arco, arriba de la hora.
  void _luna(Canvas canvas, Size s, double a) {
    final r = s.shortestSide * 0.022;
    final c = Offset(
      s.width * (0.08 + 0.74 * a),
      math.max(r + 13, s.height * (0.05 - 0.02 * math.sin(math.pi * a))),
    );
    canvas.drawCircle(
      c,
      r * 2.4,
      Paint()
        ..shader = RadialGradient(
          colors: [
            _calido.withValues(alpha: 0.16),
            _calido.withValues(alpha: 0),
          ],
        ).createShader(Rect.fromCircle(center: c, radius: r * 2.4)),
    );
    final luna = Path.combine(
      PathOperation.difference,
      Path()..addOval(Rect.fromCircle(center: c, radius: r)),
      Path()..addOval(
        Rect.fromCircle(
          center: c + Offset(r * 0.5, -r * 0.2),
          radius: r * 0.85,
        ),
      ),
    );
    canvas.drawPath(luna, Paint()..color = _calido.withValues(alpha: 0.6));
  }

  void _lluvia(Canvas canvas, Size s, double v) {
    final p = Paint()
      ..strokeWidth = 1
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 46; i++) {
      final y = (v * (14 + i % 5) + _fijo(i, 6)) % 1.0;
      final x = _fijo(i, 5) * s.width;
      final largo = 10 + 12 * _fijo(i, 7);
      p.color = _agua.withValues(alpha: 0.12 + 0.14 * _fijo(i, 8));
      final o = Offset(x, y * (s.height + largo) - largo);
      canvas.drawLine(o, o + Offset(-largo * 0.12, largo), p);
    }
  }

  void _mar(Canvas canvas, Size s, double v) {
    for (var o = 0; o < 3; o++) {
      final sube = math.sin(2 * math.pi * (v * 3 + o * 0.22));
      final base = s.height * (0.9 + 0.035 * o) - sube * s.height * 0.012;
      final alto = s.height * 0.012;
      final path = Path()..moveTo(0, s.height);
      for (var x = 0.0; x <= s.width + 8; x += 8) {
        path.lineTo(
          x,
          base +
              alto *
                  math.sin(
                    2 * math.pi * (x / s.width * (1.5 + o * 0.5) + v * (2 + o)),
                  ),
        );
      }
      path
        ..lineTo(s.width, s.height)
        ..close();
      canvas.drawPath(path, Paint()..color = _agua.withValues(alpha: 0.09));
    }
  }

  void _luciernagas(Canvas canvas, Size s, double v) {
    for (var i = 0; i < 11; i++) {
      final f = 2 * math.pi * (v * (1 + i % 2) + _fijo(i, 11));
      final c = Offset(
        s.width * _fijo(i, 9) + math.sin(f) * 22,
        s.height * (0.35 + 0.62 * _fijo(i, 10)) + math.cos(f * 2) * 12,
      );
      final luz = math.max(0.0, math.sin(f * 3));
      canvas.drawCircle(
        c,
        5,
        Paint()..color = const Color(0xFFE6F08A).withValues(alpha: 0.1 * luz),
      );
      canvas.drawCircle(
        c,
        1.6,
        Paint()..color = const Color(0xFFE6F08A).withValues(alpha: 0.65 * luz),
      );
    }
  }

  @override
  bool shouldRepaint(_Cielo old) =>
      old.avance != avance || old.sonido != sonido;
}
