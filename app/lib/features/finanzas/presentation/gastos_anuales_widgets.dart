import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/movimiento.dart' show Tacto;
import '../../../theme/matix_spacing.dart';
import '../domain/gastos_anuales.dart';
import '../providers/movimientos_providers.dart';
import '../providers/plata_providers.dart';
import 'coincidencias_widgets.dart';
import 'formato_finanzas.dart';

final _fecha = DateFormat("d 'de' MMM", 'es');

/// «Gastos grandes del año»: lo que llega de golpe, repartido al mes. Un
/// toque crea la meta para juntarlo.
class GastosAnualesCard extends ConsumerWidget {
  const GastosAnualesCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lista = ref.watch(gastosAnualesProvider);
    if (lista.isEmpty) return const SizedBox.shrink();
    final e = EstiloPlata(false);
    final total = cuotaMensualTotal(lista);
    return MarcoPlata(
      oscuro: false,
      titulo: 'Gastos grandes del año',
      children: [
        if (total > 0)
          Text(
            'Para que no te agarren de sorpresa, aparta '
            '${montoSoles(total)} al mes.',
            style: TextStyle(fontSize: 13, color: e.suave),
          ),
        for (final g in lista.take(5)) ...[
          const SizedBox(height: MatixSpacing.m),
          Row(
            children: [
              Expanded(
                child: Text(
                  g.programado.nombre,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontWeight: FontWeight.w600, color: e.texto),
                ),
              ),
              Text(
                '${montoSoles(g.monto)} · '
                '${_fecha.format(g.fecha).replaceAll('.', '')}',
                style: TextStyle(fontSize: 13, color: e.texto),
              ),
            ],
          ),
          Text(
            textoGastoAnual(g, montoSoles),
            style: TextStyle(fontSize: 13, color: e.suave),
          ),
          if (g.meta == null && g.meses > 1)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => _juntar(context, ref, g),
                child: const Text('Juntarlo mes a mes'),
              ),
            ),
        ],
      ],
    );
  }

  Future<void> _juntar(
    BuildContext context,
    WidgetRef ref,
    GastoAnual g,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(metasRepoProvider).crear(filaMetaDeGasto(g));
      Tacto.exito();
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'Listo, ya juntas para ${g.programado.nombre}. Cuando cobres te '
            'sugiero cuánto apartar.',
          ),
        ),
      );
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(errorLegible(e))));
    }
    ref.invalidate(metasCompraProvider);
  }
}
