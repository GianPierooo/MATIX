import 'package:flutter/material.dart';

import '../theme/matix_colors.dart';

/// Estado vacío del rediseño: una frase, un ejemplo opcional de cómo
/// empezar y un botón de acción.
class EstadoVacio extends StatelessWidget {
  const EstadoVacio({
    super.key,
    required this.texto,
    this.ejemplo,
    this.accion,
    this.onAccion,
  });

  final String texto;
  final String? ejemplo;
  final String? accion;
  final VoidCallback? onAccion;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              texto,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 15, color: MatixColors.text),
            ),
            if (ejemplo != null) ...[
              const SizedBox(height: 8),
              Text(
                ejemplo!,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: MatixColors.muted),
              ),
            ],
            if (accion != null) ...[
              const SizedBox(height: 16),
              FilledButton(onPressed: onAccion, child: Text(accion!)),
            ],
          ],
        ),
      ),
    );
  }
}

/// Estado de error del rediseño: frase humana y Reintentar (sin volcar el
/// error técnico en pantalla).
class EstadoError extends StatelessWidget {
  const EstadoError({
    super.key,
    this.texto = 'No pude cargar esto.',
    required this.onReintentar,
  });

  final String texto;
  final VoidCallback onReintentar;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              texto,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 15, color: MatixColors.text),
            ),
            const SizedBox(height: 16),
            OutlinedButton(
              onPressed: onReintentar,
              child: const Text('Reintentar'),
            ),
          ],
        ),
      ),
    );
  }
}
