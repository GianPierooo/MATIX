import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/comandos/fechas_es.dart' show ahoraLima;
import '../../../theme/matix_colors.dart';
import '../../../widgets/animados.dart';
import '../domain/entrenador.dart';
import '../domain/entreno_hoy.dart';
import '../domain/plan_semanal.dart';
import '../providers/ejercicio_providers.dart';
import 'entreno_screen.dart';
import 'widgets_entreno.dart';

/// "Tu entrenador": lo que un coach te diría hoy, sin preguntarte nada.
/// Con lo que dormiste, si toca semana suave, qué se estancó y cuántas
/// series lleva cada músculo esta semana (10 a 20 es lo que más rinde).
class TarjetaEntrenador extends ConsumerWidget {
  const TarjetaEntrenador({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sesiones = ref.watch(sesionesProvider).valueOrNull ?? const [];
    final dias = ref.watch(diasEntrenadosProvider).valueOrNull ?? const {};
    final cfg = ref.watch(configEjercicioProvider).valueOrNull;
    final suave = ref.watch(semanaSuaveProvider).valueOrNull ?? false;
    final sueno = ref.watch(suenoAnocheProvider).valueOrNull;
    final hoy = ref.watch(entrenoDeHoyProvider).valueOrNull;
    final ahora = ahoraLima();
    final listo = listoParaEntrenar(sueno);
    final descarga = sugerirDescarga(
      dias: dias,
      sesiones: sesiones,
      hoyLima: ahora,
      semanaSuave: cfg?.semanaSuave,
    );
    final est = estancados(sesiones);
    final musculos = seriesPorMusculo(sesiones, ahora);
    final hayMusculos = musculos.values.any((v) => v > 0);
    final pendiente = hoy?.pendiente == true && hoy?.tipo != TipoEntreno.box;

    final filas = <Widget>[
      if (listo != null)
        _Linea(
          icono: Icons.bedtime_outlined,
          texto: listo.texto,
          accion: pendiente && listo.disposicion == Disposicion.ligera
              ? 'Hacer versión ligera'
              : null,
          onAccion: () =>
              empezarLoDeHoy(context, ref, modo: ModoEntreno.ligera),
        ),
      if (suave)
        _Linea(
          icono: Icons.spa_outlined,
          texto:
              'Semana suave: tus rutinas salen con la mitad de series. Sin '
              'fallo, técnica limpia.',
          accion: 'Volver a normal',
          onAccion: () => _ponerSuave(context, ref, null),
        )
      else if (descarga != null)
        _Linea(
          icono: Icons.battery_charging_full_rounded,
          texto: descarga.motivo,
          accion: 'Activar semana suave',
          onAccion: () => _ponerSuave(context, ref, lunesDe(diaDe(ahora))),
        ),
      if (est.isNotEmpty && descarga == null && !suave)
        _Linea(
          icono: Icons.trending_flat_rounded,
          texto:
              '3 sesiones sin mejorar en ${est.take(2).join(' y ')}. Prueba '
              'otro rango de reps, más descanso o la variante de al lado.',
        ),
    ];

    if (filas.isEmpty && !hayMusculos) return const SizedBox.shrink();
    return TarjetaEntreno(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Tu entrenador',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: MatixColors.text,
            ),
          ),
          for (final f in filas) ...[const SizedBox(height: 10), f],
          if (hayMusculos) ...[
            const SizedBox(height: 12),
            Text(
              'Series por músculo esta semana (meta '
              '${rangoSeriesSemana.min}-${rangoSeriesSemana.max})',
              style: TextStyle(fontSize: 12, color: MatixColors.muted),
            ),
            const SizedBox(height: 6),
            for (final m in Musculo.values) _BarraMusculo(m, musculos[m]!),
          ],
        ],
      ),
    );
  }

  Future<void> _ponerSuave(
    BuildContext context,
    WidgetRef ref,
    DateTime? lunes,
  ) async {
    try {
      await ref.read(ejercicioRepoProvider).ponerSemanaSuave(lunes);
      ref.invalidate(configEjercicioProvider);
      if (context.mounted) {
        avisar(
          context,
          lunes == null
              ? 'Listo, vuelves a lo normal.'
              : 'Semana suave activada hasta el domingo.',
        );
      }
    } catch (e) {
      if (context.mounted) avisarError(context, e);
    }
  }
}

class _Linea extends StatelessWidget {
  const _Linea({
    required this.icono,
    required this.texto,
    this.accion,
    this.onAccion,
  });
  final IconData icono;
  final String texto;
  final String? accion;
  final VoidCallback? onAccion;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icono, size: 20, color: colorEntreno),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                texto,
                style: TextStyle(fontSize: 13, color: MatixColors.text),
              ),
              if (accion != null)
                TextButton(
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(0, 36),
                    foregroundColor: colorEntreno,
                  ),
                  onPressed: onAccion,
                  child: Text(accion!),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _BarraMusculo extends StatelessWidget {
  const _BarraMusculo(this.m, this.series);
  final Musculo m;
  final double series;

  @override
  Widget build(BuildContext context) {
    final max = rangoSeriesSemana.max.toDouble();
    final enRango = series >= rangoSeriesSemana.min;
    final txt = series == series.roundToDouble()
        ? series.toInt().toString()
        : series.toStringAsFixed(1).replaceAll('.', ',');
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          SizedBox(
            width: 64,
            child: Text(
              m.etiqueta,
              style: TextStyle(fontSize: 12, color: MatixColors.muted),
            ),
          ),
          Expanded(
            child: BarraAnimada(
              valor: (series / max).clamp(0.0, 1.0),
              color: enRango ? MatixColors.green : colorEntreno,
              alto: 6,
            ),
          ),
          SizedBox(
            width: 32,
            child: Text(
              txt,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: MatixColors.text,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
