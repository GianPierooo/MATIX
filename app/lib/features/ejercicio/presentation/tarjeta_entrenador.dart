import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/comandos/fechas_es.dart' show ahoraLima;
import '../../../core/formatos.dart';
import '../../../theme/matix_colors.dart';
import '../../../widgets/animados.dart';
import '../domain/entrenador.dart';
import '../domain/plan_semanal.dart';
import '../providers/ejercicio_providers.dart';
import 'widgets_entreno.dart';

/// Solo cuando hay algo que decidir: toca semana suave o te estancaste. Lo
/// del sueño y las series ya lo tiene en cuenta la propuesta de hoy.
class TarjetaEntrenador extends ConsumerWidget {
  const TarjetaEntrenador({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sesiones = ref.watch(sesionesProvider).valueOrNull ?? const [];
    final dias = ref.watch(diasEntrenadosProvider).valueOrNull ?? const {};
    final cfg = ref.watch(configEjercicioProvider).valueOrNull;
    final suave = ref.watch(semanaSuaveProvider).valueOrNull ?? false;
    final ahora = ahoraLima();
    final descarga = sugerirDescarga(
      dias: dias,
      sesiones: sesiones,
      hoyLima: ahora,
      semanaSuave: cfg?.semanaSuave,
    );
    final est = estancados(sesiones);
    final filas = <Widget>[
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

    if (filas.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: TarjetaEntreno(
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
          ],
        ),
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

/// Series por músculo esta semana (10 a 20 es lo que más rinde): el detalle
/// para quien lo quiera, en el historial.
class SeriesPorMusculo extends ConsumerWidget {
  const SeriesPorMusculo({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final musculos = seriesPorMusculo(
      ref.watch(sesionesProvider).valueOrNull ?? const [],
      ahoraLima(),
    );
    if (!musculos.values.any((v) => v > 0)) return const SizedBox.shrink();
    return TarjetaEntreno(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Series por músculo esta semana (meta '
            '${rangoSeriesSemana.min}-${rangoSeriesSemana.max})',
            style: TextStyle(fontSize: 13, color: MatixColors.muted),
          ),
          const SizedBox(height: 6),
          for (final m in Musculo.values) _BarraMusculo(m, musculos[m]!),
        ],
      ),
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
    final txt = numeroMatix(series, hastaDecimales: 1);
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
