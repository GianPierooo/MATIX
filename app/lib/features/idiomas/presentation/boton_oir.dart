import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/ingles_providers.dart';

/// Lee [texto] en inglés; si el teléfono no tiene la voz, dice qué hacer.
Future<void> oirEnIngles(
  BuildContext context,
  WidgetRef ref,
  String texto, {
  bool lento = false,
}) async {
  final m = ScaffoldMessenger.of(context);
  final ok = await ref.read(vozInglesProvider).decir(texto, lento: lento);
  if (ok) return;
  m.clearSnackBars();
  m.showSnackBar(
    const SnackBar(
      content: Text(
        'Tu teléfono no tiene la voz en inglés. Descárgala en sus ajustes, '
        'en Texto a voz, y vuelve a intentar.',
      ),
    ),
  );
}

/// "Escuchar" y "Más lento".
class BotonesOir extends ConsumerWidget {
  const BotonesOir(this.texto, {super.key});
  final String texto;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Wrap(
    alignment: WrapAlignment.center,
    spacing: 8,
    children: [
      TextButton.icon(
        onPressed: () => oirEnIngles(context, ref, texto),
        icon: const Icon(Icons.volume_up_outlined),
        label: const Text('Escuchar'),
      ),
      TextButton.icon(
        onPressed: () => oirEnIngles(context, ref, texto, lento: true),
        icon: const Icon(Icons.slow_motion_video),
        label: const Text('Más lento'),
      ),
    ],
  );
}
