import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/areas_visibles.dart';
import '../../../core/comandos/fechas_es.dart' show ahoraLima;
import '../../../core/formatos.dart';
import '../../../theme/area_colors.dart';
import '../../../theme/matix_colors.dart';
import '../../../widgets/matix_personaje.dart';
import '../../finanzas/domain/movimiento.dart';
import '../../finanzas/presentation/formato_finanzas.dart';
import '../../finanzas/providers/movimientos_providers.dart';
import '../../nutricion/domain/perfil.dart';
import '../../nutricion/providers/nutricion_providers.dart';
import '../../proyectos/domain/proyecto.dart';
import '../../proyectos/providers/foco_provider.dart';
import '../../proyectos/providers/proyectos_providers.dart';
import '../../sueno/domain/registro_sueno.dart';
import '../../sueno/providers/sueno_providers.dart';
import '../../tareas/domain/tarea.dart';
import '../../tareas/providers/tareas_providers.dart';
import '../domain/resumen_semana.dart';
import '../../../widgets/estados.dart';

/// Tu semana: el repaso del domingo, sin IA. Números clave, tareas hechas
/// por día y una sugerencia de foco para la próxima semana.
class TuSemanaScreen extends ConsumerWidget {
  const TuSemanaScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ocultas = ref.watch(areasOcultasProvider);
    bool ver(AreaMatix a) => areaVisible(ocultas, a);
    // Sin las tareas, la semana saldría en cero: mejor esperar o avisar.
    final tareasAsync = ref.watch(tareasProvider);
    if (!tareasAsync.hasValue) {
      return Scaffold(
        appBar: AppBar(title: const Text('Tu semana')),
        body: tareasAsync.hasError
            ? EstadoError(
                texto: 'No pude armar tu semana. Revisa tu internet.',
                onReintentar: () => ref.invalidate(tareasProvider),
              )
            : const Esqueleto(filas: 4, alto: 80),
      );
    }
    final tareas = tareasAsync.value ?? const <Tarea>[];
    final movs = ver(AreaMatix.finanzas)
        ? ref.watch(movimientosListProvider).valueOrNull ?? const <Movimiento>[]
        : const <Movimiento>[];
    final proys = ver(AreaMatix.proyectos)
        ? (ref.watch(proyectosListProvider).valueOrNull ?? const <Proyecto>[])
              .where((p) => !p.esSkill)
              .toList()
        : const <Proyecto>[];
    final ahora = DateTime.now();
    final r = armarSemana(
      tareas: tareas,
      movimientos: movs,
      proyectos: proys,
      ahora: ahora,
    );

    // Agua: promedio de vasos de los días que ya pasaron de la semana.
    String? agua;
    String? metaAgua;
    if (ver(AreaMatix.nutricion)) {
      final vasoMl =
          ref.watch(perfilNutricionProvider).valueOrNull?.vasoMl ?? 250;
      final metas =
          ref.watch(metasNutricionProvider).valueOrNull ??
          MetasNutricion.porDefecto;
      final hoy = ahoraLima(ahora);
      final dias = hoy.weekday;
      var ml = 0;
      for (var i = 0; i < dias; i++) {
        final d = r.lunes.add(Duration(days: i));
        ml +=
            ref
                .watch(resumenDiaProvider(DateTime(d.year, d.month, d.day)))
                .valueOrNull
                ?.aguaMl ??
            0;
      }
      if (vasoMl > 0) {
        final prom = ml / dias / vasoMl;
        agua = '${numeroMatix(prom, hastaDecimales: 1)} vasos';
        metaAgua = 'Meta: ${(metas.aguaMl / vasoMl).round()}';
      }
    }

    // Sueño: lo que Gian más mira. Promedio dormido de la semana.
    final sueno = suenoDeLaSemana(
      ref.watch(nochesSuenoProvider).valueOrNull ?? const <NocheSueno>[],
      r.lunes,
    );

