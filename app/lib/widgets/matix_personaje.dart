import 'package:flutter/material.dart';

/// Los gestos del personaje Matix (esfera violeta con ojos cian). Cada uno
/// es un WebP de 384 px con fondo transparente en `assets/mascota/`, sacado
/// del personaje oficial (ver `docs/Mascota_Matix.md`). Para Matix animado,
/// `MatixAnimado` en `matix_animado.dart`.
///
/// Dónde va cada uno (rediseño, 11-dic-2026):
/// - normal: botón central de la barra y tips.
/// - feliz: saludo de Hoy.
/// - piensa: hoja de anotar.
/// - celebra: cuando completas todo lo de hoy.
/// - duerme: cierre del día de noche, Sueño.
/// - sorpresa: avisos que piden atención.
/// - visorVacio: estados de "no hay nada aquí".
enum GestoMatix {
  normal,
  feliz,
  piensa,
  celebra,
  duerme,
  sorpresa,
  visorVacio;

  String get asset => this == visorVacio
      ? 'assets/mascota/visor-vacio.webp'
      : 'assets/mascota/$name.webp';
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
