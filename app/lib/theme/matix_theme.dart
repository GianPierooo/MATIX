import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/movimiento.dart';
import 'matix_colors.dart';
import 'matix_radii.dart';
import 'matix_semantic_colors.dart';
import 'matix_typography.dart';

/// `ThemeData` de Matix para un modo (claro u oscuro).
///
/// Lee la paleta activa de [MatixColors], así que antes hay que llamar
/// `MatixColors.usar(brightness)` (lo hace `MatixApp`). Por defecto, claro.
ThemeData buildMatixTheme([Brightness? brightness]) {
  if (brightness != null) MatixColors.usar(brightness);
  final oscuro = MatixColors.esOscuro;
  final base = oscuro ? const ColorScheme.dark() : const ColorScheme.light();
  final colorScheme = base.copyWith(
    surface: MatixColors.bg,
    surfaceContainerLowest: MatixColors.card,
    surfaceContainerLow: MatixColors.card,
    surfaceContainer: MatixColors.card,
    surfaceContainerHigh: MatixColors.cardHi,
    surfaceContainerHighest: MatixColors.cardHi,
    onSurface: MatixColors.text,
    onSurfaceVariant: MatixColors.muted,
    outline: MatixColors.muted,
    outlineVariant: MatixColors.hairline,
    primary: MatixColors.accent,
    onPrimary: Colors.white,
    secondary: MatixColors.purple,
    onSecondary: Colors.white,
    error: MatixColors.red,
    onError: Colors.white,
    surfaceTint: Colors.transparent,
  );

  return ThemeData(
    useMaterial3: true,
    brightness: oscuro ? Brightness.dark : Brightness.light,
    colorScheme: colorScheme,
    scaffoldBackgroundColor: MatixColors.bg,
    canvasColor: MatixColors.bg,
    dividerColor: MatixColors.hairline,
    textTheme: buildMatixTextTheme(),
    appBarTheme: AppBarTheme(
      backgroundColor: MatixColors.bg,
      foregroundColor: MatixColors.text,
      elevation: 0,
      scrolledUnderElevation: 0,
      systemOverlayStyle: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: oscuro ? Brightness.light : Brightness.dark,
        statusBarBrightness: oscuro ? Brightness.dark : Brightness.light,
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: MatixColors.bg,
      indicatorColor: MatixColors.cardHi,
      labelTextStyle: WidgetStatePropertyAll(MatixText.micro),
      iconTheme: WidgetStatePropertyAll(IconThemeData(color: MatixColors.text)),
      surfaceTintColor: Colors.transparent,
    ),
    cardTheme: CardThemeData(
      color: MatixColors.card,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: const RoundedRectangleBorder(borderRadius: MatixRadii.brMd),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: MatixColors.card,
      surfaceTintColor: Colors.transparent,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: MatixColors.card,
      modalBackgroundColor: MatixColors.card,
      surfaceTintColor: Colors.transparent,
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: MatixColors.card,
      surfaceTintColor: Colors.transparent,
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: coloresAviso(oscuro).fondo,
      contentTextStyle: MatixText.body.copyWith(
        color: coloresAviso(oscuro).letra,
      ),
      actionTextColor: coloresAviso(oscuro).accion,
    ),
    // Transición suave y corta entre pantallas (respeta "reducir
    // movimiento" del sistema).
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: TransicionMatix(),
        // iPhone conserva su transición para no perder el gesto de volver.
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
      },
    ),
    extensions: [
      oscuro ? MatixSemanticColors.dark : MatixSemanticColors.light,
    ],
  );
}

/// Colores de los avisos (SnackBar): oscuro con letra blanca en modo claro,
/// claro con letra clara en modo oscuro. Todo aviso usa estos (no fuerza
/// fondo propio), así siempre se lee.
({Color fondo, Color letra, Color accion}) coloresAviso(bool oscuro) => (
  fondo: oscuro ? MatixColors.cardHi : MatixColors.text,
  letra: oscuro ? MatixColors.text : Colors.white,
  accion: oscuro ? MatixColors.accent : const Color(0xFF8AB4FF),
);
