import 'package:flutter/material.dart';

/// Una paleta completa de Matix (clara u oscura).
///
/// Los acentos de la clara son más oscuros que los de la oscura para pasar
/// WCAG AA (contraste >= 4.5:1) como texto sobre blanco y sobre `bg`.
class MatixPaleta {
  const MatixPaleta({
    required this.brightness,
    required this.bg,
    required this.card,
    required this.cardHi,
    required this.text,
    required this.muted,
    required this.hairline,
    required this.tinte,
    required this.shadowSoft,
    required this.shadowMedium,
    required this.shadowStrong,
    required this.accent,
    required this.green,
    required this.red,
    required this.amber,
    required this.purple,
    required this.pink,
    required this.teal,
  });

  final Brightness brightness;
  final Color bg;
  final Color card;
  final Color cardHi;
  final Color text;
  final Color muted;
  final Color hairline;

  /// Color base para velos y superficies sutiles (`tinte.withValues(alpha:
  /// 0.04)`): blanco en oscuro, tinta en claro. Reemplaza al
  /// `Colors.white.withValues(...)` que desaparecía sobre fondo blanco.
  final Color tinte;
  final Color shadowSoft;
  final Color shadowMedium;
  final Color shadowStrong;
  final Color accent;
  final Color green;
  final Color red;
  final Color amber;
  final Color purple;
  final Color pink;
  final Color teal;
}

/// Paleta de Matix, según el modo activo (Claro / Oscuro / Sistema).
///
/// Los widgets leen `MatixColors.text`, `MatixColors.card`, etc. y reciben el
/// color del modo activo. El modo lo fija `MatixApp` con [usar] antes de
/// construir el árbol, y la app se reconstruye entera al cambiarlo.
/// Por eso estos colores NO son `const`.
class MatixColors {
  const MatixColors._();

  static const MatixPaleta oscura = MatixPaleta(
    brightness: Brightness.dark,
    bg: Color(0xFF0B0F1A),
    card: Color(0xFF161B2E),
    cardHi: Color(0xFF1B2138),
    text: Color(0xFFE8ECF4),
    muted: Color(0xFF8A93A8),
    hairline: Color(0x0FFFFFFF), // rgba(255,255,255,0.06)
    tinte: Color(0xFFFFFFFF),
    shadowSoft: Color(0x55000000),
    shadowMedium: Color(0x66000000),
    shadowStrong: Color(0x73000000),
    accent: Color(0xFF2D7FF9),
    green: Color(0xFF21D07A),
    red: Color(0xFFFF4D5E),
    amber: Color(0xFFE0A33A),
    purple: Color(0xFF9B7BFF),
    pink: Color(0xFFF06EA9),
    teal: Color(0xFF3CCFCF),
  );

  /// Modo blanco. Contraste medido sobre blanco: text 17:1, muted 5.9:1,
  /// accent 5.3:1, green 5.4:1, red 5.0:1, amber 5.4:1, purple 5.6:1,
  /// pink 5.2:1, teal 5.5:1.
  static const MatixPaleta clara = MatixPaleta(
    brightness: Brightness.light,
    bg: Color(0xFFF5F7FB),
    card: Color(0xFFFFFFFF),
    cardHi: Color(0xFFEAF0FA),
    text: Color(0xFF0F172A),
    muted: Color(0xFF5B6478),
    hairline: Color(0x1F0F172A), // tinta al 12%: borde visible sobre blanco
    tinte: Color(0xFF0F172A),
    shadowSoft: Color(0x1F0F172A),
    shadowMedium: Color(0x290F172A),
    shadowStrong: Color(0x330F172A),
    accent: Color(0xFF1A66DB),
    green: Color(0xFF0B7A43),
    red: Color(0xFFD42A3C),
    amber: Color(0xFF9A5B00),
    purple: Color(0xFF6B4FD8),
    pink: Color(0xFFC2337A),
    teal: Color(0xFF0B7474),
  );

  static MatixPaleta _p = clara;

  /// Paleta activa.
  static MatixPaleta get paleta => _p;
  static bool get esOscuro => _p.brightness == Brightness.dark;

  /// Fija el modo activo. Lo llama la raíz de la app (y los tests).
  static void usar(Brightness b) => _p = b == Brightness.dark ? oscura : clara;

  // Superficies
  static Color get bg => _p.bg;
  static Color get card => _p.card;
  static Color get cardHi => _p.cardHi;

  // Texto
  static Color get text => _p.text;
  static Color get muted => _p.muted;

  // Divisores sutiles y velos
  static Color get hairline => _p.hairline;
  static Color get tinte => _p.tinte;

  // Sombras translúcidas (overlays / burbujas flotantes)
  static Color get shadowSoft => _p.shadowSoft;
  static Color get shadowMedium => _p.shadowMedium;
  static Color get shadowStrong => _p.shadowStrong;

  // Acentos semánticos
  static Color get accent => _p.accent;
  static Color get green => _p.green;
  static Color get red => _p.red;
  static Color get amber => _p.amber;
  static Color get purple => _p.purple;
  static Color get pink => _p.pink;
  static Color get teal => _p.teal;

  /// Un color GUARDADO (curso, proyecto, categoría) listo para usarse como
  /// texto o ícono: en modo claro lo oscurece hasta llegar a contraste AA
  /// (4.5:1) sobre blanco. En oscuro lo deja igual.
  static Color legible(Color c) {
    if (esOscuro) return c;
    var x = c;
    for (var i = 0; i < 12 && _contrasteSobreBlanco(x) < 4.5; i++) {
      x = Color.lerp(x, const Color(0xFF000000), 0.1)!;
    }
    return x;
  }

  /// Morado fijo (el del modo claro) para tarjetas llenas con texto blanco:
  /// el morado del modo oscuro es claro y el blanco encima no se lee.
  static const Color moradoFuerte = Color(0xFF6B4FD8);

  /// Texto legible SOBRE un fondo lleno de color: blanco si el fondo es
  /// oscuro, casi negro si es claro (lo que dé más contraste).
  static Color tintaSobre(Color fondo) {
    final l = fondo.computeLuminance();
    final conBlanco = 1.05 / (l + 0.05);
    final conOscuro = (l + 0.05) / 0.0555;
    return conBlanco >= conOscuro ? const Color(0xFFFFFFFF) : const Color(0xFF0E1222);
  }

  static double _contrasteSobreBlanco(Color c) =>
      1.05 / (c.computeLuminance() + 0.05);

  /// Colores para asignar a un curso / categoría. Se GUARDAN en la base, así
  /// que son fijos (no cambian con el modo) y siguen siendo `const`.
  static const List<Color> courseSwatches = [
    Color(0xFF2D7FF9),
    Color(0xFF21D07A),
    Color(0xFFFF4D5E),
    Color(0xFFE0A33A),
    Color(0xFF9B7BFF),
    Color(0xFFF06EA9),
    Color(0xFF3CCFCF),
  ];
}
