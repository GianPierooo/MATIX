import 'package:flutter/material.dart';

import '../../../widgets/matix_personaje.dart';
import '../application/conversacion_cama.dart';
import '../domain/guias_cama.dart' show kSuelta, kTomaAire;

/// Cómo se ve Matix en cada fase: gesto, halo, ritmo de respiración y su
/// nombre corto. Escuchando late rápido con un aro ámbar, pensando respira
/// lento en violeta, hablando vibra suave en cálido y dormido respira muy
/// despacio con un halo apenas visible.
({
  GestoMatix gesto,
  Color halo,
  double fuerzaHalo,
  Duration ritmo,
  double amplitud,
  bool aro,
  String nombre,
})
aspectoMatix(FaseCama f) => switch (f) {
  FaseCama.escuchando => (
    gesto: GestoMatix.sorpresa,
    halo: const Color(0xFFFFB067),
    fuerzaHalo: 0.55,
    ritmo: const Duration(milliseconds: 900),
    amplitud: 0.06,
    aro: true,
    nombre: 'Te escucho',
  ),
  FaseCama.abriendo => (
    gesto: GestoMatix.normal,
    halo: const Color(0xFFFFB067),
    fuerzaHalo: 0.25,
    ritmo: const Duration(milliseconds: 1200),
    amplitud: 0.03,
    aro: false,
    nombre: 'Un segundo',
  ),
  FaseCama.pensando => (
    gesto: GestoMatix.piensa,
    halo: const Color(0xFF9B8CFF),
    fuerzaHalo: 0.35,
    ritmo: const Duration(milliseconds: 1800),
    amplitud: 0.03,
    aro: false,
    nombre: 'Pensando',
  ),
  FaseCama.hablando => (
    gesto: GestoMatix.normal,
    halo: const Color(0xFFFFD9A8),
    fuerzaHalo: 0.45,
    ritmo: const Duration(milliseconds: 500),
    amplitud: 0.04,
    aro: false,
    nombre: 'Hablando',
  ),
  FaseCama.guia => (
    gesto: GestoMatix.duerme,
    halo: const Color(0xFFFFB067),
    fuerzaHalo: 0.4,
    ritmo: const Duration(milliseconds: 5000),
    amplitud: 0.05,
    aro: false,
    nombre: 'Contigo',
  ),
  FaseCama.reposo => (
    gesto: GestoMatix.duerme,
    halo: const Color(0xFFFFB067),
    fuerzaHalo: 0.14,
    ritmo: const Duration(milliseconds: 4200),
    amplitud: 0.035,
    aro: false,
    nombre: 'Dormido',
  ),
};

/// Los gestos que usa el Modo cama (para precargarlos).
const gestosCama = [
  GestoMatix.sorpresa,
  GestoMatix.piensa,
  GestoMatix.normal,
  GestoMatix.duerme,
];

/// Matix grande, respirando. Tenue en reposo, nunca invisible.
class MatixVivo extends StatefulWidget {
  const MatixVivo({
    super.key,
    required this.fase,
    required this.size,
    this.quieto = false,
    this.inhala,
  });

  final FaseCama fase;
  final double size;

  /// Pantalla atenuada o dormida: no respira (cero repintados).
  final bool quieto;

  /// En la respiración guiada: true crece, false se achica. null = lo suyo.
  final bool? inhala;

  /// Cuántas veces se pintó (para medir los repintados en las pruebas).
  @visibleForTesting
  static int cuadros = 0;

  @override
  State<MatixVivo> createState() => _MatixVivoState();
}

class _MatixVivoState extends State<MatixVivo>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: aspectoMatix(widget.fase).ritmo,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _animar();
  }

  @override
  void didUpdateWidget(MatixVivo old) {
    super.didUpdateWidget(old);
    if (old.fase != widget.fase ||
        old.quieto != widget.quieto ||
        old.inhala != widget.inhala) {
      _c.duration = aspectoMatix(widget.fase).ritmo;
      _animar();
    }
  }

  void _animar() {
    if (widget.quieto ||
        (MediaQuery.maybeDisableAnimationsOf(context) ?? false)) {
      _c
        ..stop()
        ..value = 0.5;
    } else if (widget.inhala != null) {
      final toma = widget.inhala!;
      _c.animateTo(toma ? 1 : 0, duration: toma ? kTomaAire : kSuelta);
    } else {
      _c.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final a = aspectoMatix(widget.fase);
    final s = widget.size;
    final respira = widget.inhala != null;
    return Semantics(
      label: 'Matix, ${a.nombre.toLowerCase()}',
      child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) {
            MatixVivo.cuadros++;
            final t = Curves.easeInOut.transform(_c.value);
            return SizedBox.square(
              dimension: s,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  // Halo que respira con él.
                  Container(
                    width: s * (respira ? 0.6 + 0.4 * t : 0.92 + 0.08 * t),
                    height: s * (respira ? 0.6 + 0.4 * t : 0.92 + 0.08 * t),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [
                          a.halo.withValues(
                            alpha: a.fuerzaHalo * (0.7 + 0.3 * t),
                          ),
                          a.halo.withValues(alpha: 0),
                        ],
                      ),
                      border: a.aro
                          ? Border.all(
                              color: a.halo.withValues(alpha: 0.4 + 0.5 * t),
                              width: s * 0.012,
                            )
                          : null,
                    ),
                  ),
                  Opacity(
                    opacity: widget.fase == FaseCama.reposo ? 0.8 : 1,
                    child: Transform.scale(
                      scale: 1 + (respira ? 0.15 : a.amplitud) * (t - 0.5) * 2,
                      child: MatixPersonaje(gesto: a.gesto, size: s * 0.76),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
