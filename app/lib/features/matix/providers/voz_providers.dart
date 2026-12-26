import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../asistente/aprendizaje/palabras_para_oir.dart';
import '../data/dictado_nativo_service.dart';
import 'asistente_providers.dart';

/// Estado de la cápsula de dictado del composer del chat. Dicta el
/// reconocedor del TELÉFONO: el audio no sale a ningún lado.
///
/// Modelo de estados:
///
///     idle           — sin acción; el botón mic está disponible.
///     grabando       — el teléfono escucha; mostramos contador y stop.
///     transcribiendo — cerrando la sesión de dictado.
///     error          — algo falló (permiso denegado, sin reconocedor…).
///
/// Importante: NO controlamos el composer desde acá. La pantalla recibe el
/// texto de `detenerYTranscribir` y lo inserta en su campo para que el
/// usuario revise y mande él.
enum FaseVoz { idle, grabando, transcribiendo, error }

@immutable
class EstadoVoz {
  const EstadoVoz({
    this.fase = FaseVoz.idle,
    this.error,
    this.duracion = Duration.zero,
    this.termino = false,
  });

  final FaseVoz fase;
  final String? error;
  final Duration duracion;

  /// El dictado se acabó solo (silencio, tope, salió de la app): falta
  /// recoger el texto.
  final bool termino;

  EstadoVoz copyWith({
    FaseVoz? fase,
    Object? error = _kSentinel,
    Duration? duracion,
    bool? termino,
  }) {
    return EstadoVoz(
      fase: fase ?? this.fase,
      error:
          identical(error, _kSentinel) ? this.error : error as String?,
      duracion: duracion ?? this.duracion,
      termino: termino ?? this.termino,
    );
  }

  static const _kSentinel = Object();
}

final _dictadoNativoProvider = Provider<DictadoNativoService>((ref) {
  return DictadoNativoService(palabras: ref.read(palabrasParaOirProvider));
});

/// Notifier de voz para una pantalla. `autoDispose` para que al
/// salir del chat el mic no quede abierto.
final vozNotifierProvider =
    NotifierProvider.autoDispose<VozNotifier, EstadoVoz>(VozNotifier.new);

class VozNotifier extends AutoDisposeNotifier<EstadoVoz> {
  DictadoNativoService get _nativo => ref.read(_dictadoNativoProvider);

  /// Lo que el teléfono va oyendo, para verlo en vivo.
  ValueListenable<String> get oido => _nativo.enVivo;

  @override
  EstadoVoz build() {
    final nativo = _nativo;
    // Salió de la pantalla escuchando: el micrófono no se queda abierto.
    ref.onDispose(() {
      if (_sesionNativa) nativo.cancelarSesion().ignore();
      _sesionNativa = false;
    });
    return const EstadoVoz();
  }

  bool _sesionNativa = false;
  bool _abriendo = false;

  /// Se cortó o llegó al tope: conviene revisar antes de mandarlo.
  bool get seCorto => _nativo.fin != null;

  /// Empieza a escuchar con el dictado del teléfono. Si no se puede (sin
  /// permiso o sin reconocedor), el estado pasa a `error` con un mensaje claro.
  Future<void> iniciar() async {
    if (_abriendo ||
        state.fase == FaseVoz.grabando ||
        state.fase == FaseVoz.transcribiendo) {
      return;
    }
    _abriendo = true;
    // Matix no se escucha a sí mismo.
    try {
      await ref.read(ttsAsistenteProvider).detener();
    } catch (_) {}
    var vive = true;
    ref.onDispose(() => vive = false);
    final nativo = _nativo;
    final ok = await nativo.iniciarSesion();
    _abriendo = false;
    if (!vive) return nativo.cancelarSesion();
    if (!ok) {
      state = EstadoVoz(
        fase: FaseVoz.error,
        error: nativo.fin?.aviso ?? FinDictado.sinReconocedor.aviso,
      );
      return;
    }
    _sesionNativa = true;
    state = const EstadoVoz(fase: FaseVoz.grabando);
    nativo.alTerminar?.then((_) {
      if (vive && _sesionNativa && state.fase == FaseVoz.grabando) {
        state = state.copyWith(termino: true);
      }
    }).ignore();
  }

  /// Llamado por un `Ticker` o `Timer.periodic` en la UI para
  /// actualizar el contador visible. Mantener el reloj en la UI
  /// (en vez de tener un Timer en el notifier) hace los tests más
  /// fáciles y evita rebuilds innecesarios cuando la pantalla está
  /// detrás de otra.
  void actualizarDuracion(Duration d) {
    if (state.fase != FaseVoz.grabando) return;
    state = state.copyWith(duracion: d);
  }

  /// Termina el dictado y devuelve el texto. Devuelve `null` si no se
  /// escuchó nada (el estado del notifier ya refleja el error).
  Future<String?> detenerYTranscribir() async {
    if (state.fase != FaseVoz.grabando || !_sesionNativa) return null;
    state = state.copyWith(fase: FaseVoz.transcribiendo);
    _sesionNativa = false;
    final texto = await _nativo.terminarSesion();
    if (texto.isEmpty) {
      final por = _nativo.fin?.aviso ?? '';
      state = EstadoVoz(
        fase: FaseVoz.error,
        error: por.isNotEmpty
            ? por
            : 'No te escuché bien. Vuelve a intentar, más cerca del '
                'teléfono.',
      );
      return null;
    }
    state = const EstadoVoz();
    return texto;
  }

  /// Aborta sin transcribir (usuario tocó la X).
  Future<void> cancelar() async {
    if (state.fase == FaseVoz.transcribiendo) return; // ya está en vuelo
    if (_sesionNativa) {
      _sesionNativa = false;
      await _nativo.cancelarSesion();
    }
    state = const EstadoVoz();
  }

  /// Limpia el error tras mostrárselo al usuario.
  void limpiarError() {
    if (state.fase == FaseVoz.error) {
      state = const EstadoVoz();
    }
  }
}
