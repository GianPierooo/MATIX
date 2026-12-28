import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/sonido/ambientes.dart';
import '../../../core/sonido/sonido_matix.dart';
import '../domain/sonido_dicho.dart';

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

/// "pon lluvia", "apaga el sonido", "apágalo en media hora". Devuelve qué
/// decir; si no llegó a sonar, lo dice.
Future<String> sonidoCama(Ref ref, SonidoDicho s) async {
  final n = ref.read(ambienteProvider.notifier);
  final antes = ref.read(ambienteProvider);
  if (s.apagar) {
    if (!antes.sonando) return 'No hay nada sonando.';
    // Poco a poco: cortarlo de golpe despertaría.
    await n.detener(fundido: const Duration(seconds: 4));
    return 'Listo, lo apago.';
  }
  if (!ref.read(ajustesSonidoProvider).activo) {
    return 'Los sonidos están apagados en Ajustes. Préndelos y lo pongo.';
  }
  final t = temporizadorPara(s.minutos);
  final cola = t == null
      ? ''
      : t == Temporizador.nochEntera
      ? ', toda la noche'
      : ' y se apaga en ${t.titulo.replaceAll(' min', ' minutos')}';
  if (s.clave == null) {
    if (!antes.sonando) return 'No hay nada sonando.';
    if (t != null) await n.cambiarTemporizador(t);
    return 'Listo, sigue$cola.';
  }
  final a = AmbienteMatix.values.firstWhere((x) => x.clave == s.clave);
  await n.iniciar(a, temporizador: t);
  return ref.read(ambienteProvider).sonando
      ? '${a.titulo}$cola.'
      : 'No pude ponerlo. Pruébalo en Sonidos.';
}

/// El temporizador que hay más cercano a lo pedido, sin quedarse corto.
Temporizador? temporizadorPara(int? minutos) {
  if (minutos == null) return null;
  for (final t in Temporizador.values) {
    if (t.dura.inMinutes >= minutos) return t;
  }
  return Temporizador.nochEntera;
}

/// Al decir buenas noches el sonido de fondo pasa a su versión para dormir:
/// en 30 min se vuelve más oscuro y baja, poco a poco (cortarlo de golpe
/// despertaría). Si no suena, no se prende: no lo pidió. Sin sumarle otra
/// bajada encima.
Future<void> bajarAmbienteCama(Ref ref) async {
  final e = ref.read(ambienteProvider);
  if (!e.sonando || e.paraDormir) return;
  await ref.read(ambienteProvider.notifier).cambiarParaDormir(true);
}
