import 'package:flutter/material.dart';

/// Los gestos del personaje Matix (esfera violeta con ojos cian). Cada uno
/// es un PNG con fondo transparente en `assets/mascota/`.
///
/// Dónde va cada uno (rediseño, 11-dic-2026):
/// - normal: botón central de la barra y tips.
/// - feliz: saludo de Hoy.
/// - piensa: hoja de anotar.
/// - celebra: cuando completas todo lo de hoy.
/// - duerme: cierre del día de noche.
enum GestoMatix {
  normal,
  feliz,
  piensa,
  celebra,
  duerme;

  String get asset => 'assets/mascota/$name.png';
}

class MatixPersonaje extends StatelessWidget {
  const MatixPersonaje({
    super.key,
    this.gesto = GestoMatix.normal,
    this.size = 48,
    this.semanticLabel,
  });

  final GestoMatix gesto;
  final double size;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      gesto.asset,
      width: size,
      height: size,
      fit: BoxFit.contain,
      semanticLabel: semanticLabel,
      excludeFromSemantics: semanticLabel == null,
      // En tests o si el asset faltara, un círculo violeta en su lugar:
      // nunca rompe la pantalla.
      errorBuilder: (_, _, _) => Container(
        width: size,
        height: size,
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          color: Color(0xFF6B4FD8),
        ),
      ),
    );
  }
}
