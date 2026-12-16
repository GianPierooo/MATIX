import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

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
