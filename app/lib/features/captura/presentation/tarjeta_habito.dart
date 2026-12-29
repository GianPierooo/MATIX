import 'package:flutter/material.dart';

import '../../../theme/area_colors.dart';
import '../../../theme/matix_colors.dart';

/// Un hábito dicho en la hoja de anotar: lo que se va a hacer con él o, si
/// falta algo, la pregunta con sus respuestas para tocar.
class TarjetaHabito extends StatelessWidget {
  const TarjetaHabito({
    super.key,
    required this.titulo,
    required this.detalle,
    required this.onQuitar,
    required this.onNoEs,
    this.opciones = const [],
    this.onOpcion,
    this.pregunta = false,
  });

  final String titulo;
  final String detalle;
  final bool pregunta;
  final List<String> opciones;
  final ValueChanged<String>? onOpcion;
  final VoidCallback onQuitar;

  /// No hablaba de un hábito: la frase se lee como siempre.
  final VoidCallback onNoEs;

  @override
  Widget build(BuildContext context) {
    final color = pregunta ? MatixColors.amber : AreaMatix.matix.fg;
    return Material(
      color: color.withValues(alpha: MatixColors.esOscuro ? 0.18 : 0.12),
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 4, 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Icon(pregunta ? Icons.help_outline : Icons.repeat, color: color),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Hábito',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: color),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    titulo,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: MatixColors.text,
                    ),
                  ),
                  if (detalle.isNotEmpty)
                    Text(detalle, style: TextStyle(fontSize: 13, color: MatixColors.muted)),
                  Wrap(
                    spacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      for (final o in opciones)
                        OutlinedButton(
                          onPressed: () => onOpcion?.call(o),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(48, 48),
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                          ),
                          child: Text(o),
                        ),
                      TextButton(
                        onPressed: onNoEs,
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          minimumSize: const Size(48, 48),
                          foregroundColor: MatixColors.muted,
                        ),
                        child: const Text('No es un hábito'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Quitar',
              onPressed: onQuitar,
              icon: Icon(Icons.close, size: 18, color: MatixColors.muted),
            ),
          ],
        ),
      ),
    );
  }
}
