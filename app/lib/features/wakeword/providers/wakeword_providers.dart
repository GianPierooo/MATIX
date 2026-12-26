import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/wakeword_bg_service.dart';

/// Puente al canal nativo (permisos de alarmas y apagar el servicio viejo).
final wakeWordBgServiceProvider = Provider<WakeWordBgService>(
  (ref) => WakeWordBgService(),
);

/// Claves del wake word que se guardaban en el teléfono.
const _clavesWakeWord = [
  'wakeword_activo',
  'wakeword_umbral',
  'wakeword_bg_activo',
  'wakeword_overlay_voz',
];

/// El wake word se quitó con la IA. Si Gian lo tenía prendido, al arrancar se
/// apaga el servicio nativo una vez y se borran sus preferencias.
Future<void> apagarWakeWordViejo(WakeWordBgService bg) async {
  try {
    final p = await SharedPreferences.getInstance();
    final estaba = (p.getBool('wakeword_activo') ?? false) ||
        (p.getBool('wakeword_bg_activo') ?? false);
    if (!estaba) return;
    await bg.detener();
    for (final k in _clavesWakeWord) {
      await p.remove(k);
    }
  } catch (_) {
    // Sin preferencias o sin canal: no hay nada que apagar.
  }
}
