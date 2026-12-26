import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import 'matix_colors.dart';

/// Pesos de Inter que trae la app (assets/fuentes/Inter-*.ttf). Usar otro
/// peso deja el texto con la letra del sistema: la prueba
/// `test/theme/letra_inter_test.dart` lo impide.
final pesosInterEnApp = {
  FontWeight.w400: 'Regular',
  FontWeight.w500: 'Medium',
  FontWeight.w600: 'SemiBold',
  FontWeight.w700: 'Bold',
  FontWeight.w800: 'ExtraBold',
};

/// Llamar una vez al arrancar: Inter sale de los archivos de la app (nunca
/// se baja de internet: se ve igual desde la primera apertura y sin red) y
/// su licencia (SIL OFL 1.1) aparece en Licencias.
void prepararLetraMatix() {
  GoogleFonts.config.allowRuntimeFetching = false;
  LicenseRegistry.addLicense(() async* {
    final texto = await rootBundle.loadString('assets/fuentes/OFL.txt');
    yield LicenseEntryWithLineBreaks(const ['Inter'], texto);
  });
}

/// Tipografía de Matix.
///
/// Inter para toda la UI, dentro de la app (assets/fuentes/): ver
/// [prepararLetraMatix].
/// Estos `TextStyle` ya traen color por defecto; se pueden overrride
/// con `.copyWith(color: ...)`.
class MatixText {
  const MatixText._();

  static TextStyle _inter({
    required double size,
    required FontWeight weight,
    Color? color,
    double? height,
    double? letterSpacing,
  }) {
    return GoogleFonts.inter(
      fontSize: size,
      fontWeight: weight,
      color: color ?? MatixColors.text,
      height: height,
      letterSpacing: letterSpacing,
    );
  }

  // 26 — heros (Detalle Curso, Inicio)
  static TextStyle get display =>
      _inter(size: 26, weight: FontWeight.w700, height: 1.15);

  // 22 — títulos de pantalla
  static TextStyle get title =>
      _inter(size: 22, weight: FontWeight.w700, height: 1.2);

  // 18 — subtítulos de sección
  static TextStyle get subtitle =>
      _inter(size: 18, weight: FontWeight.w600, height: 1.25);

  // 15 — body con jerarquía
  static TextStyle get bodyLg =>
      _inter(size: 15, weight: FontWeight.w500, height: 1.4);

  // 14 — body por defecto
  static TextStyle get body =>
      _inter(size: 14, weight: FontWeight.w500, height: 1.4);

  // 12 — texto secundario, metadata
  static TextStyle get small => _inter(
    size: 12,
    weight: FontWeight.w500,
    color: MatixColors.muted,
    height: 1.35,
  );

  // 11 — micro: captions, contadores
  static TextStyle get micro => _inter(
    size: 11,
    weight: FontWeight.w600,
    color: MatixColors.muted,
    height: 1.3,
  );

  // 10 — caption muy pequeño
  static TextStyle get caption => _inter(
    size: 10,
    weight: FontWeight.w600,
    color: MatixColors.muted,
    height: 1.3,
  );
}

/// `TextTheme` para `ThemeData` — alimenta a widgets de Material que leen
/// del theme (AppBar, ListTile, etc.). Usa la misma fuente que `MatixText`.
TextTheme buildMatixTextTheme() {
  return TextTheme(
    displayMedium: MatixText.display,
    headlineSmall: MatixText.title,
    titleLarge: MatixText.title,
    titleMedium: MatixText.subtitle,
    bodyLarge: MatixText.bodyLg,
    bodyMedium: MatixText.body,
    bodySmall: MatixText.small,
    labelLarge: MatixText.body.copyWith(fontWeight: FontWeight.w600),
    labelMedium: MatixText.small,
    labelSmall: MatixText.micro,
  );
}
