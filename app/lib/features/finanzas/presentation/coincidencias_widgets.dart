import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/movimiento.dart' show Tacto;
import '../../../theme/matix_colors.dart';
import '../../../theme/matix_spacing.dart';
import '../application/plata_prefs.dart';
import '../domain/catalogo_finanzas.dart' show textoCategoriaPrincipal;
import '../domain/coincidencias_pago.dart';
import '../providers/movimientos_providers.dart';
import '../providers/plata_providers.dart';
import 'formato_finanzas.dart';

/// «¿Esto es tu luz?»: gastos que parecen un pago por hacer. «Sí» lo marca
/// pagado sin anotarlo dos veces; «No» no vuelve a preguntar por ese gasto.
/// [oscuro] = dentro del Cierre del día.
class CoincidenciasPagoCard extends ConsumerWidget {
  const CoincidenciasPagoCard({super.key, this.oscuro = false});
  final bool oscuro;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lista = ref.watch(coincidenciasPagoProvider);
    if (lista.isEmpty) return const SizedBox.shrink();
    final texto = oscuro ? Colors.white : MatixColors.text;
    final suave = oscuro ? const Color(0xFFB9B4E8) : MatixColors.muted;
    final cuerpo = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          oscuro ? 'PAGOS QUE RECONOCÍ' : 'Pagos que reconocí',
          style: oscuro
              ? TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.6,
                  color: suave,
                )
              : TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 16,
                  color: texto,
                ),
        ),
        for (final c in lista.take(3)) ...[
          const SizedBox(height: MatixSpacing.s),
          Text(
            preguntaCoincidencia(c, montoSoles),
            style: TextStyle(fontSize: 14, height: 1.35, color: texto),
          ),
          Text(
            'Si es, lo marco pagado y no lo anoto dos veces.',
            style: TextStyle(fontSize: 12, color: suave),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                style: TextButton.styleFrom(foregroundColor: suave),
                onPressed: () {
                  Tacto.ligero();
                  ref.read(descartesPlataProvider.notifier).descartar(c.clave);
                },
                child: const Text('No'),
              ),
              const SizedBox(width: MatixSpacing.s),
              FilledButton(
                style: oscuro
                    ? FilledButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: const Color(0xFF2A1F7A),
                      )
                    : null,
                onPressed: () => _enlazar(context, ref, c),
                child: const Text('Sí, es ese'),
              ),
            ],
          ),
        ],
      ],
    );
    if (oscuro) {
      return Padding(
        padding: const EdgeInsets.only(top: 16),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(18),
          ),
          child: cuerpo,
        ),
      );
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(MatixSpacing.l),
        child: cuerpo,
      ),
    );
  }

  Future<void> _enlazar(
    BuildContext context,
    WidgetRef ref,
    CoincidenciaPago c,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final p = c.pago.programado!;
    try {
      final ok = await ref
          .read(planificacionRepoProvider)
          .enlazarProgramado(
            p,
            c.movimiento.id,
            categoriaTexto: p.categoriaId == null
                ? null
                : textoCategoriaPrincipal(
                    p.categoriaId,
                    ref.read(arbolCategoriasProvider),
                    porDefecto: 'Otros',
                  ),
          );
      Tacto.exito();
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            ok
                ? 'Listo, ${p.nombre} quedó pagado.'
                : 'Ese pago ya estaba marcado.',
          ),
        ),
      );
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(errorLegible(e))));
    }
    ref.invalidate(programadosProvider);
    ref.invalidate(movimientosListProvider);
  }
}
