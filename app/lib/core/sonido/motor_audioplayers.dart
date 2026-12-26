/// El motor de los efectos con audioplayers (docs/Sonidos.md).
///
/// - Sesión de audio de los efectos: en iOS, categoría "ambient" (respeta el
///   modo silencio y no corta la música de otras apps); en Android, uso
///   "sonificación" sin pedir foco (Spotify sigue sonando).
/// - Android usa el modo de baja latencia (SoundPool); iOS no lo tiene y
///   usa un reproductor precargado por sonido.
/// - Un reproductor por archivo, cargado una vez: el toque no espera a
///   leer el asset.
library;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

import 'motor_sonido.dart';

/// La sesión de los efectos.
final AudioContext contextoEfectos = AudioContext(
  android: const AudioContextAndroid(
    contentType: AndroidContentType.sonification,
    usageType: AndroidUsageType.assistanceSonification,
    audioFocus: AndroidAudioFocus.none,
  ),
  // "ambient" ya se mezcla con la música de otras apps y calla con el
  // interruptor de silencio. iOS no acepta la opción mixWithOthers con esta
  // categoría (audioplayers lo afirma; en release la sesión podía quedar en
  // la categoría por defecto, que corta Spotify).
  iOS: AudioContextIOS(category: AVAudioSessionCategory.ambient),
);

class MotorAudioplayers implements MotorSonido {
  MotorAudioplayers({bool? bajaLatencia})
    : _bajaLatencia =
          bajaLatencia ?? defaultTargetPlatform == TargetPlatform.android;

  final bool _bajaLatencia;
  final _jugadores = <String, AudioPlayer>{};

  /// Mientras suena un ambiente, la sesión es la suya ("playback"): los
  /// efectos suenan dentro de ella sin cambiarla.
  bool ambienteSonando = false;

  /// audioplayers lee los assets con el prefijo "assets/" ya puesto.
  static String _asset(String ruta) =>
      ruta.startsWith('assets/') ? ruta.substring(7) : ruta;

  Future<AudioPlayer> _jugador(String ruta) async {
    final ya = _jugadores[ruta];
    if (ya != null) return ya;
    final j = AudioPlayer(playerId: 'matix-efecto-${_jugadores.length}');
    if (_bajaLatencia) await j.setPlayerMode(PlayerMode.lowLatency);
    await j.setReleaseMode(ReleaseMode.stop);
    await j.setSource(AssetSource(_asset(ruta)));
    _jugadores[ruta] = j;
    return j;
  }

  @override
  Future<void> preparar(List<String> rutas) async {
    await reafirmarSesion();
    for (final r in rutas) {
      await _jugador(r);
    }
  }

  @override
  Future<void> tocar(String ruta, double volumen) async {
    final j = await _jugador(ruta);
    await j.setVolume(volumen);
    if (_bajaLatencia) {
      await j.resume();
    } else {
      await j.stop();
      await j.seek(Duration.zero);
      await j.resume();
    }
  }

  @override
  Future<void> detener() async {
    for (final j in _jugadores.values) {
      await j.stop();
    }
  }

  @override
  Future<void> reafirmarSesion() async {
    if (ambienteSonando) return;
    await AudioPlayer.global.setAudioContext(contextoEfectos);
  }
}
