import '../../../widgets/estados.dart';
import 'dart:async';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/notificaciones_service.dart'
    show notificacionesServiceProvider;
import '../../../core/movimiento.dart';
import '../../../core/undo_snackbar.dart';
import '../application/recordatorios_nutricion.dart' show avisarPesoHecho;
import '../../../theme/matix_colors.dart';
import '../../../widgets/pantalla_scroll.dart';
import '../domain/meta_peso.dart';
import '../domain/motivo_error.dart';
import '../domain/perfil.dart';
import '../domain/peso.dart';
import '../domain/registro.dart';
import '../providers/nutricion_providers.dart';
import 'widgets_nutricion.dart';
import '../../../core/formatos.dart';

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
          loading: () => const Padding(
            padding: EdgeInsets.only(top: 16),
            child: SizedBox(
              height: 4 * 84 + 16,
              child: Esqueleto(filas: 4, alto: 72),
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
      content: Row(
        children: [
          IconButton(
            tooltip: 'Menos 0,1 kg',
            icon: const Icon(Icons.remove_circle_outline),
            onPressed: () => _sumar(ctrl, -0.1),
          ),
          Expanded(
            child: TextField(
              controller: ctrl,
              autofocus: pesos.isEmpty,
              textAlign: TextAlign.center,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(suffixText: 'kg'),
            ),
          ),
          IconButton(
            tooltip: 'Más 0,1 kg',
            icon: const Icon(Icons.add_circle_outline),
            onPressed: () => _sumar(ctrl, 0.1),
          ),
        ],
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
    unawaited(avisarPesoHecho(ref.read(notificacionesServiceProvider)));
    if (!context.mounted) return;
    mostrarSnackbarDeshacer(
      context,
      mensaje: 'Peso guardado: ${numeroMatix(kg, hastaDecimales: 1)} kg',
      onUndo: (app) async {
        if (anterior != null) {
          await repo.guardarPeso(hoy, anterior.kg);
        } else {
          await repo.borrarPeso(hoy);
        }
        app.invalidate(pesosProvider);
      },
    );
  } catch (e) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('No pude guardar el peso. ${motivoError(e)}')),
    );
  }
}

/// −/+ 0,1 kg sobre lo escrito (prellenado con el último peso): así casi
/// siempre basta un toque y Guardar.
void _sumar(TextEditingController c, double delta) {
  final v = double.tryParse(c.text.replaceAll(',', '.'));
  if (v == null) return;
  c.text = (v + delta).toStringAsFixed(1);
}

/// "Meta 72 kg · a tu ritmo actual llegas hacia el 1 mar 2027".
String textoProyeccion({
  required double tendencia,
  required double? pesoMeta,
  required double? ritmo,
  required DateTime hoy,
}) {
  if (pesoMeta == null) {
    return 'Pon tu peso meta en Perfil y metas y te digo cuándo llegas.';
  }
  final meta = 'Meta ${numeroMatix(pesoMeta, hastaDecimales: 1)} kg';
  if ((pesoMeta - tendencia).abs() < 0.5) return '$meta · ya estás ahí.';
  if (ritmo == null) {
    return '$meta · con una semana más de pesos te digo cuándo llegas.';
  }
  final f = llegadaAlRitmoActual(
    pesoActual: tendencia,
    pesoMeta: pesoMeta,
    ritmoKgSemana: ritmo,
    hoy: hoy,
  );
  if (f == null) {
    return '$meta · a tu ritmo actual todavía no te acercas: revisa tu '
        'meta del día en Perfil y metas.';
  }
  return '$meta · a tu ritmo actual llegas hacia el ${fechaCorta(f)}.';
}

