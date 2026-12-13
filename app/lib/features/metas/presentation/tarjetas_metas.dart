import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../theme/area_colors.dart';
import '../../../theme/matix_colors.dart';
import '../domain/resumen_meta.dart';
import '../providers/metas_providers.dart';
import 'mis_metas_screen.dart';
import 'widgets_metas.dart';

void _abrirMisMetas(BuildContext context) => Navigator.of(
  context,
).push(MaterialPageRoute(builder: (_) => const MisMetasScreen()));

Widget _marco({required VoidCallback onTap, required Widget child}) => Material(
  color: MatixColors.card,
  shape: RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(20),
    side: BorderSide(color: MatixColors.hairline),
  ),
  clipBehavior: Clip.antiAlias,
  child: InkWell(
    onTap: onTap,
    child: Padding(padding: const EdgeInsets.all(16), child: child),
  ),
);

/// Tarjeta chica "Tus metas" para Hoy: la meta que va más atrasada y su
/// siguiente paso. No ocupa espacio si no hay metas activas.
/// (La coloca REDISEÑO, dueño de Hoy.)
class TarjetaTusMetas extends ConsumerWidget {
  const TarjetaTusMetas({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final m = ref.watch(metaMasAtrasadaProvider);
    if (m == null) return const SizedBox.shrink();
    final color = colorEstadoMeta(m.estado);
    return _marco(
      onTap: () => m.abrir == null
          ? _abrirMisMetas(context)
          : Navigator.of(context).push(MaterialPageRoute(builder: m.abrir!)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconoArea(
                AreaMatix.proyectos,
                size: 28,
                icono: Icons.emoji_events_outlined,
              ),
              const SizedBox(width: 8),
              Text(
                'Tus metas',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: MatixColors.text,
                ),
              ),
              const Spacer(),
              TextButton(
                onPressed: () => _abrirMisMetas(context),
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                ),
                child: const Text('Ver todas'),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Text(
                  m.titulo,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: MatixColors.text,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              ChipEstadoMeta(m.estado),
            ],
          ),
          const SizedBox(height: 8),
          BarraProgresoMeta(progreso: m.progreso, color: color, alto: 5),
          const SizedBox(height: 6),
          Text(
            m.siguientePaso == null
                ? m.detalle
                : '${m.detalle} Siguiente: ${m.siguientePaso}',
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 13, color: MatixColors.muted),
          ),
        ],
      ),
    );
  }
}

/// Entrada de "Mis metas" en Vida.
class TarjetaMetasVida extends ConsumerWidget {
  const TarjetaMetasVida({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(todasLasMetasProvider);
    final activas = t.metas
        .where(
          (m) =>
              m.estado != EstadoAvanceMeta.cumplida &&
              m.estado != EstadoAvanceMeta.pausada,
        )
        .toList();
    final atencion = activas.where((m) => m.estado.requiereAtencion).length;
    final linea = t.cargando && t.metas.isEmpty
        ? 'Cargando…'
        : activas.isEmpty
        ? 'Ponte una meta y te ayudo a llegar'
        : [
            activas.length == 1 ? '1 activa' : '${activas.length} activas',
            if (atencion > 0)
              atencion == 1
                  ? '1 necesita un empujón'
                  : '$atencion necesitan un empujón',
          ].join(' · ');
    return _marco(
      onTap: () => _abrirMisMetas(context),
      child: Row(
        children: [
          IconoArea(AreaMatix.proyectos, icono: Icons.emoji_events_outlined),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Mis metas',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: MatixColors.text,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  linea,
                  style: TextStyle(
                    fontSize: 13,
                    color: atencion > 0 ? MatixColors.amber : MatixColors.muted,
                  ),
                ),
              ],
            ),
          ),
          Icon(Icons.chevron_right, color: MatixColors.muted),
        ],
      ),
    );
  }
}
