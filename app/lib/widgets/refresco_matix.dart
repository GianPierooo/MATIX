/// Deslizar para actualizar con la mascota: al jalar hacia abajo baja Matix
/// pensando, al pasar el punto se pone feliz, y mientras carga respira.
/// Por dentro usa el [RefreshIndicator] de Flutter (gesto, umbral y
/// accesibilidad), con su ruedita invisible.
library;

import 'package:flutter/material.dart';

import '../core/movimiento.dart';
import 'animados.dart';
import 'matix_personaje.dart';

class RefrescoMatix extends StatefulWidget {
  const RefrescoMatix({
    super.key,
    required this.onRefresh,
    required this.child,
  });

  final RefreshCallback onRefresh;
  final Widget child;

  @override
  State<RefrescoMatix> createState() => _RefrescoMatixState();
}

class _RefrescoMatixState extends State<RefrescoMatix> {
  /// Cuánto se jaló por encima del tope (px).
  double _jalon = 0;
  bool _cargando = false;

  static const _umbral = 90.0;

  bool _alDesplazar(ScrollNotification n) {
    if (_cargando || n.depth != 0) return false;
    if (n is OverscrollNotification &&
        n.overscroll < 0 &&
        n.dragDetails != null) {
      setState(() => _jalon = (_jalon - n.overscroll).clamp(0, 160));
    } else if (n is ScrollUpdateNotification &&
        n.metrics.pixels < n.metrics.minScrollExtent &&
        n.dragDetails != null) {
      // Física con rebote (iPhone): el jalón es lo que bajó del tope.
      setState(
        () => _jalon = (n.metrics.minScrollExtent - n.metrics.pixels).clamp(
          0,
          160,
        ),
      );
    } else if (n is ScrollUpdateNotification &&
        _jalon > 0 &&
        n.dragDetails != null &&
        (n.scrollDelta ?? 0) > 0) {
      setState(() => _jalon = (_jalon - n.scrollDelta!).clamp(0, 160));
    } else if (n is ScrollEndNotification && _jalon > 0) {
      setState(() => _jalon = 0);
    }
    return false;
  }

  Future<void> _refrescar() async {
    Tacto.ligero();
    setState(() => _cargando = true);
    try {
      await widget.onRefresh();
    } finally {
      if (mounted) {
        setState(() {
          _cargando = false;
          _jalon = 0;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final avance = _cargando ? 1.0 : (_jalon / _umbral).clamp(0.0, 1.0);
    final listo = _jalon >= _umbral;
    final visible = _cargando || _jalon > 4;
    final gesto = _cargando
        ? GestoMatix.normal
        : (listo ? GestoMatix.feliz : GestoMatix.piensa);
    return Stack(
      children: [
        NotificationListener<ScrollNotification>(
          onNotification: _alDesplazar,
          child: RefreshIndicator(
            onRefresh: _refrescar,
            color: Colors.transparent,
            backgroundColor: Colors.transparent,
            elevation: 0,
            child: widget.child,
          ),
        ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: IgnorePointer(
            child: AnimatedOpacity(
              opacity: visible ? 1 : 0,
              duration: duracionMov(context, MovMatix.corta),
              child: Align(
                child: Transform.translate(
                  offset: Offset(0, _cargando ? 18 : 6 + 0.35 * _jalon),
                  child: Transform.scale(
                    scale: 0.55 + 0.45 * avance,
                    child: Pulso(
                      activo: _cargando,
                      amplitud: 0.08,
                      periodo: const Duration(milliseconds: 900),
                      child: AnimatedSwitcher(
                        duration: duracionMov(context, MovMatix.corta),
                        child: MatixPersonaje(
                          key: ValueKey(gesto),
                          gesto: gesto,
                          size: 44,
                          semanticLabel: _cargando ? 'Actualizando' : null,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
