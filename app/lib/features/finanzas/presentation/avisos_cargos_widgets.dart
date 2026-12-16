import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/movimiento.dart' show Tacto;
import '../../../theme/matix_spacing.dart';
import '../application/plata_prefs.dart';
import '../domain/avisos_cargos.dart';
import '../providers/movimientos_providers.dart';
import '../providers/plata_providers.dart';
import 'coincidencias_widgets.dart';
import 'formato_finanzas.dart';

/// Suscripción nueva, subida de precio y cobro duplicado, con su acción.
class AvisosCargosCard extends ConsumerWidget {
  const AvisosCargosCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lista = ref.watch(avisosCargosProvider);
    if (lista.isEmpty) return const SizedBox.shrink();
    final e = EstiloPlata(false);
    return MarcoPlata(
      oscuro: false,
      titulo: 'Ojo con estos cobros',
      children: [
        for (final a in lista.take(3)) ...[
          const SizedBox(height: MatixSpacing.s),
          Text(
            tituloAvisoCargo(a),
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: e.texto,
            ),
          ),
          Text(
            detalleAvisoCargo(a, montoSoles),
            style: TextStyle(fontSize: 13, height: 1.35, color: e.suave),
          ),
          if (a.tipo == TipoAvisoCargo.suscripcionNueva)
            BotonesPlata(
              oscuro: false,
              no: 'No es',
              si: 'Agregar a mis pagos',
              onNo: () => _descartar(ref, a),
              onSi: () => agregarSuscripcion(context, ref, a),
            )
          else
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () {
                  Tacto.ligero();
                  _descartar(ref, a);
                },
                child: const Text('Entendido'),
              ),
            ),
        ],
      ],
    );
  }

  static void _descartar(WidgetRef ref, AvisoCargo a) =>
      ref.read(descartesPlataProvider.notifier).descartar(a.clave);
}

/// Crea el pago programado mensual de la suscripción y deja de avisar.
Future<void> agregarSuscripcion(
  BuildContext context,
  WidgetRef ref,
  AvisoCargo a,
) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    await ref
        .read(planificacionRepoProvider)
        .guardarProgramado(filaDeSuscripcion(a));
    await ref.read(descartesPlataProvider.notifier).descartar(a.clave);
    Tacto.exito();
    messenger.showSnackBar(
      SnackBar(
        content: Text('Listo, ${a.nombre} ya está en tus pagos de cada mes.'),
      ),
    );
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(errorLegible(e))));
  }
  ref.invalidate(programadosProvider);
}
