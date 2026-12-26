/// Piezas animadas reutilizables de Matix (sistema de movimiento): anillo y
/// barra que se llenan, número que cuenta, pulso suave, rebote al cambiar y
/// la celebración con la mascota. Todas respetan "reducir movimiento": sin
/// animaciones se pintan directo en su valor final.
///
/// Las usan Hoy, Finanzas, Nutrición, Metas y quien necesite progreso.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/movimiento.dart';
import '../core/sonido/sonido_matix.dart' show EfectoMatix;
import '../theme/matix_colors.dart';
import 'matix_animado.dart';

/// Desde dónde arranca la primera vez: 0, para que al pasar de cargando a
/// datos se llene y cuente (TweenAnimationBuilder solo usa `begin` en el
/// primer build; después anima desde el valor actual). Con "reducir
/// movimiento" se pinta directo en su valor.
double _desde(BuildContext context, double meta) =>
    menosMovimiento(context) ? meta : 0;

// ─── Anillo ────────────────────────────────────────────────────────────────

/// Anillo de progreso que se llena de su valor anterior al nuevo.
/// [valor] va de 0 a 1 (se recorta). Si pasa de 1 y [desborde] es true,
/// dibuja una segunda vuelta más clara (p. ej. calorías de más).
class AnilloAnimado extends StatelessWidget {
  const AnilloAnimado({
    super.key,
    required this.valor,
    this.color,
    this.fondo,
    this.size = 96,
    this.grosor = 10,
    this.child,
    this.desborde = false,
  });

  final double valor;
  final Color? color;
  final Color? fondo;
  final double size;
  final double grosor;
  final Widget? child;
  final bool desborde;

  @override
  Widget build(BuildContext context) {
    final c = color ?? MatixColors.accent;
    final f = fondo ?? c.withValues(alpha: 0.14);
    final meta = valor.isNaN ? 0.0 : valor.clamp(0.0, desborde ? 2.0 : 1.0);
    return SizedBox(
      width: size,
      height: size,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: _desde(context, meta), end: meta),
        duration: duracionMov(context, MovMatix.larga),
        curve: MovMatix.curva,
        builder: (context, v, hijo) => CustomPaint(
          painter: _PintorAnillo(valor: v, color: c, fondo: f, grosor: grosor),
          child: hijo,
        ),
        child: child == null ? null : Center(child: child),
      ),
    );
  }
}

class _PintorAnillo extends CustomPainter {
  _PintorAnillo({
    required this.valor,
    required this.color,
    required this.fondo,
    required this.grosor,
  });

  final double valor;
  final Color color;
  final Color fondo;
  final double grosor;

  @override
  void paint(Canvas canvas, Size size) {
    final r = (math.min(size.width, size.height) - grosor) / 2;
    final centro = size.center(Offset.zero);
    final rect = Rect.fromCircle(center: centro, radius: r);
    final base = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = grosor
      ..color = fondo;
    canvas.drawCircle(centro, r, base);
    if (valor <= 0) return;
    final trazo = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = grosor
      ..strokeCap = StrokeCap.round
      ..shader = SweepGradient(
        startAngle: -math.pi / 2,
        endAngle: 3 * math.pi / 2,
        colors: [color.withValues(alpha: 0.75), color],
        transform: const GradientRotation(-math.pi / 2),
      ).createShader(rect);
    final primera = valor.clamp(0.0, 1.0);
    canvas.drawArc(rect, -math.pi / 2, 2 * math.pi * primera, false, trazo);
    if (valor > 1) {
      final extra = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = grosor * 0.55
        ..strokeCap = StrokeCap.round
        ..color = Color.lerp(color, const Color(0xFFFFFFFF), 0.35)!;
      canvas.drawArc(
        rect,
        -math.pi / 2,
        2 * math.pi * (valor - 1).clamp(0.0, 1.0),
        false,
        extra,
      );
    }
  }

  @override
  bool shouldRepaint(_PintorAnillo old) =>
      old.valor != valor ||
      old.color != color ||
      old.fondo != fondo ||
      old.grosor != grosor;
}

// ─── Barra ─────────────────────────────────────────────────────────────────

/// Barra horizontal que se llena animada. [valor] de 0 a 1. Si [alerta] es
/// true (p. ej. pasaste el tope), se pinta con [colorAlerta].
class BarraAnimada extends StatelessWidget {
  const BarraAnimada({
    super.key,
    required this.valor,
    this.color,
    this.fondo,
    this.alto = 8,
    this.alerta = false,
    this.colorAlerta,
  });

  final double valor;
  final Color? color;
  final Color? fondo;
  final double alto;
  final bool alerta;
  final Color? colorAlerta;

