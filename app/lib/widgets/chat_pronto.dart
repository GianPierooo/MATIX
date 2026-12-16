/// La entrada al chat desde Hoy (botón de la cabecera) y desde la hoja de
/// captura (fila del pie). Con "Pregúntale a Matix" apagado
/// (`asistenteLocalProvider`) se ven grises, "Conversar con Matix · Pronto";
/// encendido, abren el asistente.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/movimiento.dart';
import '../features/matix/providers/asistente_providers.dart';
import '../theme/area_colors.dart';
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

/// Ícono de chat: gris "pronto" o, con el asistente, activo.
class BotonChatPronto extends ConsumerWidget {
  const BotonChatPronto({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(asistenteLocalProvider)) {
      return IconButton.outlined(
        tooltip: 'Pregúntale a Matix',
        style: estiloBotonCabecera().copyWith(
          foregroundColor: WidgetStatePropertyAll(AreaMatix.matix.fg),
        ),
        icon: const Icon(Icons.chat_bubble_outline_rounded),
        onPressed: () {
          Tacto.ligero();
          abrirAsistente(ref);
        },
      );
    }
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
class FilaChatPronto extends ConsumerWidget {
  const FilaChatPronto({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(asistenteLocalProvider)) return const _FilaAsistente();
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

/// La fila activa: cierra la hoja de anotar y abre el asistente.
class _FilaAsistente extends ConsumerWidget {
  const _FilaAsistente();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final area = AreaMatix.matix;
    return Semantics(
      button: true,
      label: 'Pregúntale a Matix',
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () {
          Tacto.ligero();
          Navigator.of(context).maybePop();
          abrirAsistente(ref);
        },
        child: Ink(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: area.bg,
            borderRadius: BorderRadius.circular(14),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 28),
            child: Row(
              children: [
                Icon(
                  Icons.chat_bubble_outline_rounded,
                  size: 20,
                  color: area.fg,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Pregúntale a Matix',
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: area.fg,
                        ),
                      ),
                      Text(
                        'Pídele o pregúntale algo, escrito o hablado',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: MatixColors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right_rounded, color: area.fg),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
