import 'package:flutter/material.dart';

import '../../../core/movimiento.dart';
import '../../../theme/area_colors.dart';
import '../../../theme/matix_colors.dart';
import '../../../widgets/animados.dart';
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

/// Una fila de "Mis metas" (boceto fila 6): anillo con el %, área y estado,
/// título y siguiente paso. [accion] es el botón de un toque, si lo hay.
class TarjetaMeta extends StatelessWidget {
  const TarjetaMeta({super.key, required this.meta, this.accion});
  final ResumenMeta meta;
  final Widget? accion;

  @override
  Widget build(BuildContext context) {
    final atencion = meta.estado.requiereAtencion;
    final cEstado = colorEstadoMeta(meta.estado);
    final area = areaMatixDe(meta.area);
    final pct = (meta.progreso.clamp(0.0, 1.0) * 100).round();
    return Material(
      color: MatixColors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: atencion
              ? cEstado.withValues(alpha: 0.55)
              : MatixColors.hairline,
          width: atencion ? 1.5 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: meta.abrir == null
            ? null
            : () => Navigator.of(
                context,
              ).push(rutaDesdeTarjeta(context, meta.abrir!(context))),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              AnilloAnimado(
                valor: meta.progreso,
                color: area.fg,
                size: 58,
                grosor: 7,
                child: Text(
                  '$pct%',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: MatixColors.text,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: area.bg,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            meta.area.etiqueta,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: area.fg,
                            ),
                          ),
                        ),
                        Text(
                          meta.estado.etiqueta,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: cEstado,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      meta.titulo,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: MatixColors.text,
                      ),
                    ),
                    Text(
                      meta.siguientePaso == null
                          ? meta.detalle
                          : 'Siguiente: ${meta.siguientePaso}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 13, color: MatixColors.muted),
                    ),
                  ],
                ),
              ),
              if (accion != null) ...[const SizedBox(width: 8), accion!],
            ],
          ),
        ),
      ),
    );
  }
}

/// Celebración al cumplir algo: confeti y la mascota (componente compartido
/// de REDISEÑO; sin confeti si el sistema pide reducir movimiento).
Future<void> mostrarCelebracionMeta(
  BuildContext context,
  String mensaje,
) async {
  celebrar(context, texto: mensaje);
}
