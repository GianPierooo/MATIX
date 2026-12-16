import 'dart:async';

import 'package:flutter/foundation.dart' show debugPrint, visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../api/matix_client.dart';
import '../../../config.dart';
import '../providers/google_providers.dart';

/// Empuje inmediato a Google Calendar: apenas se guarda un cambio de evento
/// (desde la UI o un comando) se manda a Google, sin esperar al sync.
///
/// La "cola" es una marca persistente de "hay cambios sin subir": la función
/// sube TODO lo pendiente del hub de una vez (lo nuevo, lo editado, lo
/// borrado), así que no hace falta guardar cada cambio. Sin red, la marca
/// sobrevive al cierre de la app y se reintenta con espera creciente y al
/// volver a la app. La función usa el mismo candado que el sync: nunca hay
/// dos subidas a la vez, así no se duplican eventos en Google.
enum EstadoEmpuje {
  /// Nada pendiente.
  quieto,

  /// Subiendo ahora.
  subiendo,

  /// No se pudo (sin red o Google ocupado): se reintenta solo.
  pendiente,

  /// La conexión es de solo lectura: hay que reconectar con permiso de
  /// escritura para que los cambios lleguen a Google.
  soloLectura,

  /// Google revocó o venció el permiso: hay que reconectar.
  reconectar,
}

const _clavePendiente = 'google_empuje_pendiente';

/// Espera antes del reintento [intento] (1, 2, 3…): 15 s, 30 s, 1 min, 2 min…
/// hasta 10 min. Pura.
Duration esperaReintento(int intento) {
  final s = 15 * (1 << (intento - 1).clamp(0, 10));
  return Duration(seconds: s > 600 ? 600 : s);
}

/// Estado tras la respuesta de `subir`. Pura.
EstadoEmpuje estadoTrasSubir(String respuesta) => switch (respuesta) {
      'solo_lectura' => EstadoEmpuje.soloLectura,
      'en_cola' => EstadoEmpuje.pendiente,
      _ => EstadoEmpuje.quieto, // 'subido' o 'sin_cuenta'
    };

class EmpujeGoogle extends Notifier<EstadoEmpuje> {
  /// Agrupa varios cambios seguidos (p. ej. editar y mover) en una subida.
  @visibleForTesting
  static Duration agrupar = const Duration(milliseconds: 800);

  Timer? _timer;
  int _intentos = 0;
  bool _corriendo = false;
  bool _otraVez = false;

  @override
  EstadoEmpuje build() {
    ref.onDispose(() => _timer?.cancel());
    return EstadoEmpuje.quieto;
  }

  /// Hubo un cambio: se marca pendiente y se sube en un momento.
  void programar() {
    if (!MatixConfig.googleVisible) return;
    unawaited(_marcar(true));
    _intentos = 0;
    _timer?.cancel();
    _timer = Timer(agrupar, () => unawaited(intentarAhora()));
  }

  /// Al abrir o volver a la app: si quedó algo sin subir, se intenta ya.
  Future<void> reintentarSiHayPendiente() async {
    if (!MatixConfig.googleVisible || _corriendo) return;
    if (!await _hayPendiente()) return;
    _timer?.cancel();
    await intentarAhora();
  }

  Future<void> intentarAhora() async {
    if (_corriendo) {
      _otraVez = true; // llegó otro cambio mientras subía
      return;
    }
    _corriendo = true;
    _otraVez = false;
    state = EstadoEmpuje.subiendo;
    try {
      final r = await ref.read(googleRepositoryProvider).subir();
      final e = estadoTrasSubir(r);
      if (e == EstadoEmpuje.pendiente) {
        await _reintentarLuego();
      } else {
        // Subido, sin cuenta o solo lectura: reintentar no cambia nada (el
        // sync completo lo subirá cuando haya permiso).
        _intentos = 0;
        await _marcar(false);
      }
      state = e;
    } on MatixApiException catch (e) {
      if (e.statusCode == 409) {
        state = EstadoEmpuje.reconectar; // la marca queda: sube al reconectar
      } else {
        state = EstadoEmpuje.pendiente;
        await _reintentarLuego();
      }
    } catch (e) {
      // Sin red u otro fallo pasajero: queda en cola.
      debugPrint('Empuje a Google pendiente: ${e.runtimeType}');
      state = EstadoEmpuje.pendiente;
      await _reintentarLuego();
    } finally {
      _corriendo = false;
    }
    if (_otraVez) {
      _otraVez = false;
      await intentarAhora();
    }
  }

  Future<void> _reintentarLuego() async {
    await _marcar(true);
    _intentos++;
    _timer?.cancel();
    _timer = Timer(esperaReintento(_intentos), () => unawaited(intentarAhora()));
  }

  Future<bool> _hayPendiente() async {
    try {
      final p = await SharedPreferences.getInstance();
      return p.getBool(_clavePendiente) ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> _marcar(bool pendiente) async {
    try {
      final p = await SharedPreferences.getInstance();
      if (pendiente) {
        await p.setBool(_clavePendiente, true);
      } else {
        await p.remove(_clavePendiente);
      }
    } catch (_) {
      // Sin almacenamiento: el reintento en memoria sigue funcionando.
    }
  }
}

final empujeGoogleProvider =
    NotifierProvider<EmpujeGoogle, EstadoEmpuje>(EmpujeGoogle.new);
