import 'package:flutter/material.dart';

import '../../../../theme/matix_colors.dart';

/// Tarea o Evento, arriba del formulario de alta: un solo lugar para crear
/// las dos cosas. Al cambiar, la pantalla se reemplaza por la otra y se
/// lleva el título escrito.
class SelectorTareaEvento extends StatelessWidget {
  const SelectorTareaEvento({
    super.key,
    required this.esEvento,
    required this.onCambiar,
  });

  final bool esEvento;
  final VoidCallback onCambiar;

  @override
  Widget build(BuildContext context) {
    return SegmentedButton<bool>(
      segments: const [
        ButtonSegment(value: false, label: Text('Tarea')),
        ButtonSegment(value: true, label: Text('Evento')),
      ],
      selected: {esEvento},
      showSelectedIcon: false,
      style: SegmentedButton.styleFrom(
        selectedBackgroundColor: MatixColors.card,
        selectedForegroundColor: MatixColors.text,
        foregroundColor: MatixColors.muted,
      ),
      onSelectionChanged: (s) {
        if (s.first != esEvento) onCambiar();
      },
    );
  }
}
