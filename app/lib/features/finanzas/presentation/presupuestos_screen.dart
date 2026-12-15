import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/movimiento.dart' show Aparecer, Tacto;
import '../../../theme/matix_colors.dart';
import '../../../widgets/animados.dart';
import '../../../widgets/estados.dart';
import '../../../theme/matix_spacing.dart';
import '../domain/movimiento.dart';
import '../domain/planificacion.dart';
import '../providers/movimientos_providers.dart';
import 'captura_rapida_finanzas.dart' show hoyLima;
import 'formato_finanzas.dart';
import 'iconos_finanzas.dart';
import 'selector_categoria.dart';
import '../domain/captura_rapida.dart' show montoDeCampo;

/// Presupuestos por categoría (bloque C): cuánto llevas, cuánto te queda por
/// día y si vas más rápido de la cuenta.
class PresupuestosScreen extends ConsumerWidget {
  const PresupuestosScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(presupuestosProvider);
    final movs = ref.watch(movimientosListProvider).valueOrNull ?? const [];
    final arbol = ref.watch(arbolCategoriasProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Presupuestos')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => editarPresupuesto(context, ref),
        icon: const Icon(Icons.add),
        label: const Text('Nuevo'),
      ),
      body: async.when(
        loading: () => const Esqueleto(filas: 4, alto: 72),
        error: (_, _) => EstadoError(
          texto: 'No pude cargar tus presupuestos. Revisa tu internet.',
          onReintentar: () => ref.invalidate(presupuestosProvider),
        ),
        data: (lista) {
          if (lista.isEmpty) {
            return EstadoVacio(
              texto: 'Ponle un tope al mes a lo que más se te va (comida, '
                  'taxis, salidas). Te digo cuánto te queda por día y te '
                  'aviso al 80 %.',
              accion: 'Poner mi primer tope',
              onAccion: () => editarPresupuesto(context, ref),
            );
          }
          final avances = [
            for (final p in lista) avancePresupuesto(p, movs, arbol, hoyLima()),
          ]..sort((a, b) => b.fraccion.compareTo(a.fraccion));
          return ListView(
            padding: const EdgeInsets.fromLTRB(
                MatixSpacing.xl, MatixSpacing.l, MatixSpacing.xl, 96),
            children: [
              for (final (i, a) in avances.indexed)
                Aparecer(
                  orden: i,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: BarraPresupuesto(
                      avance: a,
                      onTap: () => editarPresupuesto(context, ref, actual: a.presupuesto),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

Color colorNivel(NivelPresupuesto n) => switch (n) {
  NivelPresupuesto.bien => MatixColors.green,
  NivelPresupuesto.alerta => MatixColors.amber,
  NivelPresupuesto.excedido => MatixColors.red,
};

class BarraPresupuesto extends ConsumerWidget {
  const BarraPresupuesto({super.key, required this.avance, this.onTap});
  final AvancePresupuesto avance;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final a = avance;
    final arbol = ref.watch(arbolCategoriasProvider);
    final cat = arbol.porId(a.presupuesto.categoriaId);
    final color = colorNivel(a.nivel);
    final detalle = a.restante < 0
        ? 'Te pasaste por ${montoSoles(-a.restante)}'
        : a.adelantado
        ? 'Quedan ${montoSoles(a.restante)}: ${montoSoles(a.porDia)} por día. Vas rápido.'
        : 'Quedan ${montoSoles(a.restante)}: ${montoSoles(a.porDia)} por día';
    return Material(
      color: MatixColors.card,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap == null
            ? null
            : () {
                Tacto.ligero();
                onTap!();
              },
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(iconoCategoria(cat?.icono ?? arbol.principalDe(cat?.id)?.icono),
                      size: 18, color: MatixColors.muted),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${arbol.nombreCompleto(cat?.id).isEmpty ? 'Categoría' : arbol.nombreCompleto(cat?.id)}'
                      '${a.presupuesto.semanal ? ' (semana)' : ''}',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                  Text(
                    '${montoSoles(a.gastado)} / ${montoSoles(a.monto)}',
                    style: TextStyle(fontSize: 12.5, color: MatixColors.muted),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Stack(
                children: [
                  BarraAnimada(
                    valor: a.fraccion,
                    color: color,
                    fondo: MatixColors.hairline,
                    alto: 8,
                    alerta: a.fraccion >= 1,
                  ),
                  // Marca de «dónde deberías ir hoy» si gastas parejo.
                  Positioned.fill(
                    child: FractionallySizedBox(
                      alignment: Alignment.centerLeft,
                      widthFactor: (a.diaActual / a.diasTotales).clamp(0, 1).toDouble(),
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: Container(width: 2, height: 12, color: MatixColors.text),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(detalle, style: TextStyle(fontSize: 12, color: color)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Crear o editar un presupuesto (categoría + monto + periodo).
Future<void> editarPresupuesto(
  BuildContext context,
  WidgetRef ref, {
  Presupuesto? actual,
}) async {
  final arbol = ref.read(arbolCategoriasProvider);
  String? categoriaId = actual?.categoriaId;
  if (categoriaId == null) {
    categoriaId = await elegirCategoria(context, arbol: arbol, tipo: TipoMovimiento.gasto);
    if (categoriaId == null || !context.mounted) return;
  }
  final ctrl = TextEditingController(text: actual?.monto.toStringAsFixed(0) ?? '');
  var semanal = actual?.semanal ?? false;
  final resultado = await showDialog<String>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => AlertDialog(
        title: Text('Presupuesto de ${arbol.nombreCompleto(categoriaId)}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: ctrl,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
              decoration: const InputDecoration(prefixText: 'S/ ', labelText: 'Tope'),
            ),
            const SizedBox(height: 8),
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: false, label: Text('Al mes')),
                ButtonSegment(value: true, label: Text('A la semana')),
              ],
              selected: {semanal},
              onSelectionChanged: (s) => set(() => semanal = s.first),
            ),
          ],
        ),
        actions: [
          if (actual != null)
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'borrar'),
              child: Text('Quitar', style: TextStyle(color: MatixColors.red)),
            ),
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, 'guardar'),
            child: const Text('Guardar'),
          ),
        ],
      ),
    ),
  );
  final texto = ctrl.text;
  if (resultado == null || !context.mounted) return;
  final repo = ref.read(planificacionRepoProvider);
  final messenger = ScaffoldMessenger.of(context);
  try {
    if (resultado == 'borrar') {
      await repo.borrarPresupuesto(actual!.id);
    } else {
      final monto = montoDeCampo(texto);
      if (monto == null) {
        messenger.showSnackBar(const SnackBar(content: Text('Pon un monto mayor que 0.')));
        return;
      }
      await repo.guardarPresupuesto(
        id: actual?.id,
        categoriaId: categoriaId,
        monto: monto,
        semanal: semanal,
      );
    }
    ref.invalidate(presupuestosProvider);
  } catch (_) {
    messenger.showSnackBar(const SnackBar(content: Text('No pude guardarlo. Revisa tu internet.')));
  }
}

/// Resumen para Finanzas: los presupuestos más apretados (máx. 3).
class PresupuestosCard extends ConsumerWidget {
  const PresupuestosCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lista = ref.watch(presupuestosProvider).valueOrNull ?? const <Presupuesto>[];
    if (lista.isEmpty) return const SizedBox.shrink();
    final movs = ref.watch(movimientosListProvider).valueOrNull ?? const <Movimiento>[];
    final arbol = ref.watch(arbolCategoriasProvider);
    final avances = [
      for (final p in lista) avancePresupuesto(p, movs, arbol, hoyLima()),
    ]..sort((a, b) => b.fraccion.compareTo(a.fraccion));
    void abrir() => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const PresupuestosScreen()),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text('Presupuestos',
                style: TextStyle(fontSize: 12, color: MatixColors.muted)),
            const Spacer(),
            TextButton(onPressed: abrir, child: const Text('Ver todos')),
          ],
        ),
        for (final a in avances.take(3))
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: BarraPresupuesto(avance: a, onTap: abrir),
          ),
      ],
    );
  }
}