class _ConPesos extends ConsumerWidget {
  const _ConPesos({required this.pesos});
  final List<RegistroPeso> pesos;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tendencia = tendenciaPeso(pesos);
    final ritmo = ritmoSemanal(pesos);
    final ultimo = pesos.first;
    final fmt = DateFormat('EEE d MMM', 'es');
    final perfil = ref.watch(perfilNutricionProvider).valueOrNull;
    final pesoMeta = perfil?.pesoMetaKg;
    // Verde si vas en la dirección de tu objetivo; ámbar si no.
    final buenRumbo = switch (perfil?.objetivo ?? Objetivo.ganar) {
      Objetivo.ganar => (ritmo ?? 0) > 0,
      Objetivo.bajar => (ritmo ?? 0) < 0,
      Objetivo.mantener => (ritmo ?? 0).abs() < 0.2,
    };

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
                      '${numeroMatix(tendencia.last.kg, hastaDecimales: 1)} kg',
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
                        : '${ritmo >= 0 ? '+' : ''}${numeroMatix(ritmo, hastaDecimales: 2)} kg/sem',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: ritmo == null
                          ? MatixColors.muted
                          : (buenRumbo ? MatixColors.green : MatixColors.amber),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Text(
          textoProyeccion(
            tendencia: tendencia.last.kg,
            pesoMeta: pesoMeta,
            ritmo: ritmo,
            hoy: hoyLima(),
          ),
          style: TextStyle(fontSize: 13, color: MatixColors.muted, height: 1.3),
        ),
        if (pesos.length >= 2) ...[
          const SizedBox(height: 12),
          TarjetaNutri(
            child: SizedBox(
              height: 200,
              child: _Grafico(
                pesos: pesos,
                tendencia: tendencia,
                pesoMeta: pesoMeta,
                llegada: _llegadaParaGrafico(
                  tendencia: tendencia.last.kg,
                  pesoMeta: pesoMeta,
                  ritmo: ritmo,
                  perfil: perfil,
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              'Los puntos son cada pesada; la línea es tu tendencia (media '
              'móvil), que no se deja engañar por un día de más agua o sal.',
              style: TextStyle(fontSize: 11, color: MatixColors.muted),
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
            title: Text('${numeroMatix(p.kg, hastaDecimales: 1)} kg'),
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

/// Hasta dónde dibujar la proyección punteada: a tu ritmo actual si vas hacia
/// la meta; si no, al ritmo sano del plan. null si no hay meta o queda a más
/// de un año (no se lee bien en el gráfico).
DateTime? _llegadaParaGrafico({
  required double tendencia,
  required double? pesoMeta,
  required double? ritmo,
  required PerfilNutricion? perfil,
}) {
  if (pesoMeta == null || (pesoMeta - tendencia).abs() < 0.5) return null;
  final hoy = hoyLima();
  final f =
      llegadaAlRitmoActual(
        pesoActual: tendencia,
        pesoMeta: pesoMeta,
        ritmoKgSemana: ritmo,
        hoy: hoy,
      ) ??
      planMetaPeso(
        pesoActual: tendencia,
        pesoMeta: pesoMeta,
        fechaMeta: perfil?.fechaMeta,
        hoy: hoy,
        sexo: perfil?.sexo,
      ).llegada;
  if (f == null || f.difference(hoy).inDays > 365) return null;
  return f;
}

/// Pesadas (puntos), tendencia (línea que se dibuja al entrar), la meta
/// (línea verde) y la proyección punteada hasta la meta.
class _Grafico extends StatelessWidget {
  const _Grafico({
    required this.pesos,
    required this.tendencia,
    this.pesoMeta,
    this.llegada,
  });
  final List<RegistroPeso> pesos;
  final List<({DateTime fecha, double kg})> tendencia;
  final double? pesoMeta;
  final DateTime? llegada;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: duracionMov(context, MovMatix.larga * 2),
      curve: MovMatix.curva,
      builder: (context, v, _) => _dibujar(v),
    );
  }

  /// [avance] de 0 a 1: cuánto de la tendencia ya se dibujó; la proyección
  /// aparece al final.
  Widget _dibujar(double avance) {
    final base = tendencia.first.fecha;
    double x(DateTime f) => f.difference(base).inDays.toDouble();
    final visibles = (tendencia.length * avance).ceil().clamp(
      2,
      tendencia.length,
    );
    final meta = pesoMeta;
    final fin = llegada;
    final kgs = [
      ...pesos.map((p) => p.kg),
      ...tendencia.map((t) => t.kg),
      ?meta,
    ];
    final minY = (kgs.reduce((a, b) => a < b ? a : b) - 1).floorToDouble();
    final maxY = (kgs.reduce((a, b) => a > b ? a : b) + 1).ceilToDouble();

    return LineChart(
      LineChartData(
        minY: minY,
        maxY: maxY,
        gridData: const FlGridData(show: false),
        extraLinesData: ExtraLinesData(
          horizontalLines: [
            if (meta != null)
              HorizontalLine(
                y: meta,
                color: MatixColors.green,
                strokeWidth: 1.5,
                dashArray: [6, 4],
              ),
          ],
        ),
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
            spots: [
              for (final t in tendencia.take(visibles))
                FlSpot(x(t.fecha), t.kg),
            ],
            isCurved: true,
            barWidth: 3,
            color: MatixColors.accent,
            dotData: const FlDotData(show: false),
          ),
          if (meta != null && fin != null && avance >= 1)
            LineChartBarData(
              spots: [
                FlSpot(x(tendencia.last.fecha), tendencia.last.kg),
                FlSpot(x(fin), meta),
              ],
              barWidth: 2,
              color: MatixColors.green,
              dashArray: [5, 5],
              dotData: FlDotData(
                checkToShowDot: (s, _) => s.y == meta,
                getDotPainter: (_, _, _, _) => FlDotCirclePainter(
                  radius: 4,
                  color: MatixColors.green,
                  strokeWidth: 0,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
