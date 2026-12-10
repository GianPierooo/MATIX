import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../theme/matix_colors.dart';
import '../domain/perfil.dart';
import '../domain/plan.dart';
import '../providers/nutricion_providers.dart';
import 'acciones_nutricion.dart';
import 'nota_dia.dart';
import 'nutricion_screen.dart';
import 'plan_screen.dart';
import 'widgets_nutricion.dart';

/// Tarjeta de Nutrición en Inicio (como la de Finanzas): kcal y proteína de
/// hoy contra la meta, agua, y botones de un toque para registrar y sumar un
/// vaso. Al tocarla abre la sección.
class TarjetaNutricionInicio extends ConsumerWidget {
  const TarjetaNutricionInicio({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hoy = hoyLima();
    final resumenAsync = ref.watch(resumenDiaProvider(hoy));
    final metas =
        ref.watch(metasNutricionProvider).valueOrNull ??
        MetasNutricion.porDefecto;

    void abrir() => Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const NutricionScreen()));

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 2),
      child: TarjetaNutri(
        onTap: abrir,
        child: resumenAsync.when(
          loading: () => SizedBox(
            height: 60,
            child: Center(
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: MatixColors.accent,
                ),
              ),
            ),
          ),
          error: (_, _) => Text(
            'No pude cargar tu nutrición de hoy. Toca para reintentar.',
            style: TextStyle(fontSize: 12, color: MatixColors.muted),
          ),
          data: (r) {
            final t = r.total;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                BarraMeta(
                  etiqueta: 'Calorías de hoy',
                  valor: t.kcal,
                  meta: metas.kcal,
                  unidad: 'kcal',
                  color: colorKcal(t.kcal, metas.kcal),
                ),
                const SizedBox(height: 8),
                BarraMeta(
                  etiqueta: 'Proteína',
                  valor: t.proteina,
                  meta: metas.proteina,
                  unidad: 'g',
                  color: MatixColors.purple,
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Icon(
                      Icons.water_drop_outlined,
                      size: 16,
                      color: MatixColors.accent,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '${r.aguaMl} / ${metas.aguaMl} ml',
                      style: TextStyle(fontSize: 12, color: MatixColors.muted),
                    ),
                    const Spacer(),
                    TextButton(
                      onPressed: () => agregarVaso(context, ref, hoy),
                      child: const Text('+ vaso'),
                    ),
                    FilledButton.tonal(
                      onPressed: () => registrarComida(context, ref, dia: hoy),
                      child: const Text('Registrar'),
                    ),
                  ],
                ),
                const _ProximaDelPlan(),
                const TipDelDiaLinea(),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// "Plan · Almuerzo: Seco de pollo con arroz, Ensalada mixta  [Lo comí]".
class _ProximaDelPlan extends ConsumerWidget {
  const _ProximaDelPlan();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(proximaDelPlanProvider).valueOrNull;
    if (p == null) return const SizedBox.shrink();
    final nombres = p.items.map((i) => i.nombre).join(', ');
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        children: [
          Icon(Icons.calendar_view_week, size: 16, color: MatixColors.accent),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              'Plan · ${p.comida.etiqueta}: $nombres',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, height: 1.3),
            ),
          ),
          TextButton(
            onPressed: () =>
                loComiDelPlan(context, ref, p.items, lunesDe(hoyLima())),
            child: const Text('Lo comí'),
          ),
        ],
      ),
    );
  }
}
