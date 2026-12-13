import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/movimiento.dart';
import '../../../theme/area_colors.dart';
import '../../../theme/matix_colors.dart';
import '../../../widgets/animados.dart';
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
          : Navigator.of(
              context,
            ).push(rutaDesdeTarjeta(context, m.abrir!(context))),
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

/// Tarjeta morada de "Metas" para Vida (boceto fila 6): cuántas en curso,
/// cuántas piden un empujón y la más atrasada. Abre Mis metas.
class TarjetaMetasVida extends ConsumerWidget {
  const TarjetaMetasVida({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(todasLasMetasProvider);
    final activas = t.metas.where((m) => m.estado.enCurso).toList();
    final atencion = activas.where((m) => m.estado.requiereAtencion).length;
    final peor = ref.watch(metaMasAtrasadaProvider);
    final linea = t.cargando && t.metas.isEmpty
        ? 'Cargando…'
        : activas.isEmpty
        ? 'Ponte una meta y te ayudo a llegar'
        : [
            activas.length == 1 ? '1 en curso' : '${activas.length} en curso',
            if (atencion > 0)
              atencion == 1
                  ? '1 necesita un empujón'
                  : '$atencion necesitan un empujón',
          ].join(' · ');
    const blanco = Colors.white;
    return Material(
      color: Colors.transparent,
      child: Ink(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [MatixColors.moradoFuerte, Color(0xFF8E7CF0)],
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () => _abrirMisMetas(context),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                if (peor != null)
                  AnilloAnimado(
                    valor: peor.progreso,
                    color: blanco,
                    fondo: blanco.withValues(alpha: 0.25),
                    size: 52,
                    grosor: 6,
                    child: Text(
                      '${(peor.progreso * 100).round()}%',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: blanco,
                      ),
                    ),
                  )
                else
                  const Icon(
                    Icons.emoji_events_outlined,
                    color: blanco,
                    size: 32,
                  ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Metas',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: blanco,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        linea,
                        style: TextStyle(
                          fontSize: 13,
                          color: blanco.withValues(alpha: 0.9),
                        ),
                      ),
                      if (peor != null && peor.siguientePaso != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          '${peor.titulo}: ${peor.siguientePaso}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: blanco,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right, color: blanco),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
