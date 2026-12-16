import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../config.dart';
import '../data/tts_service.dart';
import 'navegacion_matix_provider.dart';

/// ¿Está encendido "Pregúntale a Matix" (asistente sin IA)? Sale del flag de
/// compilación [MatixConfig.asistenteLocal]; los tests lo sobreescriben.
final asistenteLocalProvider = Provider<bool>(
  (_) => MatixConfig.asistenteLocal,
);

/// ¿Se puede abrir el chat desde la app? Con el chat con IA o con el
/// asistente local.
final chatDisponibleProvider = Provider<bool>(
  (ref) => MatixConfig.chatIaActivo || ref.watch(asistenteLocalProvider),
);

/// Abre "Pregúntale a Matix" (la pestaña del centro) desde cualquier lado.
void abrirAsistente(WidgetRef ref) {
  ref.read(objetivoNavegacionProvider.notifier).state = SeccionMatix.matix;
}

/// ¿Matix lee sus respuestas en voz alta? Opcional y apagado por defecto;
/// se recuerda en el teléfono.
final leerRespuestasProvider = NotifierProvider<LeerRespuestasNotifier, bool>(
  LeerRespuestasNotifier.new,
);

class LeerRespuestasNotifier extends Notifier<bool> {
  static const clave = 'asistente_leer_respuestas';

  @override
  bool build() {
    _cargar();
    return false;
  }

  Future<void> _cargar() async {
    try {
      final p = await SharedPreferences.getInstance();
      final v = p.getBool(clave);
      if (v != null && v != state) state = v;
    } catch (_) {
      // Sin preferencias: se queda apagado.
    }
  }

  Future<void> alternar() async {
    state = !state;
    if (!state) await ref.read(ttsAsistenteProvider).detener();
    try {
      final p = await SharedPreferences.getInstance();
      await p.setBool(clave, state);
    } catch (_) {}
  }
}

/// La voz con la que el asistente lee (la del teléfono sin servidor).
final ttsAsistenteProvider = Provider<TtsBase>((ref) {
  final tts = TtsService();
  ref.onDispose(tts.detener);
  return tts;
});
