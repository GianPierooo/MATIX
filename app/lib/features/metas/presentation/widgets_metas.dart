import 'package:flutter/material.dart';

import '../../../core/movimiento.dart';
import '../../../theme/area_colors.dart';
import '../../../theme/matix_colors.dart';
import '../../../widgets/matix_personaje.dart';
import '../domain/resumen_meta.dart';

/// Color de cada estado: ámbar para lo que pide atención, verde para lo que
/// va bien, gris para lo neutro.
Color colorEstadoMeta(EstadoAvanceMeta e) => switch (e) {
  EstadoAvanceMeta.enRiesgo => MatixColors.red,
  EstadoAvanceMeta.atrasada => MatixColors.amber,
  EstadoAvanceMeta.enCamino => MatixColors.accent,
  EstadoAvanceMeta.adelantada || EstadoAvanceMeta.cumplida => MatixColors.green,
  EstadoAvanceMeta.sinRitmo || EstadoAvanceMeta.pausada => MatixColors.muted,
};

AreaMatix areaMatixDe(AreaMeta a) => switch (a) {
  AreaMeta.general => AreaMatix.matix,
  AreaMeta.proyectos => AreaMatix.proyectos,
  AreaMeta.finanzas => AreaMatix.finanzas,
  AreaMeta.nutricion => AreaMatix.nutricion,
  AreaMeta.ejercicio => AreaMatix.tareas,
  AreaMeta.sueno => AreaMatix.matix,
};

IconData iconoAreaMeta(AreaMeta a) => switch (a) {
  AreaMeta.general => Icons.emoji_events_outlined,
  AreaMeta.proyectos => Icons.flag_outlined,
  AreaMeta.finanzas => Icons.savings_outlined,
  AreaMeta.nutricion => Icons.restaurant_outlined,
  AreaMeta.ejercicio => Icons.fitness_center,
  AreaMeta.sueno => Icons.bedtime_outlined,
};

/// Barra de progreso que crece suave (o salta directo si el sistema pide
/// reducir movimiento).
class BarraProgresoMeta extends StatelessWidget {
  const BarraProgresoMeta({
    super.key,
    required this.progreso,
    required this.color,
    this.alto = 6,
  });
  final double progreso;
  final Color color;
  final double alto;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(end: progreso.clamp(0.0, 1.0)),
      duration: duracionMov(context, const Duration(milliseconds: 500)),
      curve: MovMatix.curva,
      builder: (_, v, _) => ClipRRect(
        borderRadius: BorderRadius.circular(alto),
        child: LinearProgressIndicator(
          value: v,
          minHeight: alto,
          color: color,
          backgroundColor: MatixColors.hairline,
        ),
      ),
    );
  }
}

class ChipEstadoMeta extends StatelessWidget {
  const ChipEstadoMeta(this.estado, {super.key});
  final EstadoAvanceMeta estado;

  @override
  Widget build(BuildContext context) {
    final c = colorEstadoMeta(estado);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: c.withValues(alpha: MatixColors.esOscuro ? 0.2 : 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        estado.etiqueta,
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: c),
      ),
    );
  }
}

/// Una fila de "Mis metas". [accion] es el botón de un toque (registrar
/// avance), si la meta lo tiene.
class TarjetaMeta extends StatelessWidget {
  const TarjetaMeta({super.key, required this.meta, this.accion});
  final ResumenMeta meta;
  final Widget? accion;

  @override
  Widget build(BuildContext context) {
    final atencion = meta.estado.requiereAtencion;
    final color = colorEstadoMeta(meta.estado);
    final area = areaMatixDe(meta.area);
    return Material(
      color: MatixColors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(
          color: atencion ? color.withValues(alpha: 0.6) : MatixColors.hairline,
          width: atencion ? 1.5 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: meta.abrir == null
            ? null
            : () => Navigator.of(
                context,
              ).push(MaterialPageRoute(builder: meta.abrir!)),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  IconoArea(area, size: 32, icono: iconoAreaMeta(meta.area)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      meta.titulo,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: MatixColors.text,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ChipEstadoMeta(meta.estado),
                ],
              ),
              const SizedBox(height: 12),
              BarraProgresoMeta(progreso: meta.progreso, color: color),
              const SizedBox(height: 8),
              Text(
                meta.detalle,
                style: TextStyle(fontSize: 13, color: MatixColors.muted),
              ),
              if (meta.siguientePaso != null || accion != null) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    if (meta.siguientePaso != null)
                      Expanded(
                        child: Text(
                          'Siguiente: ${meta.siguientePaso}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: MatixColors.text,
                          ),
                        ),
                      )
                    else
                      const Spacer(),
                    if (accion != null) ...[const SizedBox(width: 8), accion!],
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Celebración con la mascota al cumplir algo. Entra con un rebote chico; sin
/// animación si el sistema pide reducir movimiento.
Future<void> mostrarCelebracionMeta(BuildContext context, String mensaje) {
  Tacto.exito();
  return showDialog<void>(
    context: context,
    builder: (ctx) => Dialog(
      backgroundColor: MatixColors.card,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 28, 24, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TweenAnimationBuilder<double>(
              tween: Tween(begin: menosMovimiento(ctx) ? 1 : 0.6, end: 1),
              duration: duracionMov(ctx, const Duration(milliseconds: 450)),
              curve: Curves.elasticOut,
              builder: (_, s, child) => Transform.scale(scale: s, child: child),
              child: const MatixPersonaje(
                gesto: GestoMatix.celebra,
                size: 96,
                semanticLabel: 'Matix celebrando',
              ),
            ),
            const SizedBox(height: 16),
            Text(
              mensaje,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: MatixColors.text,
              ),
            ),
            const SizedBox(height: 12),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Seguimos'),
            ),
          ],
        ),
      ),
    ),
  );
}
