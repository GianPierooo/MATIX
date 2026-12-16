import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../domain/estimar_dormido.dart';

/// Resultado de ofrecer el botón "Dormir" del panel rápido (Android 13+).
enum FichaPanel { agregada, yaEstaba, no, noSoportado, error }

/// Canal `dev.matix.matix/sueno_rapido` (SuenoRapido.kt). Solo Android: en el
/// iPhone el acceso rápido es Siri, Atajos y el botón de Acción.
class SuenoRapidoNativo {
  const SuenoRapidoNativo();

  static const _canal = MethodChannel('dev.matix.matix/sueno_rapido');

  static bool get esAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// ¿Se puede pedir con el diálogo del sistema? (Android 13 o más).
  Future<bool> puedePedirFicha() async {
    if (!esAndroid) return false;
    try {
      return await _canal.invokeMethod<bool>('puedePedirFicha') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// ¿Dio el permiso de "Acceso al uso"? (para estimar a qué hora se durmió).
  Future<bool> usoPermiso() async {
    if (!esAndroid) return false;
    try {
      return await _canal.invokeMethod<bool>('usoPermiso') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Abre Ajustes > Acceso al uso (lo activa a mano).
  Future<void> abrirPermisoUso() async {
    if (!esAndroid) return;
    try {
      await _canal.invokeMethod<bool>('abrirPermisoUso');
    } catch (_) {}
  }

  /// Ratos usando el teléfono entre [desde] y [hasta]. Vacío sin permiso.
  Future<List<UsoTelefono>> usos(DateTime desde, DateTime hasta) async {
    if (!esAndroid) return const [];
    try {
      final l = await _canal.invokeMethod<List<Object?>>('usos', {
        'desde': desde.millisecondsSinceEpoch,
        'hasta': hasta.millisecondsSinceEpoch,
      });
      return [
        for (final p in l ?? const <Object?>[])
          if (p is List && p.length == 2)
            (
              inicio: DateTime.fromMillisecondsSinceEpoch(
                (p[0] as num).toInt(),
                isUtc: true,
              ),
              fin: DateTime.fromMillisecondsSinceEpoch(
                (p[1] as num).toInt(),
                isUtc: true,
              ),
            ),
      ];
    } catch (_) {
      return const [];
    }
  }

  Future<FichaPanel> pedirFicha() async {
    if (!esAndroid) return FichaPanel.noSoportado;
    try {
      final r = await _canal.invokeMethod<String>('pedirFicha');
      return switch (r) {
        'agregada' => FichaPanel.agregada,
        'ya_estaba' => FichaPanel.yaEstaba,
        'no' => FichaPanel.no,
        'no_soportado' => FichaPanel.noSoportado,
        _ => FichaPanel.error,
      };
    } catch (_) {
      return FichaPanel.error;
    }
  }
}