    final domingo = r.lunes.add(const Duration(days: 6));
    final rango = r.lunes.month == domingo.month
        ? 'Del ${r.lunes.day} al ${DateFormat("d 'de' MMMM", 'es').format(domingo)}'
        : 'Del ${DateFormat("d 'de' MMMM", 'es').format(r.lunes)} al ${DateFormat("d 'de' MMMM", 'es').format(domingo)}';
    final maxDia = r.hechasPorDia.fold(0, (a, b) => a > b ? a : b);
    final atrasado = r.atrasado;

    final kpis = <(String, String, String?, Color)>[
      ('Tareas hechas', '${r.hechas}', r.comparacion, AreaMatix.tareas.fg),
      (
        'Dormiste',
        sueno.promedio == null ? 'Sin datos' : duracionMatix(sueno.promedio!),
        sueno.noches == 0
            ? 'Anota tus noches en Sueño'
            : 'promedio de ${sueno.noches} '
                  '${sueno.noches == 1 ? 'noche' : 'noches'}',
        AreaMatix.matix.fg,
      ),
      if (ver(AreaMatix.finanzas))
        (
          'Gastaste',
          montoSoles(r.gastado),
          r.categoriaTop == null
              ? null
              : '${r.categoriaTop} se llevó ${montoSoles(r.montoTop)}',
          AreaMatix.finanzas.fg,
        ),
      if (agua != null)
        ('Agua promedio', agua, metaAgua, AreaMatix.nutricion.fg),
      if (ver(AreaMatix.proyectos))
        (
          'Proyectos',
          '${r.avanzaron} de ${r.activos}',
          'avanzaron',
          AreaMatix.proyectos.fg,
        ),
    ];

    return Scaffold(
      appBar: AppBar(title: const Text('Tu semana')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    rango,
                    style: TextStyle(fontSize: 14, color: MatixColors.muted),
                  ),
                ),
                const MatixPersonaje(gesto: GestoMatix.feliz, size: 48),
              ],
            ),
            const SizedBox(height: 12),
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 1.6,
              children: [
                for (final (t, v, s, c) in kpis)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: MatixColors.card,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: MatixColors.hairline),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          t,
                          style: TextStyle(
                            fontSize: 12,
                            color: MatixColors.muted,
                          ),
                        ),
                        Text(
                          v,
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w700,
                            color: c,
                          ),
                        ),
                        if (s != null)
                          Text(
                            s,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: MatixColors.muted,
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: MatixColors.card,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: MatixColors.hairline),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'TAREAS HECHAS POR DÍA',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: MatixColors.muted,
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 110,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        for (var i = 0; i < 7; i++)
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                              ),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  if (r.hechasPorDia[i] > 0)
                                    Text(
                                      '${r.hechasPorDia[i]}',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: MatixColors.muted,
                                      ),
                                    ),
                                  Container(
                                    height: maxDia == 0
                                        ? 4
                                        : 4 + 70 * r.hechasPorDia[i] / maxDia,
                                    decoration: BoxDecoration(
                                      color: r.hechasPorDia[i] == 0
                                          ? MatixColors.hairline
                                          : AreaMatix.tareas.fg,
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'LMMJVSD'[i],
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: MatixColors.muted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: AreaMatix.matix.bg,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(
                r.sugerencia,
                style: TextStyle(
                  fontSize: 14,
                  height: 1.45,
                  color: MatixColors.text,
                ),
              ),
            ),
            const SizedBox(height: 16),
            if (atrasado != null)
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).maybePop(),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                      ),
                      child: const Text('Ahora no'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton(
                      onPressed: () async {
                        await ref
                            .read(focoProvider.notifier)
                            .elegir(atrasado.id);
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              '${atrasado.nombre} es tu foco de la semana.',
                            ),
                          ),
                        );
                        Navigator.of(context).maybePop();
                      },
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                      ),
                      child: const Text('Sí, ponlo de foco'),
                    ),
                  ),
                ],
              )
            else
              FilledButton(
                onPressed: () => Navigator.of(context).maybePop(),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                ),
                child: const Text('Listo'),
              ),
          ],
        ),
      ),
    );
  }
}
