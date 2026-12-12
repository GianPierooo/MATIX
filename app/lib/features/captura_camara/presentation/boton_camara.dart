import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import 'captura_camara_screen.dart';

/// Botón de cámara del AppBar, igual en Tareas, Apuntes y Calendario.
///
/// Abre [CapturaCamaraScreen]: ML Kit lee el texto en el teléfono y las
/// reglas locales deciden si es una lista de tareas, un horario, un
/// recibo o un apunte (sin servidor). En web no hay cámara: no se muestra.
class BotonCamara extends StatelessWidget {
  const BotonCamara({super.key});

  @override
  Widget build(BuildContext context) {
    if (kIsWeb) return const SizedBox.shrink();
    return IconButton(
      tooltip: 'Leer con la cámara',
      icon: const Icon(Icons.document_scanner_outlined),
      onPressed: () => Navigator.of(
        context,
      ).push(MaterialPageRoute(builder: (_) => const CapturaCamaraScreen())),
    );
  }
}
