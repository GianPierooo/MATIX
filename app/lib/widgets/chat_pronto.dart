/// El chat con IA, por ahora deshabilitado (`MatixConfig.chatIaActivo`).
/// Botón para la cabecera de Hoy y fila para el pie de la hoja de captura.
library;

import 'package:flutter/material.dart';

import '../core/movimiento.dart';
import '../theme/matix_colors.dart';

const kChatPronto =
    'Pronto podrás conversar conmigo. Por ahora anota con el '
    'botón del centro y yo lo ordeno.';

void avisarChatPronto(BuildContext context) {
  Tacto.ligero();
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(const SnackBar(content: Text(kChatPronto)));
}

/// Botón cuadrado de 40 px, esquinas 12 (cabecera de Hoy, boceto fila 7).
ButtonStyle estiloBotonCabecera() => IconButton.styleFrom(
  fixedSize: const Size(40, 40),
  minimumSize: const Size(40, 40),
  padding: EdgeInsets.zero,
  iconSize: 20,
  backgroundColor: MatixColors.card,
  foregroundColor: MatixColors.text,
  side: BorderSide(color: MatixColors.hairline),
  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
);

/// Ícono de chat en gris con un puntito "pronto".
class BotonChatPronto extends StatelessWidget {
  const BotonChatPronto({super.key});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Conversar con Matix, pronto',
      button: true,
      enabled: false,
      child: IconButton.outlined(
        tooltip: 'Conversar con Matix · Pronto',
        style: estiloBotonCabecera().copyWith(
          foregroundColor: WidgetStatePropertyAll(
            MatixColors.muted.withValues(alpha: 0.55),
          ),
          backgroundColor: WidgetStatePropertyAll(MatixColors.bg),
        ),
        icon: const Icon(Icons.chat_bubble_outline_rounded),
        onPressed: () => avisarChatPronto(context),
      ),
    );
  }
}

/// Fila del pie de la hoja de captura.
class FilaChatPronto extends StatelessWidget {
  const FilaChatPronto({super.key});

  @override
  Widget build(BuildContext context) {
    final gris = MatixColors.muted.withValues(alpha: 0.7);
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => avisarChatPronto(context),
      child: Container(
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: MatixColors.hairline),
        ),
        child: Row(
          children: [
            Icon(Icons.chat_bubble_outline_rounded, size: 20, color: gris),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Conversar con Matix',
                style: TextStyle(fontSize: 14.5, color: gris),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: MatixColors.hairline,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                'Pronto',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: MatixColors.muted,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
