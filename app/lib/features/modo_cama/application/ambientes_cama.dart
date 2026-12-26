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
  (ref) => ref.watch(ambienteProvider).ambiente?.clave,
);

/// Apagar el ambiente.
final detenerAmbienteCamaProvider = Provider<Future<void> Function()>(
  (ref) =>
      () => ref.read(ambienteProvider.notifier).detener(),
);

/// Al decir buenas noches el sonido de fondo pasa a su versión para dormir:
/// en 30 min se vuelve más oscuro y baja, poco a poco (cortarlo de golpe
/// despertaría). Si no suena, no se prende: no lo pidió. Sin sumarle otra
/// bajada encima.
Future<void> bajarAmbienteCama(Ref ref) async {
  final e = ref.read(ambienteProvider);
  if (!e.sonando || e.paraDormir) return;
  await ref.read(ambienteProvider.notifier).cambiarParaDormir(true);
}
