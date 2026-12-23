import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../theme/matix_colors.dart';
import 'errores_legibles.dart';

/// Cuánto dura un aviso sin botón.
const Duration duracionAviso = Duration(seconds: 4);

/// Cuánto dura un aviso con botón (Deshacer, Abrir, Reintentar): lo
/// bastante para leerlo y tocarlo, pero se va solo.
const Duration duracionAvisoConAccion = Duration(seconds: 6);

/// EL aviso de Matix. Todo SnackBar con botón de la app se arma aquí.
///
/// - `persist: false` SIEMPRE: en Flutter actual un SnackBar con `action`
///   vale `persist: true` y no se va nunca hasta tocarlo.
/// - Sin color de fondo propio salvo [fondo]: usa el del tema, que en modo
///   claro es oscuro con letra blanca y en modo oscuro al revés (antes se
///   forzaba `cardHi`, claro en modo claro, con letra blanca: ilegible).
SnackBar avisoMatix(
  String mensaje, {
  String? accion,
  VoidCallback? alTocar,
  Duration? duracion,
  Color? fondo,
}) {
  final conAccion = accion != null && alTocar != null;
  return SnackBar(
    content: Text(
      mensaje,
      style: fondo == null
          ? null
          : TextStyle(color: MatixColors.tintaSobre(fondo)),
    ),
    backgroundColor: fondo,
    behavior: SnackBarBehavior.floating,
    persist: false,
    duration:
        duracion ?? (conAccion ? duracionAvisoConAccion : duracionAviso),
    action: conAccion
        ? SnackBarAction(
            label: accion,
            textColor: fondo == null ? null : MatixColors.tintaSobre(fondo),
            onPressed: alTocar,
          )
        : null,
  );
}

/// Muestra [avisoMatix] reemplazando el aviso anterior (no se apilan).
void mostrarAviso(
  BuildContext context,
  String mensaje, {
  String? accion,
  VoidCallback? alTocar,
  Duration? duracion,
}) {
  mostrarAvisoEn(
    ScaffoldMessenger.of(context),
    mensaje,
    accion: accion,
    alTocar: alTocar,
    duracion: duracion,
  );
}

/// Igual que [mostrarAviso] con un messenger ya tomado (tras un await).
void mostrarAvisoEn(
  ScaffoldMessengerState messenger,
  String mensaje, {
  String? accion,
  VoidCallback? alTocar,
  Duration? duracion,
}) {
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      avisoMatix(mensaje, accion: accion, alTocar: alTocar, duracion: duracion),
    );
}

/// Lo que corre al tocar Deshacer. Recibe el contenedor de la APP, que vive
/// siempre: el Deshacer suele tocarse con la pantalla que lo mostró ya
/// cerrada (o tras cambiar de pestaña), y el `ref` de ese widget lanza
/// "Cannot use ref after the widget was disposed". Por eso aquí NUNCA se usa
/// el `ref` del widget: se refresca con [app] (`app.invalidate(...)`,
/// `invalidarHubEn(app)`, etc.).
typedef AlDeshacer = Future<void> Function(ProviderContainer app);

/// Aviso con "Deshacer" (el hub indulgente). Toma el messenger y el
/// contenedor de la app AHORA, mientras [context] sigue vivo, así el
/// Deshacer funciona aunque luego cambies de pantalla.
void mostrarSnackbarDeshacer(
  BuildContext context, {
  required String mensaje,
  required AlDeshacer onUndo,
  Duration duracion = duracionAvisoConAccion,
}) {
  mostrarDeshacerEn(
    ScaffoldMessenger.of(context),
    ProviderScope.containerOf(context, listen: false),
    mensaje: mensaje,
    onUndo: onUndo,
    duracion: duracion,
  );
}

/// Igual que [mostrarSnackbarDeshacer] con messenger y contenedor ya
/// tomados (para cuando el aviso sale tras un await).
void mostrarDeshacerEn(
  ScaffoldMessengerState messenger,
  ProviderContainer app, {
  required String mensaje,
  required AlDeshacer onUndo,
  Duration duracion = duracionAvisoConAccion,
}) {
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      avisoMatix(
        mensaje,
        accion: 'Deshacer',
        duracion: duracion,
        alTocar: () => deshacerConAviso(messenger, app, onUndo),
      ),
    );
}

/// Corre [onUndo] y, si falla, lo dice (no se lo traga en silencio).
Future<void> deshacerConAviso(
  ScaffoldMessengerState messenger,
  ProviderContainer app,
  AlDeshacer onUndo,
) async {
  try {
    await onUndo(app);
  } catch (e) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        avisoMatix(
          'No se pudo deshacer. ${textoDeError(e)}',
          fondo: MatixColors.red,
        ),
      );
  }
}