  @override
  Widget build(BuildContext context) {
    final c = alerta
        ? (colorAlerta ?? MatixColors.red)
        : (color ?? MatixColors.accent);
    final meta = valor.isNaN ? 0.0 : valor.clamp(0.0, 1.0);
    final radio = BorderRadius.circular(alto);
    return ClipRRect(
      borderRadius: radio,
      child: Container(
        height: alto,
        color: fondo ?? c.withValues(alpha: 0.14),
        alignment: Alignment.centerLeft,
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: _desde(context, meta), end: meta),
          duration: duracionMov(context, MovMatix.larga),
          curve: MovMatix.curva,
          builder: (context, v, _) => FractionallySizedBox(
            widthFactor: v,
            heightFactor: 1,
            child: AnimatedContainer(
              duration: duracionMov(context, MovMatix.corta),
              decoration: BoxDecoration(
                borderRadius: radio,
                gradient: LinearGradient(colors: [c.withValues(alpha: 0.8), c]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ─── Contador ──────────────────────────────────────────────────────────────

/// Número que cuenta de su valor anterior al nuevo. [formato] convierte el
/// número a texto (p. ej. `montoSoles`, `'${v.round()} kcal'`).
class ContadorAnimado extends StatelessWidget {
  const ContadorAnimado({
    super.key,
    required this.valor,
    this.formato,
    this.style,
    this.textAlign,
  });

  final num valor;
  final String Function(num v)? formato;
  final TextStyle? style;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) {
    final f = formato ?? (num v) => v.round().toString();
    return TweenAnimationBuilder<double>(
      tween: Tween(
        begin: _desde(context, valor.toDouble()),
        end: valor.toDouble(),
      ),
      duration: duracionMov(context, MovMatix.larga),
      curve: MovMatix.curva,
      builder: (context, v, _) => Text(
        f(v),
        style: style,
        textAlign: textAlign,
        // El lector de pantalla lee el valor final, no cada paso.
        semanticsLabel: f(valor),
      ),
    );
  }
}

// ─── Pulso ─────────────────────────────────────────────────────────────────

/// Respira suave (escala 1 → 1+[amplitud]) en bucle. Para el botón Matix o
/// algo que invita a tocarse. Quieto con "reducir movimiento" o si
/// [activo] es false.
class Pulso extends StatefulWidget {
  const Pulso({
    super.key,
    required this.child,
    this.amplitud = 0.04,
    this.periodo = const Duration(milliseconds: 2400),
    this.activo = true,
  });

  final Widget child;
  final double amplitud;
  final Duration periodo;
  final bool activo;

  @override
  State<Pulso> createState() => _PulsoState();
}

class _PulsoState extends State<Pulso> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: widget.periodo,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sincronizar();
  }

  @override
  void didUpdateWidget(Pulso old) {
    super.didUpdateWidget(old);
    _sincronizar();
  }

  void _sincronizar() {
    final mover = widget.activo && !menosMovimiento(context);
    if (mover && !_c.isAnimating) {
      _c.repeat(reverse: true);
    } else if (!mover && _c.isAnimating) {
      _c.stop();
      _c.value = 0;
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ScaleTransition(
      scale: Tween<double>(
        begin: 1,
        end: 1 + widget.amplitud,
      ).animate(CurvedAnimation(parent: _c, curve: Curves.easeInOut)),
      child: widget.child,
    );
  }
}

// ─── Rebote ────────────────────────────────────────────────────────────────

/// Da un saltito (escala con resorte) cada vez que cambia [clave]. Para un
/// número que sube, un ícono que se marca, un logro.
class Rebote extends StatefulWidget {
  const Rebote({super.key, required this.clave, required this.child});
  final Object? clave;
  final Widget child;

  @override
  State<Rebote> createState() => _ReboteState();
}

class _ReboteState extends State<Rebote> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: MovMatix.media,
    value: 1,
  );

  @override
  void didUpdateWidget(Rebote old) {
    super.didUpdateWidget(old);
    if (old.clave != widget.clave && !menosMovimiento(context)) {
      _c.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ScaleTransition(
      scale: TweenSequence<double>([
        TweenSequenceItem(
          tween: Tween<double>(begin: 1, end: 1.18),
          weight: 40,
        ),
        TweenSequenceItem(
          tween: Tween<double>(
            begin: 1.18,
            end: 1,
          ).chain(CurveTween(curve: MovMatix.resorte)),
          weight: 60,
        ),
      ]).animate(_c),
      child: widget.child,
    );
  }
}

// ─── Celebración ───────────────────────────────────────────────────────────

/// Fiesta corta encima de todo: confeti de la paleta, la mascota celebrando
/// y [texto]. Se va sola en ~1,6 s y no bloquea toques. Con "reducir
/// movimiento" solo aparece la mascota con el texto, sin confeti.
///
/// Úsala al cumplir algo grande (todo lo de hoy, una meta, un ahorro), no en
/// cada acción: si se repite, pierde gracia.
void celebrar(BuildContext context, {String? texto}) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  Tacto.exito(EfectoMatix.meta);
  late final OverlayEntry entrada;
  entrada = OverlayEntry(
    builder: (_) => _Celebracion(
      texto: texto,
      quieto: menosMovimiento(context),
      alTerminar: () {
        if (entrada.mounted) entrada.remove();
      },
    ),
  );
  overlay.insert(entrada);
}

class _Celebracion extends StatefulWidget {
  const _Celebracion({
    required this.texto,
    required this.quieto,
    required this.alTerminar,
  });

  final String? texto;
  final bool quieto;
  final VoidCallback alTerminar;

  @override
  State<_Celebracion> createState() => _CelebracionState();
}

class _CelebracionState extends State<_Celebracion>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: MovMatix.celebrar,
  );
  late final List<_Papelito> _papelitos = _crearPapelitos();

  @override
  void initState() {
    super.initState();
    _c.forward().whenComplete(widget.alTerminar);
  }

  List<_Papelito> _crearPapelitos() {
    final r = math.Random();
    final colores = [
      MatixColors.purple,
      MatixColors.accent,
      MatixColors.green,
      MatixColors.amber,
      MatixColors.pink,
      MatixColors.teal,
    ];
    return List.generate(
      42,
      (i) => _Papelito(
        angulo: -math.pi / 2 + (r.nextDouble() - 0.5) * math.pi * 0.9,
        velocidad: 0.55 + r.nextDouble() * 0.6,
        giro: (r.nextDouble() - 0.5) * 12,
        color: colores[i % colores.length],
        ancho: 5 + r.nextDouble() * 5,
      ),
    );
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final t = _c.value;
          // Entra rápido, se queda, se apaga al final.
          final opacidad = t < 0.12
              ? t / 0.12
              : (t > 0.8 ? (1 - t) / 0.2 : 1.0);
          final escala = widget.quieto
              ? 1.0
              : MovMatix.resorte.transform((t / 0.25).clamp(0.0, 1.0));
          return Stack(
            children: [
              if (!widget.quieto)
                Positioned.fill(
                  child: CustomPaint(
                    painter: _PintorConfeti(t: t, papelitos: _papelitos),
                  ),
                ),
              Align(
                alignment: const Alignment(0, -0.1),
                child: Opacity(
                  opacity: opacidad.clamp(0.0, 1.0),
                  child: Transform.scale(
                    scale: escala,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const MatixAnimado(
                          estado: EstadoMatix.celebra,
                          size: 120,
                        ),
                        if (widget.texto != null) ...[
                          const SizedBox(height: 12),
                          Material(
                            color: MatixColors.card,
                            elevation: 6,
                            shadowColor: MatixColors.shadowMedium,
                            borderRadius: BorderRadius.circular(16),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 18,
                                vertical: 12,
                              ),
                              child: Text(
                                widget.texto!,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                  color: MatixColors.text,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Papelito {
  const _Papelito({
    required this.angulo,
    required this.velocidad,
    required this.giro,
    required this.color,
    required this.ancho,
  });

  final double angulo;
  final double velocidad;
  final double giro;
  final Color color;
  final double ancho;
}

class _PintorConfeti extends CustomPainter {
  _PintorConfeti({required this.t, required this.papelitos});

  final double t;
  final List<_Papelito> papelitos;

  @override
  void paint(Canvas canvas, Size size) {
    final origen = Offset(size.width / 2, size.height * 0.42);
    final alcance = size.height * 0.55;
    final pinta = Paint();
    for (final p in papelitos) {
      final d = alcance * p.velocidad * t;
      final gravedad = size.height * 0.5 * t * t;
      final pos =
          origen +
          Offset(math.cos(p.angulo) * d, math.sin(p.angulo) * d + gravedad);
      pinta.color = p.color.withValues(alpha: (1 - t).clamp(0.0, 1.0));
      canvas.save();
      canvas.translate(pos.dx, pos.dy);
      canvas.rotate(p.giro * t);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset.zero,
            width: p.ancho,
            height: p.ancho * 0.5,
          ),
          const Radius.circular(1.5),
        ),
        pinta,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_PintorConfeti old) => old.t != t;
}
