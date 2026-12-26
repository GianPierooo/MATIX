/// Movimiento y tacto de Matix (rediseño "más dinámico"): transiciones
/// cortas, animaciones chicas y vibración ligera. Todo respeta la opción del
/// sistema "reducir movimiento" / "quitar animaciones".
library;

import 'dart:async';
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'sonido/sonido_matix.dart';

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
///
/// También es el enganche del sonido (docs/Sonidos.md): `exito` y `fuerte`
/// suenan según las reglas de la capa de sonido; `ligero` se queda solo en
/// vibración (el silencio también se diseña).
abstract final class Tacto {
  /// Tocar algo que cambia estado (marcar, elegir). Sin sonido.
  static void ligero() => HapticFeedback.selectionClick();

  /// Algo salió bien (completar, guardar, crear). Suena [efecto]: por
  /// defecto "guardado"; al completar, `EfectoMatix.completado`; `null`
  /// vibra sin sonar (cuando otro sonido ya cuenta lo que pasa).
  static void exito([EfectoMatix? efecto = EfectoMatix.guardado]) {
    HapticFeedback.lightImpact();
    _sonar(efecto);
  }

  /// Algo serio (borrar, vaciar). Suena "borrar"; `null` vibra sin sonar.
  static void fuerte([EfectoMatix? efecto = EfectoMatix.borrar]) {
    HapticFeedback.mediumImpact();
    _sonar(efecto);
  }

  static void _sonar(EfectoMatix? e) {
    final s = SonidoMatix.global;
    if (s == null || e == null) return;
    // Sin esperar: el sonido nunca demora ni rompe un toque.
    unawaited(s.tocar(e).catchError((_) => null));
  }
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

/// Abre [pantalla] creciendo desde la tarjeta tocada ([origen] es el
/// contexto de esa tarjeta): el rectángulo se expande hasta llenar la
/// pantalla y el contenido aparece encima. Al volver, se encoge de regreso.
/// Sin animación (fundido simple) si el sistema pide reducir movimiento o
/// si no se puede medir la tarjeta.
Route<T> rutaDesdeTarjeta<T>(BuildContext origen, Widget pantalla) {
  Rect? desde;
  final caja = origen.findRenderObject();
  final capa = Navigator.of(origen).overlay?.context.findRenderObject();
  if (caja is RenderBox && capa is RenderBox && caja.hasSize) {
    desde = caja.localToGlobal(Offset.zero, ancestor: capa) & caja.size;
  }
  final fondo = Theme.of(origen).scaffoldBackgroundColor;
  return PageRouteBuilder<T>(
    transitionDuration: MovMatix.media + const Duration(milliseconds: 120),
    reverseTransitionDuration: MovMatix.media,
    pageBuilder: (_, _, _) => pantalla,
    transitionsBuilder: (context, animacion, _, hijo) {
      if (menosMovimiento(context) || desde == null) {
        return FadeTransition(opacity: animacion, child: hijo);
      }
      final c = CurvedAnimation(
        parent: animacion,
        curve: Curves.easeInOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      final contenido = CurvedAnimation(
        parent: animacion,
        curve: const Interval(0.3, 1, curve: Curves.easeOut),
      );
      return LayoutBuilder(
        builder: (context, limites) {
          final lleno = Offset.zero & limites.biggest;
          return AnimatedBuilder(
            animation: c,
            builder: (context, _) {
              final r = Rect.lerp(desde, lleno, c.value)!;
              return Stack(
                children: [
                  Positioned.fromRect(
                    rect: r,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(
                        lerpDouble(20, 0, c.value)!,
                      ),
                      child: ColoredBox(
                        color: fondo,
                        child: FadeTransition(
                          opacity: contenido,
                          child: FittedBox(
                            fit: BoxFit.cover,
                            alignment: Alignment.topCenter,
                            child: SizedBox.fromSize(
                              size: lleno.size,
                              child: hijo,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          );
        },
      );
    },
  );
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
