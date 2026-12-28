import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/movimiento.dart';
import '../../../theme/area_colors.dart';
import '../../../theme/matix_colors.dart';
import '../../../widgets/tarjeta_matix.dart';
import '../../metas/domain/ritmo_metas.dart';
import '../../metas/providers/metas_providers.dart';
import '../application/ingles_providers.dart';
import '../domain/repaso.dart';
import 'ingles_screen.dart';

/// Inglés en Vida: en qué día va y si hoy ya practicó.
class TarjetaInglesVida extends ConsumerWidget {
  const TarjetaInglesVida({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mc = ref.watch(metaInglesProvider).valueOrNull;
    final hoy = hoyMetas();
    final String linea;
    if (mc == null) {
      linea = 'Háblalo en 60 días, 10 minutos al día';
    } else {
      final dia = diaDelPlan(mc.meta.inicio, hoy);
      linea = [
        dia <= kDiasPlan ? 'Día $dia de $kDiasPlan' : 'Día $dia',
        calcularRitmo(mc, hoy).hechoHoy ? 'hoy ya practicaste' : 'hoy te toca',
      ].join(', ');
    }
    return TarjetaMatix(
      area: AreaMatix.matix,
      onTap: () => Navigator.of(
        context,
      ).push(rutaDesdeTarjeta<void>(context, const InglesScreen())),
      child: Row(
        children: [
          const IconoArea(AreaMatix.matix, icono: Icons.translate),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Inglés',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: MatixColors.text,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  linea,
                  style: TextStyle(fontSize: 13, color: MatixColors.muted),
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
