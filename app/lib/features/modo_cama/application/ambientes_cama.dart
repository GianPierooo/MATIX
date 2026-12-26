import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/sonido/ambientes.dart';
import '../../../core/sonido/sonido_matix.dart';

/// Un ambiente que el Modo cama puede ofrecer. Detrás está el motor de sonido
/// de APP (`core/sonido`): aquí solo se usa, no se cambia.
class AmbienteCama {
  const AmbienteCama({
    required this.clave,
    required this.nombre,
    required this.detalle,
    required this.tocar,
  });

  final String clave;
  final String nombre;
  final String detalle;
  final Future<void> Function() tocar;
}

/// Los ambientes de `core/sonido/ambientes.dart` (lluvia, mar, fondo suave).
/// Suenan con el volumen de Ajustes > Sonidos; si ahí está apagado, no suenan.
final ambientesCamaProvider = Provider<List<AmbienteCama>>(
  (ref) => [
    for (final a in AmbienteMatix.values)
      AmbienteCama(
        clave: a.clave,
        nombre: a.titulo,
        detalle: a.detalle,
        tocar: () => ref.read(ambienteProvider.notifier).iniciar(a),
      ),
  ],
);

/// El que suena (su clave) o null.
final ambienteCamaSonandoProvider = Provider<String?>(
  (ref) => ref.watch(ambienteProvider)?.clave,
);

/// Apagar el ambiente.
final detenerAmbienteCamaProvider = Provider<Future<void> Function()>(
  (ref) =>
      () => ref.read(ambienteProvider.notifier).detener(),
);

/// Al decir buenas noches el sonido de fondo debe bajar poco a poco. El motor
/// de main solo sabe iniciar y detener; bajar despacio llega con la ronda 2
/// de sonidos de APP (`atenuar(nivel, en:)`). Hasta entonces no se toca: el
/// sonido sigue igual (cortarlo de golpe despertaría).
Future<void> bajarAmbienteCama(Ref ref) async {}
