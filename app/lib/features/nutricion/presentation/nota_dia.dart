import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../theme/matix_colors.dart';
import '../providers/nutricion_providers.dart';
import 'guia_plato_screen.dart';
import 'widgets_nutricion.dart';

/// Nota del día y tip (fase N3). En Hoy muestra cómo te fue ayer y el tip
/// del día; en un día pasado, la nota de ese día. Si algo no carga no se
/// muestra nada: es ayuda, no bloquea el registro.
class TarjetaNotaDia extends ConsumerWidget {
  const TarjetaNotaDia({super.key, required this.dia});
  final DateTime dia;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hoy = hoyLima();
    final esHoy = dia == hoy;
    final diaNota = esHoy ? hoy.subtract(const Duration(days: 1)) : dia;
    final nota = ref.watch(notaDiaProvider(diaNota)).valueOrNull;
    final tip = esHoy ? ref.watch(tipDelDiaProvider(hoy)).valueOrNull : null;
    final hayNota = nota != null && !nota.vacia;
    if (!hayNota && tip == null) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: TarjetaNutri(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (hayNota) ...[
              Text(
                esHoy ? 'Cómo te fue ayer' : 'Nota del día',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              for (final l in nota.lineas)
                Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: Text(
                    l,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.3,
                      color: MatixColors.muted,
                    ),
                  ),
                ),
              if (nota.sugerencia != null) ...[
                const SizedBox(height: 6),
                _Linea(
                  icono: Icons.flag_outlined,
                  color: MatixColors.accent,
                  texto: nota.sugerencia!,
                ),
              ] else ...[
                const SizedBox(height: 6),
                _Linea(
                  icono: Icons.check_circle_outline,
                  color: MatixColors.green,
                  texto: 'Día completo. Así se hace.',
                ),
              ],
            ],
            if (hayNota && tip != null) const Divider(height: 20),
            if (tip != null)
              _Linea(
                icono: Icons.lightbulb_outline,
                color: MatixColors.amber,
                texto: tip.texto,
              ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const GuiaPlatoScreen()),
                ),
                child: const Text('Guía del plato'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Linea extends StatelessWidget {
  const _Linea({required this.icono, required this.color, required this.texto});
  final IconData icono;
  final Color color;
  final String texto;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Icon(icono, size: 18, color: color),
      const SizedBox(width: 8),
      Expanded(
        child: Text(texto, style: const TextStyle(fontSize: 13, height: 1.3)),
      ),
    ],
  );
}

/// Una línea con el tip del día para la tarjeta de Inicio.
class TipDelDiaLinea extends ConsumerWidget {
  const TipDelDiaLinea({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tip = ref.watch(tipDelDiaProvider(hoyLima())).valueOrNull;
    if (tip == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: _Linea(
        icono: Icons.lightbulb_outline,
        color: MatixColors.amber,
        texto: tip.texto,
      ),
    );
  }
}
