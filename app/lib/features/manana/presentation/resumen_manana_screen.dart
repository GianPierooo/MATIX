import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/areas_visibles.dart';
import '../../../screens/pestana_provider.dart';
import '../../../theme/area_colors.dart';
import '../../../theme/matix_colors.dart';
import '../../../widgets/matix_personaje.dart';
import '../../eventos/domain/evento.dart';
import '../../eventos/providers/eventos_providers.dart';
import '../../finanzas/domain/planificacion.dart';
import '../../finanzas/presentation/captura_rapida_finanzas.dart' as fin;
import '../../finanzas/presentation/formato_finanzas.dart';
import '../../finanzas/presentation/programados_screen.dart';
import '../../finanzas/providers/movimientos_providers.dart';
import '../../hoy/domain/hoy.dart';
import '../../nutricion/domain/perfil.dart';
import '../../nutricion/providers/nutricion_providers.dart';
import '../../proyectos/domain/proyecto.dart';
import '../../proyectos/providers/proyectos_providers.dart';
import '../../proyectos/providers/foco_provider.dart';
import '../../tareas/domain/tarea.dart';
import '../../tareas/providers/tareas_providers.dart';
import '../domain/resumen_manana.dart';

/// Resumen de la mañana (lo abre el aviso de las 7:00): un párrafo con lo
/// que trae el día, una fila por área y "Empezar el día".
class ResumenMananaScreen extends ConsumerWidget {
  const ResumenMananaScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ahora = DateTime.now();
    final l = pared(ahora);
    final hoy = DateTime(l.year, l.month, l.day);
    final ocultas = ref.watch(areasOcultasProvider);
    final eventos =
        ref.watch(eventosDelDiaProvider(hoy)).valueOrNull ?? const <Evento>[];
    final tareas = ref.watch(tareasProvider).valueOrNull ?? const <Tarea>[];
    final deHoy = tareasParaHoy(tareas, ahora);
    final conHora = eventos.where((e) => !e.todoElDia).toList()
      ..sort((a, b) => a.iniciaEn.compareTo(b.iniciaEn));
    final sig = siguienteDeHoy(eventos, deHoy, ahora);
    final prog =
        ref.watch(programadosProvider).valueOrNull ?? const <Programado>[];
    final pagos = areaVisible(ocultas, AreaMatix.finanzas)
        ? porPagar(prog, fin.hoyLima())
        : const <Programado>[];
    final pago = pagos.isEmpty ? null : pagos.first;
    final pagoTxt = pago == null
        ? null
        : '${pago.nombre} ${fechaCorta(pago.proximaFecha, fin.hoyLima()).toLowerCase()}';
    final metas =
        ref.watch(metasNutricionProvider).valueOrNull ??
        MetasNutricion.porDefecto;
    final vasoMl =
        ref.watch(perfilNutricionProvider).valueOrNull?.vasoMl ?? 250;
    final metaVasos = vasoMl <= 0 ? 0 : (metas.aguaMl / vasoMl).round();
    final proys =
        (ref.watch(proyectosListProvider).valueOrNull ?? const <Proyecto>[])
            .where((p) => p.esActivo && !p.esSkill)
            .toList()
          ..sort((a, b) => (a.prioridad ?? 99).compareTo(b.prioridad ?? 99));
    final ayer = cerradasAyer(tareas.map((t) => t.completadaEn), hoy);

    final parrafo = parrafoManana(
      eventos: eventos.length,
      tareas: deHoy.length,
      importante: sig == null
          ? null
          : '${sig.titulo} a las ${horaCorta(sig.inicio)}',
      pago: pagoTxt,
    );
    final filas = <(Color, String, String)>[
      (
        AreaMatix.matix.fg,
        'Eventos',
        conHora.isEmpty
            ? '${eventos.length}'
            : '${eventos.length} · el primero ${horaCorta(conHora.first.iniciaEn)}',
      ),
      (AreaMatix.tareas.fg, 'Tareas de hoy', '${deHoy.length}'),
      if (pago != null)
        (
          AreaMatix.finanzas.fg,
          'Por pagar',
          '$pagoTxt · ${montoSoles(pago.monto)}',
        ),
      if (areaVisible(ocultas, AreaMatix.nutricion) && metaVasos > 0)
        (AreaMatix.nutricion.fg, 'Meta de agua', '$metaVasos vasos'),
      if (areaVisible(ocultas, AreaMatix.proyectos) && proys.isNotEmpty)
        (
          AreaMatix.proyectos.fg,
          'Proyecto foco',
          proyectoFoco(proys, ref.watch(focoProvider))!.nombre,
        ),
    ];
    final f = DateFormat("EEEE d · ", 'es').format(l) + horaCorta(ahora);

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
          children: [
            Row(
              children: [
                const MatixPersonaje(gesto: GestoMatix.feliz, size: 64),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        f[0].toUpperCase() + f.substring(1),
                        style: TextStyle(
                          fontSize: 13,
                          color: MatixColors.muted,
                        ),
                      ),
                      Text(
                        'Buenos días, Gian',
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w700,
                          color: MatixColors.text,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AreaMatix.matix.fg,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                parrafo,
                style: const TextStyle(
                  fontSize: 16,
                  height: 1.45,
                  color: Colors.white,
                ),
              ),
            ),
            const SizedBox(height: 14),
            Container(
              decoration: BoxDecoration(
                color: MatixColors.card,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: MatixColors.hairline),
              ),
              child: Column(
                children: [
                  for (final (c, t, v) in filas)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              color: c,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Text(
                            t,
                            style: TextStyle(
                              fontSize: 15,
                              color: MatixColors.text,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              v,
                              textAlign: TextAlign.end,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 14,
                                color: MatixColors.muted,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            if (ayer > 0) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: AreaMatix.matix.bg,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  ayer == 1
                      ? 'Ayer cerraste 1 tarea. Hoy vamos por más.'
                      : 'Ayer cerraste $ayer tareas. Hoy vamos por más.',
                  style: TextStyle(fontSize: 14, color: MatixColors.text),
                ),
              ),
            ],
            const SizedBox(height: 24),
            SizedBox(
              height: 52,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: MatixColors.text,
                  foregroundColor: MatixColors.card,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  textStyle: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                onPressed: () {
                  ref.read(pestanaProvider.notifier).state = Pestana.hoy;
                  Navigator.of(context).maybePop();
                },
                child: const Text('Empezar el día'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
