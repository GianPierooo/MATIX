import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../theme/area_colors.dart';
import '../../../theme/matix_colors.dart';
import '../domain/motivacion.dart';
import '../providers/porques_providers.dart';
import 'mis_porques_screen.dart';

/// "Tus porqués" dentro de una meta: los ligados a ella y, en las de plata,
/// también los que son sobre la plata. Con un toque se anota otro ya ligado.
///
/// En una meta general: `PorquesLigados(metaId: id)`.
/// En una meta de compra de Plata: `PorquesLigados(finMetaId: id)`.
class PorquesLigados extends ConsumerWidget {
  const PorquesLigados({super.key, this.metaId, this.finMetaId})
    : assert(metaId != null || finMetaId != null);

  final String? metaId;
  final String? finMetaId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final esPlata = finMetaId != null;
    final lista = esPlata
        ? ref.watch(porquesDeMetaPlataProvider(finMetaId!))
        : ref.watch(porquesDeMetaProvider(metaId!));
    final morado = AreaMatix.matix.fg;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'TUS PORQUÉS',
                style: TextStyle(
                  fontSize: 12,
                  letterSpacing: 0.6,
                  fontWeight: FontWeight.w600,
                  color: MatixColors.muted,
                ),
              ),
            ),
            TextButton.icon(
              key: const Key('porques-ligados-anotar'),
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                foregroundColor: morado,
              ),
              onPressed: () => editarPorque(
                context,
                metaId: metaId,
                finMetaId: finMetaId,
                sobrePlataInicial: esPlata,
              ),
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Anotar'),
            ),
          ],
        ),
        if (lista.isEmpty)
          Text(
            esPlata
                ? 'Escribe por qué quieres esta plata. Te lo muestro cuando '
                      'cueste apartar.'
                : 'Escribe por qué te importa esta meta.',
            style: TextStyle(fontSize: 13, color: MatixColors.muted),
          )
        else
          for (final Porque p in lista)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: FilaPorque(porque: p, borrable: false),
            ),
      ],
    );
  }
}
