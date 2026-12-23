import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../api/matix_client.dart';
import '../../../config.dart';
import '../data/dictado_nativo_service.dart';
import '../data/grabacion_voz_service.dart';
import '../data/matix_transcribir_repository.dart';
import '../../../core/error_amable.dart';

/// Estado de la cápsula "grabar + transcribir" del composer del chat.
///
/// Modelo de estados:
///
///     idle          — sin acción; el botón mic está disponible.
///     grabando      — recorder activo; mostramos contador y stop.
///     transcribiendo — audio subido a /matix/transcribir; esperando
///                      respuesta de Whisper.
///     error         — algo falló (permiso denegado, red, 502…).
///
/// Importante: NO controlamos el composer desde acá. Cuando la
/// transcripción llega, la pantalla la lee de `textoTranscrito` (o
/// vía el stream `onTextoListo`) y la inserta en su `TextEditingController`
/// para que el usuario revise y mande él. El paso de "rellenar el
/// input" vive en la UI, no acá.
enum FaseVoz { idle, grabando, transcribiendo, error }

@immutable
class EstadoVoz {
  const EstadoVoz({
    this.fase = FaseVoz.idle,
    this.error,
    this.duracion = Duration.zero,
  });

  final FaseVoz fase;
  final String? error;
  final Duration duracion;

  EstadoVoz copyWith({
    FaseVoz? fase,
    Object? error = _kSentinel,
    Duration? duracion,
  }) {
    return EstadoVoz(
      fase: fase ?? this.fase,
      error:
          identical(error, _kSentinel) ? this.error : error as String?,
      duracion: duracion ?? this.duracion,
    );
  }

  static const _kSentinel = Object();
}

final _grabacionServiceProvider = Provider<GrabacionVozService>((ref) {
  final svc = GrabacionVozService();
  ref.onDispose(() => svc.dispose());
  return svc;
});

final _transcribirRepoProvider = Provider<MatixTranscribirRepository>((ref) {
  final repo = MatixTranscribirRepository();
  ref.onDispose(repo.close);
  return repo;
});

final _dictadoNativoProvider = Provider<DictadoNativoService>((ref) {
  return DictadoNativoService();
});

/// Notifier de voz para una pantalla. `autoDispose` para que al
/// salir del chat el recorder se libere y no quede el mic abierto.
final vozNotifierProvider =
    NotifierProvider.autoDispose<VozNotifier, EstadoVoz>(VozNotifier.new);

class VozNotifier extends AutoDisposeNotifier<EstadoVoz> {
  GrabacionVozService get _svc => ref.read(_grabacionServiceProvider);
  MatixTranscribirRepository get _repo =>
      ref.read(_transcribirRepoProvider);
  DictadoNativoService get _nativo => ref.read(_dictadoNativoProvider);

  /// Lo que el teléfono va oyendo, para verlo en vivo.
  ValueListenable<String> get oido => _nativo.enVivo;

  @override
  EstadoVoz build() => const EstadoVoz();

  /// Sin cerebro (flag `voz`, por defecto) el dictado del TELÉFONO es el
  /// camino principal (Plan_Sin_Servidor 1.5): escucha en vivo mientras el
  /// mic está activo y no sube audio a ningún lado. Con el cerebro
  /// (`MATIX_CEREBRO_SECCIONES=voz`) se graba y transcribe con Whisper.
  bool get _nativoPrincipal => MatixConfig.usaSupabase('voz');
  bool _sesionNativa = false;

