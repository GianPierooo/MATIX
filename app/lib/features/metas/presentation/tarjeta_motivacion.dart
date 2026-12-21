import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../theme/area_colors.dart';
import '../../../theme/matix_colors.dart';
import '../../../widgets/matix_personaje.dart';
import '../providers/porques_providers.dart';
import 'mis_porques_screen.dart';
import '../../../core/movimiento.dart';

/// Motivación del día: uno de los porqués de Gian (o una frase del banco si
/// tiene pocos), con Matix al lado. En Hoy, tocarla abre "Mis porqués".
/// Solo vive dentro de la app: nunca en el widget de la pantalla de bloqueo.
class TarjetaMotivacion extends ConsumerWidget {
  const TarjetaMotivacion({super.key, this.abreLista = true});

  /// En Hoy abre "Mis porqués"; dentro de esa pantalla, no.
  final bool abreLista;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final m = ref.watch(motivacionHoyProvider);
    final hayPropios =
        (ref.watch(porquesProvider).valueOrNull ?? const []).isNotEmpty;
    final morado = AreaMatix.matix.fg;
    void abrir() => Navigator.of(
      context,
    ).push(rutaDesdeTarjeta(context, const MisPorquesScreen()));

    return Material(
      color: morado.withValues(alpha: 0.08),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: morado.withValues(alpha: 0.25)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: abreLista ? abrir : null,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              MatixPersonaje(gesto: m.gesto, size: 52, semanticLabel: 'Matix'),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      m.etiqueta,
                      style: TextStyle(
                        fontSize: 12,
                        letterSpacing: 0.3,
                        fontWeight: FontWeight.w700,
                        color: morado,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      m.texto,
                      key: const Key('motivacion-texto'),
                      maxLines: abreLista ? 5 : null,
                      overflow: abreLista ? TextOverflow.ellipsis : null,
                      style: TextStyle(
                        fontSize: 15,
                        height: 1.35,
                        fontWeight: FontWeight.w600,
                        color: MatixColors.text,
                      ),
                    ),
                    if (abreLista)
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          onPressed: abrir,
                          style: TextButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            foregroundColor: morado,
                          ),
                          child: Text(
                            hayPropios ? 'Ver todos' : 'Escribe los tuyos',
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
