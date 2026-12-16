import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/movimiento.dart' show Tacto;
import '../../../theme/matix_spacing.dart';
import '../application/plata_prefs.dart';
import '../domain/resumen_semana.dart';
import '../providers/plata_providers.dart';
import 'coincidencias_widgets.dart';
import 'formato_finanzas.dart';

final _dia = DateFormat("d 'de' MMM", 'es');

/// El resumen del domingo: tu semana en 3 o 4 líneas.
class ResumenSemanaCard extends ConsumerWidget {
  const ResumenSemanaCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = ref.watch(resumenSemanaProvider);
    if (r == null) return const SizedBox.shrink();
    final e = EstiloPlata(false);
    String f(DateTime d) => _dia.format(d).replaceAll('.', '');
    return MarcoPlata(
      oscuro: false,
      titulo: 'Tu semana del ${f(r.lunes)} al ${f(r.domingo)}',
      children: [
        for (final l in lineasResumen(r, montoSoles)) ...[
          const SizedBox(height: MatixSpacing.s),
          Text(l, style: TextStyle(fontSize: 14, height: 1.35, color: e.texto)),
        ],
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: () {
              Tacto.ligero();
              ref.read(descartesPlataProvider.notifier).descartar(r.clave);
            },
            child: const Text('Listo'),
          ),
        ),
      ],
    );
  }
}
