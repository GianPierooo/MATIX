import 'package:flutter/material.dart';

import '../core/movimiento.dart';
import '../theme/matix_colors.dart';
import 'matix_animado.dart';
import 'matix_personaje.dart';

/// Estado vacío del rediseño: la mascota, una frase cálida, un ejemplo
/// opcional de cómo empezar y un botón de acción.
class EstadoVacio extends StatelessWidget {
  const EstadoVacio({
    super.key,
    required this.texto,
    this.ejemplo,
    this.accion,
    this.onAccion,
    this.gesto = GestoMatix.normal,
  });

  /// Cara de la mascota: normal, feliz (todo hecho) o duerme (nada aún).
  /// Con normal, Matix explica (se mueve una vez y descansa en su pose).
  final GestoMatix gesto;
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
            Aparecer(
              child: gesto == GestoMatix.normal
                  ? const MatixAnimado(estado: EstadoMatix.explica, size: 72)
                  : MatixPersonaje(gesto: gesto, size: 72),
            ),
            const SizedBox(height: 12),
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

/// Esqueleto de carga: filas grises que laten suave mientras llegan los
/// datos (en vez de una ruedita). Quieto si el sistema pide menos movimiento.
class Esqueleto extends StatefulWidget {
  const Esqueleto({
    super.key,
    this.filas = 5,
    this.alto = 56,
    this.dentro = false,
  });
  final int filas;
  final double alto;

  /// true si va dentro de otra lista o tarjeta: ocupa solo lo suyo, sin
  /// relleno propio.
  final bool dentro;

  @override
  State<Esqueleto> createState() => _EsqueletoState();
}

class _EsqueletoState extends State<Esqueleto>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final quieto = menosMovimiento(context);
    Widget fila(int i) => Container(
      height: widget.alto,
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: MatixColors.hairline,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Align(
        alignment: Alignment.centerLeft,
        child: FractionallySizedBox(
          widthFactor: i.isEven ? 0.6 : 0.4,
          child: Container(
            height: 10,
            margin: const EdgeInsets.only(left: 16),
            decoration: BoxDecoration(
              color: MatixColors.card,
              borderRadius: BorderRadius.circular(6),
            ),
          ),
        ),
      ),
    );
    final lista = ListView(
      physics: const NeverScrollableScrollPhysics(),
      shrinkWrap: widget.dentro,
      padding: widget.dentro
          ? EdgeInsets.zero
          : const EdgeInsets.fromLTRB(16, 16, 16, 0),
      children: [for (var i = 0; i < widget.filas; i++) fila(i)],
    );
    return Semantics(
      label: 'Cargando',
      child: quieto
          ? lista
          : FadeTransition(
              opacity: Tween<double>(begin: 0.55, end: 1).animate(_c),
              child: lista,
            ),
    );
  }
}
