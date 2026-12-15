import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/movimiento.dart' show duracionMov;

import '../../../theme/matix_colors.dart';
import '../domain/movimiento.dart';
import '../domain/planificacion.dart';
import '../providers/movimientos_providers.dart';
import 'captura_rapida_finanzas.dart' show hoyLima;
import 'formato_finanzas.dart';
import '../domain/captura_rapida.dart' show montoDeCampo;

/// Color de la barra para una fracción del tope: verde hasta 80 %, ámbar
/// hasta 100 %, rojo pasado el tope. Puro para que la barra cambie de color
/// mientras se llena.
Color colorDeFraccion(double f) => f >= 1
    ? MatixColors.red
    : f >= 0.8
    ? MatixColors.amber
    : MatixColors.green;

/// Lo primero que ves en Finanzas: cuánto llevas gastado este mes y, si te
/// pusiste un tope, una barra que se llena y cambia de color (verde, ámbar al
/// 80 %, rojo al pasarte). Tocarla pone o cambia el tope.
class ResumenTopeMesCard extends ConsumerWidget {
  const ResumenTopeMesCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final movs =
        ref.watch(movimientosListProvider).valueOrNull ?? const <Movimiento>[];
    final tope = ref.watch(topeMesProvider).valueOrNull;
    final arbol = ref.watch(arbolCategoriasProvider);
    final hoy = hoyLima();
    final gastado = resumenDeMes(movs, hoy.year, hoy.month).gastos;
    final avance = tope == null
        ? null
        : avancePresupuesto(tope, movs, arbol, hoy);

    final String detalle;
    final Color colorDetalle;
    if (avance == null) {
      detalle = 'Ponte un tope y te aviso al 80 % y al pasarte.';
      colorDetalle = MatixColors.muted;
    } else if (avance.restante < 0) {
      detalle = 'Te pasaste por ${montoSoles(-avance.restante)}.';
      colorDetalle = MatixColors.red;
    } else {
      detalle =
          'Te quedan ${montoSoles(avance.restante)}, unos '
          '${montoSoles(avance.porDia)} por día.';
      colorDetalle = avance.nivel == NivelPresupuesto.bien
          ? MatixColors.muted
          : MatixColors.amber;
    }

    return Semantics(
      button: true,
      label: avance == null
          ? 'Este mes gastaste ${montoSoles(gastado)}. Ponte un tope.'
          : 'Este mes gastaste ${montoSoles(gastado)} de '
                '${montoSoles(avance.monto)}. $detalle',
      child: Material(
        color: MatixColors.card,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => editarTopeMes(context, ref, actual: tope?.monto),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Este mes gastaste',
                  style: TextStyle(fontSize: 12, color: MatixColors.muted),
                ),
                const SizedBox(height: 2),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    // El número sube contando cuando cambia.
                    TweenAnimationBuilder<double>(
                      tween: Tween(end: gastado),
                      duration: duracionMov(context, const Duration(milliseconds: 600)),
                      curve: Curves.easeOutCubic,
                      builder: (_, v, _) => Text(
                        montoSoles(v),
                        style: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w800,
                          color: MatixColors.text,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    if (avance != null)
                      Text(
                        'de ${montoSoles(avance.monto)}',
                        style: TextStyle(
                          fontSize: 14,
                          color: MatixColors.muted,
                        ),
                      ),
                    const Spacer(),
                    if (avance == null)
                      Text(
                        'Ponte un tope',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: MatixColors.accent,
                        ),
                      )
                    else
                      Text(
                        '${(avance.fraccion * 100).round()} %',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: colorDeFraccion(avance.fraccion),
                        ),
                      ),
                  ],
                ),
                if (avance != null) ...[
                  const SizedBox(height: 10),
                  _BarraAnimada(fraccion: avance.fraccion),
                ],
                const SizedBox(height: 8),
                Text(
                  detalle,
                  style: TextStyle(fontSize: 12.5, color: colorDetalle),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Barra que se llena desde donde estaba hasta [fraccion] y va cambiando de
/// color en el camino (verde → ámbar → rojo).
class _BarraAnimada extends StatelessWidget {
  const _BarraAnimada({required this.fraccion});
  final double fraccion;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(end: fraccion),
      duration: duracionMov(context, const Duration(milliseconds: 700)),
      curve: Curves.easeOutCubic,
      builder: (_, f, _) => ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: LinearProgressIndicator(
          value: f.clamp(0, 1).toDouble(),
          minHeight: 10,
          color: colorDeFraccion(f),
          backgroundColor: MatixColors.hairline,
        ),
      ),
    );
  }
}

/// Pone, cambia o quita el tope del mes.
Future<void> editarTopeMes(
  BuildContext context,
  WidgetRef ref, {
  double? actual,
}) async {
  final ctrl = TextEditingController(
    text: actual == null ? '' : actual.toStringAsFixed(0),
  );
  final messenger = ScaffoldMessenger.of(context);
  // null = cancelar; -1 = quitar; >0 = nuevo tope.
  final r = await showDialog<double>(
    context: context,
    builder: (ctx) {
      void listo() {
        final v = montoDeCampo(ctrl.text);
        if (v != null) Navigator.pop(ctx, v);
      }

      return AlertDialog(
        title: const Text('Tu tope del mes'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Cuánto quieres gastar como máximo este mes, en todo. '
              'Te aviso al llegar al 80 % y si te pasas.',
              style: TextStyle(fontSize: 13, color: MatixColors.muted),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
              ],
              decoration: const InputDecoration(prefixText: 'S/ '),
              onSubmitted: (_) => listo(),
            ),
          ],
        ),
        actions: [
          if (actual != null)
            TextButton(
              onPressed: () => Navigator.pop(ctx, -1),
              child: Text('Quitar', style: TextStyle(color: MatixColors.red)),
            ),
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          FilledButton(onPressed: listo, child: const Text('Guardar')),
        ],
      );
    },
  );
  ctrl.dispose();
  if (r == null) return;
  try {
    await ref.read(planificacionRepoProvider).guardarTopeMes(r < 0 ? null : r);
    ref.invalidate(topeMesProvider);
  } catch (_) {
    messenger.showSnackBar(
      const SnackBar(
        content: Text('No pude guardar el tope. Revisa tu internet.'),
      ),
    );
  }
}
