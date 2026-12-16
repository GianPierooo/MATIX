import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/movimiento.dart' show Tacto;
import '../../../theme/matix_spacing.dart';
import '../application/plata_prefs.dart';
import '../domain/apartar_cobro.dart';
import '../providers/movimientos_providers.dart';
import '../providers/plata_providers.dart';
import 'captura_rapida_finanzas.dart' show hoyLima;
import 'coincidencias_widgets.dart';
import 'formato_finanzas.dart';

/// «Te entró tu sueldo: ¿apartas para tus metas?». Un toque aparta lo
/// sugerido en cada meta; «Ahora no» no vuelve a preguntar por ese ingreso.
/// [oscuro] = dentro del Cierre del día.
class ApartarCobroCard extends ConsumerWidget {
  const ApartarCobroCard({super.key, this.oscuro = false});
  final bool oscuro;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(sugerenciaApartarProvider);
    if (s == null) return const SizedBox.shrink();
    final e = EstiloPlata(oscuro);
    return MarcoPlata(
      oscuro: oscuro,
      titulo: 'Aparta para tus metas',
      children: [
        const SizedBox(height: MatixSpacing.s),
        Text(
          textoApartar(s, montoSoles),
          style: TextStyle(fontSize: 14, height: 1.35, color: e.texto),
        ),
        const SizedBox(height: MatixSpacing.xs),
        for (final r in s.repartos)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    r.meta.nombre,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, color: e.suave),
                  ),
                ),
                Text(
                  montoSoles(r.monto),
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: e.texto,
                  ),
                ),
              ],
            ),
          ),
        BotonesPlata(
          oscuro: oscuro,
          no: 'Ahora no',
          si: 'Apartar ${montoSoles(s.total)}',
          onNo: () =>
              ref.read(descartesPlataProvider.notifier).descartar(s.clave),
          onSi: () => _apartar(context, ref, s),
        ),
      ],
    );
  }

  Future<void> _apartar(
    BuildContext context,
    WidgetRef ref,
    SugerenciaApartar s,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final repo = ref.read(metasRepoProvider);
    var hechos = 0;
    try {
      for (final r in s.repartos) {
        await repo.aportar(
          r.meta.id,
          monto: r.monto,
          fecha: hoyLima(),
          nota: 'Al cobrar',
        );
        hechos++;
      }
      await ref.read(descartesPlataProvider.notifier).descartar(s.clave);
      Tacto.exito();
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'Listo, apartaste ${montoSoles(s.total)}. Sigue en tus cuentas, '
            'pero ya no cuenta como libre.',
          ),
        ),
      );
    } catch (e) {
      // Lo que alcanzó a apartarse queda; no se vuelve a sugerir encima.
      if (hechos > 0) {
        await ref.read(descartesPlataProvider.notifier).descartar(s.clave);
      }
      messenger.showSnackBar(SnackBar(content: Text(errorLegible(e))));
    }
    ref.invalidate(metasCompraProvider);
  }
}
