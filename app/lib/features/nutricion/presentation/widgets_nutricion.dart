import '../../../core/movimiento.dart';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../theme/matix_colors.dart';
import '../domain/alimento.dart';
import '../domain/consejos.dart';
import '../domain/perfil.dart';

/// Piezas visuales compartidas de Nutrición.

String kcalTxt(double v) => '${v.round()} kcal';
String gTxt(double v) => '${v.round()} g';

/// Color de la barra de kcal con el rango ±10 %: verde dentro, ámbar fuera.
Color colorKcal(double consumidas, int meta) =>
    switch (estadoKcal(consumidas, meta)) {
      EstadoKcal.enRango => MatixColors.green,
      EstadoKcal.pasado => MatixColors.amber,
      EstadoKcal.faltaMucho => MatixColors.accent,
    };

/// Barra de progreso con etiqueta: "Proteína   86 / 126 g".
class BarraMeta extends StatelessWidget {
  const BarraMeta({
    super.key,
    required this.etiqueta,
    required this.valor,
    required this.meta,
    required this.unidad,
    required this.color,
    this.grande = false,
  });

  final String etiqueta;
  final double valor;
  final int meta;
  final String unidad;
  final Color color;
  final bool grande;

  @override
  Widget build(BuildContext context) {
    final frac = meta <= 0 ? 0.0 : (valor / meta).clamp(0.0, 1.0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(
              etiqueta,
              style: TextStyle(
                fontSize: grande ? 13 : 12,
                color: MatixColors.muted,
              ),
            ),
            const Spacer(),
            Text(
              '${valor.round()}',
              style: TextStyle(
                fontSize: grande ? 22 : 13,
                fontWeight: FontWeight.w800,
                color: MatixColors.text,
                letterSpacing: grande ? -0.5 : 0,
              ),
            ),
            Text(
              ' / $meta $unidad',
              style: TextStyle(
                fontSize: grande ? 13 : 12,
                color: MatixColors.muted,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        // Se llena animado desde donde estaba (desde 0 la primera vez).
        TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: frac),
          duration: duracionMov(context, duracionProgreso),
          curve: Curves.easeOutCubic,
          builder: (_, v, _) => ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: v,
              minHeight: grande ? 10 : 6,
              backgroundColor: MatixColors.tinte.withValues(alpha: 0.07),
              color: color,
            ),
          ),
        ),
      ],
    );
  }
}

const duracionProgreso = Duration(milliseconds: 700);

/// Anillo de kcal del día: se llena animado y en el centro dice lo que
/// llevas y lo que te falta (o cuánto te pasaste).
class AnilloKcal extends StatelessWidget {
  const AnilloKcal({
    super.key,
    required this.kcal,
    required this.meta,
    this.tamano = 132,
  });

  final double kcal;
  final int meta;
  final double tamano;

  @override
  Widget build(BuildContext context) {
    final frac = meta <= 0 ? 0.0 : (kcal / meta).clamp(0.0, 1.0);
    final color = colorKcal(kcal, meta);
    final falta = (meta - kcal).round();
    return SizedBox.square(
      dimension: tamano,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: frac),
        duration: duracionMov(context, duracionProgreso),
        curve: Curves.easeOutCubic,
        builder: (_, v, child) => CustomPaint(
          painter: _PintorAnillo(
            fraccion: v,
            color: color,
            fondo: MatixColors.tinte.withValues(alpha: 0.08),
          ),
          child: child,
        ),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // El número también cuenta hacia arriba.
              TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: kcal),
                duration: duracionMov(context, duracionProgreso),
                curve: Curves.easeOutCubic,
                builder: (_, v, _) => Text(
                  '${v.round()}',
                  style: TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.5,
                    color: MatixColors.text,
                  ),
                ),
              ),
              Text(
                'de $meta kcal',
                style: TextStyle(fontSize: 11, color: MatixColors.muted),
              ),
              const SizedBox(height: 2),
              Text(
                falta >= 0 ? 'faltan $falta' : 'pasaste ${-falta}',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Anillo chico de una meta del día (proteína, agua, verduras): se llena
/// animado y se pone verde al cumplirla.
class AnilloMeta extends StatelessWidget {
  const AnilloMeta({
    super.key,
    required this.etiqueta,
    required this.valor,
    required this.meta,
    required this.texto,
    required this.color,
    this.tamano = 58,
  });

  final String etiqueta;
  final double valor;
  final num meta;

  /// Lo del centro ("90 g", "6/9").
  final String texto;
  final Color color;
  final double tamano;

  @override
  Widget build(BuildContext context) {
    final frac = meta <= 0 ? 0.0 : (valor / meta).clamp(0.0, 1.0);
    final listo = meta > 0 && valor >= meta;
    final c = listo ? MatixColors.green : color;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox.square(
          dimension: tamano,
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: frac),
            duration: duracionMov(context, duracionProgreso),
            curve: Curves.easeOutCubic,
            builder: (_, v, child) => CustomPaint(
              painter: _PintorAnillo(
                fraccion: v,
                color: c,
                fondo: MatixColors.tinte.withValues(alpha: 0.08),
                grosor: 6,
              ),
              child: child,
            ),
            child: Center(
              child: listo
                  ? Icon(Icons.check, size: 22, color: MatixColors.green)
                  : Text(
                      texto,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: MatixColors.text,
                      ),
                    ),
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          etiqueta,
          style: TextStyle(fontSize: 11, color: MatixColors.muted),
        ),
      ],
    );
  }
}

