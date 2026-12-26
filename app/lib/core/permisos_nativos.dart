import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Puente Dart al canal nativo `dev.matix.matix/permisos` de Android: los
/// permisos de alarmas exactas y de pantalla completa que usan los avisos y la
/// alarma de Sueño.
///
/// Solo Android. En otras plataformas los `invokeMethod` lanzan
/// MissingPluginException, que atrapamos: la app sigue normal.
class PermisosNativos {
  static const _canal = MethodChannel('dev.matix.matix/permisos');

  /// ¿La app puede usar full-screen intents? (Android 14+ requiere permiso
  /// especial.) La alarma de sueño lo necesita para sonar a pantalla completa.
  Future<bool> puedeFullScreenIntent() async {
    try {
      return (await _canal.invokeMethod<bool>('puedeFullScreenIntent')) ?? true;
    } catch (_) {
      return true;
    }
  }

  /// Abre los Ajustes del sistema para conceder el full-screen intent.
  Future<void> pedirFullScreenIntent() async {
    try {
      await _canal.invokeMethod('pedirFullScreenIntent');
    } catch (e) {
      debugPrint('permisos: error pedir full-screen intent: $e');
    }
  }

  /// ¿Tiene permiso de alarmas exactas (Android 12+)? En Android 13+ con
  /// `USE_EXACT_ALARM` declarado se concede por defecto.
  Future<bool> puedeAlarmasExactas() async {
    try {
      return (await _canal.invokeMethod<bool>('puedeAlarmasExactas')) ?? true;
    } catch (_) {
      return true;
    }
  }

  /// Abre la pantalla del sistema para conceder alarmas exactas (Android 12+).
  /// El plugin de notificaciones devuelve null en Android 13+ sin abrir nada;
  /// este método lanza el intent oficial del SO. Best-effort.
  Future<void> pedirAlarmasExactas() async {
    try {
      await _canal.invokeMethod('pedirAlarmasExactas');
    } catch (e) {
      debugPrint('permisos: error pedir alarmas exactas: $e');
    }
  }
}

final permisosNativosProvider = Provider<PermisosNativos>(
  (ref) => PermisosNativos(),
);
