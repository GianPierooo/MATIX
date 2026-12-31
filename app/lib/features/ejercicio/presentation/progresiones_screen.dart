import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../cuerpo/presentation/piezas_cuerpo.dart' show finDeLista;
import '../../../core/movimiento.dart';
import '../../../theme/matix_colors.dart';
import '../../../widgets/animados.dart';
import '../../../widgets/estados.dart';
import '../domain/historial.dart';
import '../domain/progresiones.dart';
import '../providers/ejercicio_providers.dart';
import 'widgets_entreno.dart';

/// Progresiones de calistenia: en qué nivel vas de cada una y qué sigue.
class ProgresionesScreen extends ConsumerWidget {
  const ProgresionesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final niveles = ref.watch(nivelesProvider);
    final cfg = ref.watch(configEjercicioProvider).valueOrNull;
    final recs = records(ref.watch(sesionesProvider).valueOrNull ?? const []);
    return Scaffold(
      appBar: AppBar(title: const Text('Progresiones')),
      body: niveles.when(
        loading: () => const Esqueleto(filas: 6),
        error: (e, _) =>
            EstadoError(onReintentar: () => ref.invalidate(nivelesProvider)),
        data: (nv) => ListView(
          padding: EdgeInsets.fromLTRB(16, 8, 16, finDeLista(context)),
          children: [
            if (cfg?.objetivo != null || cfg?.nivelTexto != null)
              TarjetaEntreno(
                color: fondoEntreno,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (cfg?.nivelTexto != null)
                      Text('Dónde vas: ${cfg!.nivelTexto}'),
                    if (cfg?.objetivo != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        'A dónde vas: ${cfg!.objetivo}',
                        style: TextStyle(color: MatixColors.muted),
                      ),
                    ],
                  ],
                ),
              ),
            const SizedBox(height: 8),
            Text(
              'Toca la variante en la que estás. Cuando cumplas la meta en '
              'todas las series, al final del entreno te sugiero subir.',
              style: TextStyle(color: MatixColors.muted),
            ),
            for (final (i, p) in progresiones.indexed)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Aparecer(
                  orden: i,
                  child: _TarjetaProgresion(
                    p: p,
                    nivel: nv[p.clave],
                    record: recs[p.nivel(nv[p.clave] ?? 0).nombre],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _TarjetaProgresion extends ConsumerWidget {
  const _TarjetaProgresion({required this.p, required this.nivel, this.record});
  final Progresion p;
  final int? nivel;
  final Record? record;

  Future<void> _poner(BuildContext context, WidgetRef ref, int i) async {
    Tacto.ligero();
    try {
      await ref.read(ejercicioRepoProvider).ponerNivel(p.clave, i);
      ref.invalidate(nivelesProvider);
    } catch (e) {
      if (context.mounted) avisarError(context, e);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final actual = nivel;
    return TarjetaEntreno(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  p.nombre,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                    color: MatixColors.text,
                  ),
                ),
              ),
              if (actual != null)
                Pildora('Nivel ${actual + 1} de ${p.niveles.length}'),
            ],
          ),
          if (actual != null) ...[
            const SizedBox(height: 8),
            BarraAnimada(
              valor: (actual + 1) / p.niveles.length,
              color: colorEntreno,
              alto: 6,
            ),
            const SizedBox(height: 6),
            Text(
              actual >= p.ultimo
                  ? 'Llegaste al último nivel. A sumarle calidad o lastre.'
                  : 'Meta para subir: ${p.nivel(actual).metaTexto} en ${p.nivel(actual).nombre}.'
                        '${record?.texto.isNotEmpty == true ? ' Tu mejor: ${record!.texto}.' : ''}',
              style: TextStyle(fontSize: 12, color: MatixColors.muted),
            ),
          ],
          const SizedBox(height: 8),
          for (final (i, n) in p.niveles.indexed)
            InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => _poner(context, ref, i),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
                child: Row(
                  children: [
                    Icon(
                      actual == null
                          ? Icons.radio_button_unchecked
                          : i < actual
                          ? Icons.check_circle
                          : i == actual
                          ? Icons.radio_button_checked
                          : Icons.radio_button_unchecked,
                      size: 20,
                      color: actual != null && i <= actual
                          ? colorEntreno
                          : MatixColors.muted,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        n.nombre,
                        style: TextStyle(
                          fontWeight: i == actual
                              ? FontWeight.w700
                              : FontWeight.w400,
                          color: MatixColors.text,
                        ),
                      ),
                    ),
                    Text(
                      n.metaTexto,
                      style: TextStyle(fontSize: 12, color: MatixColors.muted),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
