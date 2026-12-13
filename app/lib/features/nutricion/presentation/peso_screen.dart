import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/undo_snackbar.dart';
import '../../../theme/matix_colors.dart';
import '../../../widgets/pantalla_scroll.dart';
import '../domain/motivo_error.dart';
import '../domain/peso.dart';
import '../domain/registro.dart';
import '../providers/nutricion_providers.dart';
import 'widgets_nutricion.dart';

/// Peso: registrar con un toque (prellenado con el último) y ver la
/// tendencia suavizada.
class PesoScreen extends ConsumerWidget {
  const PesoScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pesosAsync = ref.watch(pesosProvider);
    return PantallaScroll(
      appBar: AppBar(title: const Text('Peso')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => registrarPeso(context, ref),
        icon: const Icon(Icons.add),
        label: const Text('Registrar peso'),
      ),
      onRefresh: () async => ref.invalidate(pesosProvider),
      children: [
        pesosAsync.when(
          loading: () => Padding(
            padding: EdgeInsets.only(top: 80),
            child: Center(
              child: CircularProgressIndicator(color: MatixColors.accent),
            ),
          ),
          error: (e, _) => Padding(
            padding: const EdgeInsets.only(top: 60),
            child: Column(
              children: [
                Text(
                  'No pude cargar tus pesos. ${motivoError(e)}',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: () => ref.invalidate(pesosProvider),
                  child: const Text('Reintentar'),
                ),
              ],
            ),
          ),
          data: (pesos) => pesos.isEmpty
              ? Padding(
                  padding: EdgeInsets.only(top: 80),
                  child: Text(
                    'Aún no registras tu peso. Pésate en la mañana, en ayunas, '
                    'y anótalo aquí. Con eso calculo tu meta real.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: MatixColors.muted, height: 1.4),
                  ),
                )
              : _ConPesos(pesos: pesos),
        ),
      ],
    );
  }
}

/// Diálogo para registrar el peso de hoy (reemplaza si ya había uno hoy).
Future<void> registrarPeso(BuildContext context, WidgetRef ref) async {
  final pesos = ref.read(pesosProvider).valueOrNull ?? const [];
  final ctrl = TextEditingController(
    text: pesos.isEmpty ? '' : pesos.first.kg.toStringAsFixed(1),
  );
  final kg = await showDialog<double>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Peso de hoy'),
      content: TextField(
        controller: ctrl,
        autofocus: true,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: const InputDecoration(suffixText: 'kg'),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () {
            final v = double.tryParse(ctrl.text.replaceAll(',', '.'));
            if (v == null || v <= 20 || v >= 400) return;
            Navigator.pop(ctx, v);
          },
          child: const Text('Guardar'),
        ),
      ],
    ),
  );
  ctrl.dispose();
  if (kg == null) return;
  final hoy = hoyLima();
  final repo = ref.read(nutricionRepoProvider);
  final anterior = pesos.where((p) => p.fecha == hoy).firstOrNull;
  try {
    await repo.guardarPeso(hoy, kg);
    ref.invalidate(pesosProvider);
    if (!context.mounted) return;
    mostrarSnackbarDeshacer(
      context,
      mensaje: 'Peso guardado: ${kg.toStringAsFixed(1)} kg',
      onUndo: () async {
        if (anterior != null) {
          await repo.guardarPeso(hoy, anterior.kg);
        } else {
          await repo.borrarPeso(hoy);
        }
        ref.invalidate(pesosProvider);
      },
    );
  } catch (e) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('No pude guardar el peso. ${motivoError(e)}')),
    );
  }
}

class _ConPesos extends StatelessWidget {
  const _ConPesos({required this.pesos});
  final List<RegistroPeso> pesos;

  @override
  Widget build(BuildContext context) {
    final tendencia = tendenciaPeso(pesos);
    final ritmo = ritmoSemanal(pesos);
    final ultimo = pesos.first;
    final fmt = DateFormat('EEE d MMM', 'es');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TarjetaNutri(
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Tendencia',
                      style: TextStyle(fontSize: 12, color: MatixColors.muted),
                    ),
                    Text(
                      '${tendencia.last.kg.toStringAsFixed(1)} kg',
                      style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    'Ritmo',
                    style: TextStyle(fontSize: 12, color: MatixColors.muted),
                  ),
                  Text(
                    ritmo == null
                        ? 'Falta una semana de datos'
                        : '${ritmo >= 0 ? '+' : ''}${ritmo.toStringAsFixed(2)} kg/sem',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: ritmo == null
                          ? MatixColors.muted
                          : (ritmo > 0 ? MatixColors.green : MatixColors.amber),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (pesos.length >= 2) ...[
          const SizedBox(height: 12),
          TarjetaNutri(
            child: SizedBox(
              height: 200,
              child: _Grafico(pesos: pesos, tendencia: tendencia),
            ),
          ),
        ],
        const SizedBox(height: 16),
        Text(
          'Registros',
          style: TextStyle(fontSize: 12, color: MatixColors.muted),
        ),
        const SizedBox(height: 6),
        for (final p in pesos.take(30))
          ListTile(
            dense: true,
            title: Text('${p.kg.toStringAsFixed(1)} kg'),
            trailing: Text(
              p.fecha == ultimo.fecha && p.fecha == hoyLima()
                  ? 'Hoy'
                  : fmt.format(p.fecha),
              style: TextStyle(color: MatixColors.muted),
            ),
          ),
      ],
    );
  }
}

class _Grafico extends StatelessWidget {
  const _Grafico({required this.pesos, required this.tendencia});
  final List<RegistroPeso> pesos;
  final List<({DateTime fecha, double kg})> tendencia;

  @override
  Widget build(BuildContext context) {
    final base = tendencia.first.fecha;
    double x(DateTime f) => f.difference(base).inDays.toDouble();
    final kgs = [...pesos.map((p) => p.kg), ...tendencia.map((t) => t.kg)];
    final minY = (kgs.reduce((a, b) => a < b ? a : b) - 1).floorToDouble();
    final maxY = (kgs.reduce((a, b) => a > b ? a : b) + 1).ceilToDouble();

    return LineChart(
      LineChartData(
        minY: minY,
        maxY: maxY,
        gridData: const FlGridData(show: false),
        borderData: FlBorderData(show: false),
        titlesData: const FlTitlesData(
          topTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
          bottomTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(showTitles: true, reservedSize: 36),
          ),
        ),
        lineBarsData: [
          LineChartBarData(
            spots: [for (final p in pesos.reversed) FlSpot(x(p.fecha), p.kg)],
            barWidth: 0,
            color: Colors.transparent,
            dotData: FlDotData(
              getDotPainter: (_, _, _, _) => FlDotCirclePainter(
                radius: 3,
                color: MatixColors.muted,
                strokeWidth: 0,
              ),
            ),
          ),
          LineChartBarData(
            spots: [for (final t in tendencia) FlSpot(x(t.fecha), t.kg)],
            isCurved: true,
            barWidth: 3,
            color: MatixColors.accent,
            dotData: const FlDotData(show: false),
          ),
        ],
      ),
    );
  }
}
