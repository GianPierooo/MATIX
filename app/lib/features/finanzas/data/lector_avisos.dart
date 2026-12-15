import 'package:flutter/services.dart';

import '../../../config.dart';
import '../../../core/plataforma.dart';
import '../domain/captura_auto.dart';

/// Puente con el lector de avisos nativo (PlataNotificacionesService.kt).
/// Solo Android: en iPhone todo devuelve "no disponible" sin llamar al canal.
class LectorAvisos {
  const LectorAvisos([MethodChannel? canal])
    : _canal = canal ?? const MethodChannel('dev.matix.matix/plata_captura');
  final MethodChannel _canal;

  bool get disponible => esAndroid;

  /// Le pasa al lado nativo dónde mandar los avisos y si está prendido.
  Future<void> configurar({required bool activo}) async {
    if (!disponible) return;
    try {
      await _canal.invokeMethod('configurar', {
        'url': MatixConfig.supabaseUrl,
        'clave': MatixConfig.supabaseAnonKey,
        'activo': activo,
      });
    } on PlatformException catch (_) {
    } on MissingPluginException catch (_) {}
  }

  Future<EstadoLector> estado() async {
    if (!disponible) return const EstadoLector();
    try {
      final m = await _canal.invokeMethod<Map<Object?, Object?>>('estado');
      return m == null ? const EstadoLector() : EstadoLector.fromMap(m);
    } on PlatformException catch (_) {
      return const EstadoLector();
    } on MissingPluginException catch (_) {
      return const EstadoLector();
    }
  }

  Future<void> abrirAcceso() => _llamar('abrirAcceso');
  Future<void> pedirBateria() => _llamar('pedirBateria');
  Future<void> reconectar() => _llamar('reconectar');

  Future<void> _llamar(String metodo) async {
    if (!disponible) return;
    try {
      await _canal.invokeMethod(metodo);
    } on PlatformException catch (_) {
    } on MissingPluginException catch (_) {}
  }
}
