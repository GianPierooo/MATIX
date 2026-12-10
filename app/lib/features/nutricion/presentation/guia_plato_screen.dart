import 'package:flutter/material.dart';

import '../../../theme/matix_colors.dart';
import '../../../widgets/pantalla_scroll.dart';
import '../domain/consejos.dart';
import 'widgets_nutricion.dart';

/// Guía del plato (fase N3): el método del plato y qué significan las
/// etiquetas que ves al registrar. Contenido fijo, sin IA.
class GuiaPlatoScreen extends StatelessWidget {
  const GuiaPlatoScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return PantallaScroll(
      appBar: AppBar(title: const Text('Guía del plato')),
      children: [
        Text(
          'Arma cada comida principal así. Para subir de peso y ganar '
          'músculo, el plato puede ser más grande y llevar un poco más de '
          'carbos; lo importante es que siempre tenga proteína.',
          style: TextStyle(fontSize: 14, height: 1.4, color: MatixColors.muted),
        ),
        const SizedBox(height: 12),
        for (final g in guiaDelPlato)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: TarjetaNutri(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    g.parte,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(g.porcion, style: const TextStyle(fontSize: 13)),
                  const SizedBox(height: 4),
                  Text(
                    'Por ejemplo: ${g.ejemplos}.',
                    style: TextStyle(fontSize: 12, color: MatixColors.muted),
                  ),
                ],
              ),
            ),
          ),
        const SizedBox(height: 8),
        const Text(
          'Las etiquetas al registrar',
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        TarjetaNutri(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const PastillasEtiquetas([
                'proteina_alta',
                'verduras',
                'fruta',
                'integral',
                'grasa_buena',
              ]),
              const SizedBox(height: 6),
              Text(
                'En verde lo que suma: busca que cada día haya proteína alta, '
                'verduras y fruta.',
                style: TextStyle(fontSize: 13, color: MatixColors.muted),
              ),
              const SizedBox(height: 12),
              const PastillasEtiquetas(['frito', 'ultraprocesado']),
              const SizedBox(height: 6),
              Text(
                'En ámbar lo que conviene limitar: no está prohibido, pero que '
                'no sea más de una vez al día.',
                style: TextStyle(fontSize: 13, color: MatixColors.muted),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Text(
          'Es una guía general de alimentación, no reemplaza a un '
          'nutricionista.',
          style: TextStyle(fontSize: 12, color: MatixColors.muted),
        ),
      ],
    );
  }
}