  /// Empieza a grabar. Si el permiso falta, lo pide. Si lo deniega,
  /// el estado pasa a `error` con un mensaje claro y opcionalmente
  /// la UI ofrece abrir Ajustes (cuando `permanente` es true).
  Future<void> iniciar() async {
    if (state.fase == FaseVoz.grabando ||
        state.fase == FaseVoz.transcribiendo) {
      return;
    }
    if (_nativoPrincipal) {
      final ok = await _nativo.iniciarSesion();
      if (!ok) {
        state = const EstadoVoz(
          fase: FaseVoz.error,
          error: 'No pude usar el reconocimiento de voz del teléfono. Revisa '
              'el permiso del micrófono y que tengas el dictado de Google.',
        );
        return;
      }
      _sesionNativa = true;
      state = const EstadoVoz(fase: FaseVoz.grabando);
      return;
    }
    try {
      await _svc.iniciar();
      state = const EstadoVoz(fase: FaseVoz.grabando);
    } on PermisoMicDenegado catch (e) {
      state = EstadoVoz(
        fase: FaseVoz.error,
        error: e.permanente
            ? 'No puedo usar el micrófono. Concédeme el permiso desde '
                'los ajustes del sistema y vuelve a intentar.'
            : 'Necesito permiso del micrófono para grabar.',
      );
    } catch (e) {
      state = EstadoVoz(
        fase: FaseVoz.error,
        error: 'No pude empezar a grabar. ${explicarError(e)}',
      );
    }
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

  /// Para de grabar, sube el archivo, devuelve el texto si fue OK.
  /// Devuelve `null` si la grabación fue muy corta o si hubo error
  /// (el estado del notifier ya reflejará el error en ese caso).
  Future<String?> detenerYTranscribir() async {
    if (state.fase != FaseVoz.grabando) return null;
    state = state.copyWith(fase: FaseVoz.transcribiendo);

    if (_sesionNativa) {
      _sesionNativa = false;
      final texto = await _nativo.terminarSesion();
      if (texto.isEmpty) {
        state = const EstadoVoz(
          fase: FaseVoz.error,
          error: 'No te escuché bien. Vuelve a intentar, más cerca del '
              'teléfono.',
        );
        return null;
      }
      state = const EstadoVoz();
      return texto;
    }

    final grab = await _svc.detener();
    if (grab == null) {
      state = const EstadoVoz(
        fase: FaseVoz.error,
        error: 'No quedó nada grabado. Vuelve a intentar.',
      );
      return null;
    }
    // Audio muy corto (<0.4 s) → casi seguro un tap accidental.
    // Evitamos pegarle a Whisper para no quemar centavos en silencio.
    if (grab.duracion < const Duration(milliseconds: 400)) {
      state = const EstadoVoz(
        fase: FaseVoz.error,
        error: 'Grabación demasiado corta. Mantén el botón un '
            'instante más.',
      );
      try {
        await grab.archivo.delete();
      } catch (_) {}
      return null;
    }

    try {
      final texto = await _repo.transcribir(grab.archivo);
      state = const EstadoVoz();
      return texto.isEmpty ? null : texto;
    } on MatixApiException catch (e) {
      // Whisper no disponible (sin crédito / cerebro caído) → respaldo NATIVO:
      // el dictado no muere por falta de GPT. El usuario vuelve a hablar y el
      // teléfono transcribe. Si el nativo tampoco da nada, mostramos el error.
      if (e.statusCode == 503 || e.statusCode == 0) {
        final nativo = await _intentarDictadoNativo();
        if (nativo != null && nativo.isNotEmpty) {
          state = const EstadoVoz();
          return nativo;
        }
      }
      state = EstadoVoz(
        fase: FaseVoz.error,
        error: _mensajeDeError(e),
      );
      return null;
    } catch (e) {
      state = EstadoVoz(
        fase: FaseVoz.error,
        error: 'Error inesperado al transcribir. ${explicarError(e)}',
      );
      return null;
    } finally {
      try {
        await grab.archivo.delete();
      } catch (_) {
        // No crítico.
      }
    }
  }

  /// Respaldo de dictado con el reconocedor NATIVO del teléfono. Devuelve el
  /// texto reconocido o `null`. Best-effort: si no hay reconocedor o no se
  /// escuchó nada, devuelve null y el caller muestra el error de Whisper.
  Future<String?> _intentarDictadoNativo() async {
    try {
      if (!await _nativo.disponible()) return null;
      final texto = await _nativo.escuchar();
      return texto.isEmpty ? null : texto;
    } catch (_) {
      return null;
    }
  }

  /// Aborta sin transcribir (usuario tocó la X).
  Future<void> cancelar() async {
    if (state.fase == FaseVoz.transcribiendo) return; // ya está en vuelo
    if (_sesionNativa) {
      _sesionNativa = false;
      await _nativo.cancelarSesion();
      state = const EstadoVoz();
      return;
    }
    await _svc.cancelar();
    state = const EstadoVoz();
  }

  /// Limpia el error tras mostrárselo al usuario.
  void limpiarError() {
    if (state.fase == FaseVoz.error) {
      state = const EstadoVoz();
    }
  }
}

String _mensajeDeError(MatixApiException e) {
  if (e.statusCode == 503) {
    return 'La voz no está disponible ahora mismo. (${e.message})';
  }
  if (e.statusCode == 413) {
    return 'El audio quedó muy largo. Habla un fragmento más corto.';
  }
  if (e.statusCode == 0) {
    return 'No pude llegar al cerebro. ¿Está corriendo?';
  }
  return 'No pude transcribir (${e.statusCode}): ${e.message}';
}
