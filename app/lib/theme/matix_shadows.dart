import 'package:flutter/material.dart';

import 'matix_colors.dart';

/// Sombras de Matix. En modo claro son más suaves (tinta en vez de negro),
/// para que no ensucien el fondo blanco.
class MatixShadows {
  const MatixShadows._();

  static bool get _o => MatixColors.esOscuro;

  /// Sombra neutra para tarjetas elevadas.
  static List<BoxShadow> get card => [
        BoxShadow(
          color: _o ? const Color(0x4D000000) : const Color(0x140F172A),
          blurRadius: 6,
          offset: const Offset(0, 2),
        ),
      ];

  /// Sombra para botones principales (azul).
  static List<BoxShadow> get button => [
        BoxShadow(
          color: MatixColors.accent.withValues(alpha: _o ? 0.30 : 0.22),
          blurRadius: 12,
          offset: const Offset(0, 4),
        ),
      ];

  /// Sombra reforzada para CTA primaria.
  static List<BoxShadow> get buttonStrong => [
        BoxShadow(
          color: MatixColors.accent.withValues(alpha: _o ? 0.35 : 0.26),
          blurRadius: 16,
          offset: const Offset(0, 6),
        ),
      ];

  /// Sombra del FAB principal, con halo de glow alrededor.
  static List<BoxShadow> get fab => [
        BoxShadow(
          color: MatixColors.accent.withValues(alpha: _o ? 0.45 : 0.32),
          blurRadius: 28,
          offset: const Offset(0, 12),
        ),
        BoxShadow(
          color: MatixColors.accent.withValues(alpha: 0.10), // halo
          blurRadius: 0,
          spreadRadius: 6,
        ),
      ];

  /// Sombra ascendente para bottom sheets y diálogos modales.
  static List<BoxShadow> get sheet => [
        BoxShadow(
          color: _o ? const Color(0x80000000) : const Color(0x260F172A),
          blurRadius: 60,
          offset: const Offset(0, -20),
        ),
      ];

  /// Sombra verde para CTA de "completar".
  static List<BoxShadow> get success => [
        BoxShadow(
          color: MatixColors.green.withValues(alpha: _o ? 0.30 : 0.22),
          blurRadius: 24,
          offset: const Offset(0, 10),
        ),
      ];
}
