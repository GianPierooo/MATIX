/// Movimiento y tacto de Matix (rediseño "más dinámico"): transiciones
/// cortas, animaciones chicas y vibración ligera. Todo respeta la opción del
/// sistema "reducir movimiento" / "quitar animaciones".
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// `true` si el sistema pide quitar animaciones.
bool menosMovimiento(BuildContext context) =>
    MediaQuery.maybeDisableAnimationsOf(context) ?? false;

/// [normal] o cero si el sistema pide quitar animaciones.
Duration duracionMov(BuildContext context, Duration normal) =>
    menosMovimiento(context) ? Duration.zero : normal;

/// Duraciones de la app: cortas, para que se sienta ágil.
///
/// Tokens del sistema de movimiento: úsalos en vez de números sueltos.
/// - corta: toques, cambios de estado chicos (check, chip, color).
/// - media: entrar y salir de tarjetas, transición de pantalla.
/// - larga: llenar anillos y barras, contar números.
/// - celebrar: la fiesta de cumplir una meta.
/// - escalon: retraso entre ítems de una lista que entra escalonada.
/// Curvas: [curva] para casi todo, [resorte] para lo que "rebota" (check,
/// pulso, celebración), [salida] para lo que se va.
abstract final class MovMatix {
  static const corta = Duration(milliseconds: 180);
  static const media = Duration(milliseconds: 260);
  static const larga = Duration(milliseconds: 700);
  static const celebrar = Duration(milliseconds: 1600);
  static const escalon = Duration(milliseconds: 40);
  static const curva = Curves.easeOutCubic;
  static const resorte = Curves.easeOutBack;
  static const salida = Curves.easeInCubic;
}

/// Vibraciones ligeras. Best-effort: en web o sin motor no hacen nada.
abstract final class Tacto {
  /// Tocar algo que cambia estado (marcar, elegir).
  static void ligero() => HapticFeedback.selectionClick();

  /// Algo salió bien (completar, guardar, crear).
  static void exito() => HapticFeedback.lightImpact();

  /// Algo serio (borrar, vaciar).
  static void fuerte() => HapticFeedback.mediumImpact();
}

/// Transición entre pantallas: la nueva entra con un fundido y un leve
/// desplazamiento hacia arriba (más suave que el deslizamiento de Android).
/// Sin animación si el sistema pide reducir movimiento.
class TransicionMatix extends PageTransitionsBuilder {
  const TransicionMatix();

  @override
  Duration get transitionDuration => MovMatix.media;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (menosMovimiento(context)) return child;
    final entrada = CurvedAnimation(
      parent: animation,
      curve: MovMatix.curva,
      reverseCurve: Curves.easeInCubic,
    );
    // La pantalla de abajo se apaga un poco mientras entra la nueva.
    final salida = Tween<double>(begin: 1, end: 0.94).animate(
      CurvedAnimation(parent: secondaryAnimation, curve: MovMatix.curva),
    );
    return FadeTransition(
      opacity: salida,
      child: FadeTransition(
        opacity: entrada,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.04),
            end: Offset.zero,
          ).animate(entrada),
          child: child,
        ),
      ),
    );
  }
}

/// Hace aparecer [child] con un fundido y un leve desplazamiento la primera
/// vez que se pinta (para listas y tarjetas). [orden] escalona varias.
class Aparecer extends StatefulWidget {
  const Aparecer({super.key, required this.child, this.orden = 0});
  final Widget child;
  final int orden;

  @override
  State<Aparecer> createState() => _AparecerState();
}

class _AparecerState extends State<Aparecer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: MovMatix.media,
  );

  Timer? _espera;

  @override
  void initState() {
    super.initState();
    final orden = widget.orden.clamp(0, 8);
    if (orden == 0) {
      _c.forward();
    } else {
      _espera = Timer(MovMatix.escalon * orden, _c.forward);
    }
  }

  @override
  void dispose() {
    _espera?.cancel();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (menosMovimiento(context)) return widget.child;
    final a = CurvedAnimation(parent: _c, curve: MovMatix.curva);
    return FadeTransition(
      opacity: a,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, 0.06),
          end: Offset.zero,
        ).animate(a),
        child: widget.child,
      ),
    );
  }
}
