import '../../../core/movimiento.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/comandos/fechas_es.dart';
import '../../../theme/matix_colors.dart';
import '../domain/atajos.dart';
import '../domain/registro.dart';
import '../providers/nutricion_providers.dart';
import 'acciones_nutricion.dart';

/// "Para tu almuerzo": chips de un toque con lo de ayer, tus guardadas y lo
/// que más comes a esta hora. Si no hay nada que proponer, no ocupa espacio.
class AtajosComida extends ConsumerWidget {
  const AtajosComida({super.key, required this.dia});

  /// Día de Lima en el que se registra (hoy).
  final DateTime dia;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final comida = comidaPorHora(ahoraLima());
    final hoy = ref.watch(resumenDiaProvider(dia)).valueOrNull;
    final ayer = ref
        .watch(resumenDiaProvider(dia.subtract(const Duration(days: 1))))
        .valueOrNull;
    final atajos = atajosRapidos(
      comida: comida,
      hoyEnComida: hoy?.de(comida) ?? const [],
      ayerEnComida: ayer?.de(comida) ?? const [],
      guardadas: ref.watch(guardadasProvider).valueOrNull ?? const [],
      catalogo: ref.watch(catalogoNutricionProvider).valueOrNull ?? const [],
      historial: ref.watch(historialNutricionProvider).valueOrNull ?? const [],
      ahora: DateTime.now().toUtc(),
    );
    if (atajos.isEmpty) return const SizedBox.shrink();
    final nombre = comida == Comida.snack
        ? 'tu snack'
        : 'tu ${comida.etiqueta.toLowerCase()}';
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 6),
            child: Text(
              'PARA ${nombre.toUpperCase()} · UN TOQUE',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.8,
                color: MatixColors.muted,
              ),
            ),
          ),
          AnimatedSize(
            duration: duracionMov(context, const Duration(milliseconds: 250)),
            curve: Curves.easeOut,
            alignment: Alignment.topLeft,
            child: Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final a in atajos)
                  ActionChip(
                    key: ValueKey(_clave(a)),
                    avatar: Icon(
                      _icono(a),
                      size: 18,
                      color: MatixColors.accent,
                    ),
                    label: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 200),
                      child: Text(
                        '${a.titulo} · ${a.kcal.round()}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    tooltip: 'Registrar ${a.titulo} en $nombre',
                    onPressed: () => usarAtajo(
                      context,
                      ref,
                      atajo: a,
                      comida: comida,
                      dia: dia,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static String _clave(Atajo a) => switch (a) {
    AtajoRepetirAyer() => 'ayer',
    AtajoGuardada(:final guardada) => 'g-${guardada.id}',
    AtajoAlimento(:final alimento) => 'a-${alimento.id}',
  };

  static IconData _icono(Atajo a) => switch (a) {
    AtajoRepetirAyer() => Icons.replay,
    AtajoGuardada() => Icons.bookmark_outline,
    AtajoAlimento(:final alimento) =>
      alimento.favorito ? Icons.star : Icons.history,
  };
}