class _PintorAnillo extends CustomPainter {
  _PintorAnillo({
    required this.fraccion,
    required this.color,
    required this.fondo,
    this.grosor = 12,
  });

  final double fraccion;
  final Color color;
  final Color fondo;
  final double grosor;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final arco = rect.deflate(grosor / 2);
    final base = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = grosor
      ..color = fondo;
    canvas.drawArc(arco, 0, 2 * math.pi, false, base);
    if (fraccion <= 0) return;
    final lleno = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = grosor
      ..strokeCap = StrokeCap.round
      ..color = color;
    canvas.drawArc(arco, -math.pi / 2, 2 * math.pi * fraccion, false, lleno);
  }

  @override
  bool shouldRepaint(_PintorAnillo old) =>
      old.fraccion != fraccion || old.color != color || old.fondo != fondo;
}

/// Agua como fila de vasos: los tomados se llenan animados. Toda la fila es
/// un botón que suma un vaso.
class VasosAgua extends StatelessWidget {
  const VasosAgua({super.key, required this.vasos, required this.meta});

  final int vasos;
  final int meta;

  @override
  Widget build(BuildContext context) {
    final total = math.max(meta, vasos).clamp(1, 16);
    return Wrap(
      spacing: 2,
      runSpacing: 2,
      children: [
        for (var i = 0; i < total; i++)
          AnimatedSwitcher(
            duration: duracionMov(context, const Duration(milliseconds: 300)),
            transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
            child: Icon(
              i < vasos ? Icons.water_drop : Icons.water_drop_outlined,
              key: ValueKey(i < vasos),
              size: 22,
              color: i < vasos
                  ? MatixColors.accent
                  : MatixColors.muted.withValues(alpha: 0.5),
            ),
          ),
      ],
    );
  }
}

/// Tarjeta base de la sección.
class TarjetaNutri extends StatelessWidget {
  const TarjetaNutri({super.key, required this.child, this.onTap});
  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: MatixColors.card,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(padding: const EdgeInsets.all(14), child: child),
      ),
    );
  }
}

/// Las etiquetas útiles de un alimento como pastillas: verde lo que suma,
/// ámbar lo que conviene limitar ("Plato" y "Bebida" no se muestran).
class PastillasEtiquetas extends StatelessWidget {
  const PastillasEtiquetas(this.etiquetas, {super.key});
  final List<String> etiquetas;

  @override
  Widget build(BuildContext context) {
    final visibles = [
      for (final e in etiquetas)
        if (etiquetasBuenas.contains(e) || etiquetasLimitar.contains(e)) e,
    ];
    if (visibles.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Wrap(
        spacing: 4,
        runSpacing: 4,
        children: [
          for (final e in visibles)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(
                color:
                    (etiquetasBuenas.contains(e)
                            ? MatixColors.green
                            : MatixColors.amber)
                        .withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                etiquetaLegible(e),
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: etiquetasBuenas.contains(e)
                      ? MatixColors.green
                      : MatixColors.amber,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// "1,2 L" (para el centro de un anillo chico).
String litros(int ml) =>
    '${(ml / 1000).toStringAsFixed(1).replaceAll('.', ',')} L';
