/// Check redondo de Matix: se llena verde con un pop, el visto entra con
/// escala y suena háptico (éxito al marcar, ligero al desmarcar). Toque de
/// 44 px aunque se vea de 22. Respeta "reducir movimiento".
///
/// Lo usan Tareas, Metas (pasos) y el árbol de proyectos.
library;

import 'package:matix/core/sonido/sonido_matix.dart';
import 'package:flutter/material.dart';

import '../core/movimiento.dart';
import '../theme/matix_colors.dart';

class CheckMatix extends StatelessWidget {
  const CheckMatix({
    super.key,
    required this.marcado,
    required this.onChanged,
    this.color,
    this.size = 22,
    this.etiqueta,
    this.tacto = true,
  });

  final bool marcado;

  /// null = deshabilitado (se ve, no se toca).
  final ValueChanged<bool>? onChanged;

  /// Color al marcar (verde por defecto).
  final Color? color;
  final double size;

  /// Para el lector de pantalla; por defecto "Hecha" / "Marcar como hecha".
  final String? etiqueta;

  /// false si quien lo usa ya da su propio háptico.
  final bool tacto;

  @override
  Widget build(BuildContext context) {
    final dur = duracionMov(context, MovMatix.corta);
    final c = color ?? MatixColors.green;
    final toque = onChanged;
    return Semantics(
      checked: marcado,
      enabled: toque != null,
      label: etiqueta ?? (marcado ? 'Hecha' : 'Marcar como hecha'),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: toque == null
            ? null
            : () {
                if (tacto) marcado ? Tacto.ligero() : Tacto.exito(EfectoMatix.completado);
                toque(!marcado);
              },
        child: SizedBox(
          width: size < 44 ? 44 : size,
          height: size < 44 ? 44 : size,
          child: Center(
            child: AnimatedScale(
              // Pop al marcar.
              scale: marcado ? 1.0 : 0.92,
              duration: dur,
              curve: Curves.easeOutBack,
              child: AnimatedContainer(
                duration: dur,
                curve: MovMatix.curva,
                width: size,
                height: size,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: marcado ? c : Colors.transparent,
                  border: marcado
                      ? null
                      : Border.all(
                          color: MatixColors.tinte.withValues(alpha: 0.18),
                          width: 1.8,
                        ),
                ),
                child: AnimatedSwitcher(
                  duration: dur,
                  transitionBuilder: (w, a) =>
                      ScaleTransition(scale: a, child: w),
                  child: marcado
                      ? Icon(
                          Icons.check,
                          key: const ValueKey('si'),
                          size: size * 0.64,
                          color: MatixColors.bg,
                        )
                      : SizedBox.shrink(key: const ValueKey('no')),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
