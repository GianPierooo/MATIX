import 'package:flutter/material.dart';

import '../../../core/errores_legibles.dart';
import '../../../theme/matix_colors.dart';

/// Color de Entreno: naranja enérgico, legible sobre blanco.
Color get colorEntreno => MatixColors.legible(const Color(0xFFFF6A3D));

Color get fondoEntreno =>
    colorEntreno.withValues(alpha: MatixColors.esOscuro ? 0.18 : 0.12);

/// El entreno en vivo es siempre oscuro: se lee de lejos, con el teléfono en
/// el piso, y no encandila entre series.
const fondoVivo = Color(0xFF141722);
const botonVivo = Color(0xFF2A2F3E);
const ambarVivo = Color(0xFFF59E0B);
const naranjaVivo = Color(0xFFFF8F5A);
const tenueVivo = Color(0xB3FFFFFF);

class TarjetaEntreno extends StatelessWidget {
  const TarjetaEntreno({
    super.key,
    required this.child,
    this.onTap,
    this.color,
    this.padding = const EdgeInsets.all(14),
  });
  final Widget child;
  final VoidCallback? onTap;
  final Color? color;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color ?? MatixColors.card,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

class TituloSeccion extends StatelessWidget {
  const TituloSeccion(this.texto, {super.key, this.accion, this.onAccion});
  final String texto;
  final String? accion;
  final VoidCallback? onAccion;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 18, 0, 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              texto,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: MatixColors.text,
              ),
            ),
          ),
          if (accion != null)
            TextButton(onPressed: onAccion, child: Text(accion!)),
        ],
      ),
    );
  }
}

/// Píldora chica de texto.
class Pildora extends StatelessWidget {
  const Pildora(this.texto, {super.key, this.color});
  final String texto;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = color ?? colorEntreno;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: c.withValues(alpha: MatixColors.esOscuro ? 0.2 : 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        texto,
        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: c),
      ),
    );
  }
}

void avisar(BuildContext context, String texto) {
  ScaffoldMessenger.maybeOf(context)
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(texto)));
}

void avisarError(BuildContext context, Object e) =>
    avisar(context, 'No se pudo guardar: ${textoDeError(e)}');
