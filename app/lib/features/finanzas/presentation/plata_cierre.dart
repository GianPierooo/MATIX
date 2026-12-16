import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/captura_auto.dart';
import '../domain/movimiento.dart';
import '../domain/revision_dia.dart';
import '../providers/plata_providers.dart';
import 'apartar_cobro_widgets.dart';
import 'bandeja_capturas_screen.dart';
import 'coincidencias_widgets.dart';
import 'formato_finanzas.dart';

/// «Tu plata de hoy» dentro del Cierre del día: lo que entró solo para
/// revisarlo antes de dormir. Si no hay nada que mirar, no ocupa espacio.
class PlataDelCierre extends ConsumerWidget {
  const PlataDelCierre({super.key});

  static const _suave = Color(0xFFB9B4E8);
  static const _maxFilas = 3;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = ref.watch(revisionDelDiaProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!r.vacia) _revision(context, r),
        const CoincidenciasPagoCard(oscuro: true),
        const ApartarCobroCard(oscuro: true),
      ],
    );
  }

  Widget _revision(BuildContext context, RevisionDelDia r) {
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'TU PLATA DE HOY',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.6,
                color: _suave,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              textoRevisionDelDia(r, montoSoles),
              style: const TextStyle(fontSize: 14, color: Colors.white),
            ),
            if (r.porRevisar.isNotEmpty) ...[
              const SizedBox(height: 10),
              for (final c in r.porRevisar.take(_maxFilas))
                FilaCaptura(key: ValueKey(c.id), captura: c),
            ],
            if (r.guardadasHoy.isNotEmpty) ...[
              const SizedBox(height: 8),
              for (final c in r.guardadasHoy.take(_maxFilas))
                _FilaAnotada(captura: c),
              if (r.guardadasHoy.length > _maxFilas)
                Text(
                  'y ${r.guardadasHoy.length - _maxFilas} más',
                  style: const TextStyle(fontSize: 12, color: _suave),
                ),
            ],
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                style: TextButton.styleFrom(foregroundColor: _suave),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => BandejaCapturasScreen(pestana: _pestana(r)),
                  ),
                ),
                child: Text(
                  r.pendientes > 0
                      ? 'Revisar todo lo que entró solo'
                      : 'Ver lo que entró solo',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static int _pestana(RevisionDelDia r) =>
      r.porRevisar.isEmpty && r.sinCategoria.isNotEmpty ? 1 : 0;
}

/// Lo que ya se anotó solo hoy: comercio y monto, para ver si cuadra.
class _FilaAnotada extends StatelessWidget {
  const _FilaAnotada({required this.captura});
  final Captura captura;

  @override
  Widget build(BuildContext context) {
    final c = captura;
    final ingreso = c.tipo == TipoMovimiento.ingreso;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          const Icon(
            Icons.check_circle_outline,
            size: 16,
            color: PlataDelCierre._suave,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              c.comercio ?? etiquetaFuente(c.fuente),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 14, color: Colors.white),
            ),
          ),
          Text(
            '${ingreso ? '+ ' : ''}${montoSoles(c.monto ?? 0)}',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: ingreso ? const Color(0xFF9BE8B5) : Colors.white,
            ),
          ),
        ],
      ),
    );
  }
}
