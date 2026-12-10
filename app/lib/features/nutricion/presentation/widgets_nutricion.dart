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
        ClipRRect(
          borderRadius: BorderRadius.circular(99),
          child: LinearProgressIndicator(
            value: frac,
            minHeight: grande ? 10 : 6,
            backgroundColor: MatixColors.tinte.withValues(alpha: 0.07),
            color: color,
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
