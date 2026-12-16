/// Lo del teléfono mientras entrenas, como en las apps pro: la voz que canta
/// (cuenta 3-2-1, lo que sigue, combos de box), la pantalla siempre
/// encendida y la preferencia de voz guardada en el teléfono.
library;

import 'dart:async';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../matix/data/tts_service.dart';

/// La voz del entreno. Separada para poder callarla en tests.
abstract class VozEntreno {
  Future<void> decir(String texto);
  Future<void> callar();
  Future<void> pantallaEncendida(bool si);
}

class VozEntrenoReal implements VozEntreno {
  VozDispositivoFlutterTts? _voz;
  VozDispositivoFlutterTts get _v => _voz ??= VozDispositivoFlutterTts();
  bool _lista = false;

  @override
  Future<void> decir(String texto) async {
    try {
      if (!_lista) _lista = await _v.preparar();
      await _v.hablar(texto);
    } catch (e) {
      debugPrint('Entreno: la voz no respondió ($e).');
    }
  }

  @override
  Future<void> callar() async {
    try {
      await _voz?.detener();
    } catch (_) {}
  }

  @override
  Future<void> pantallaEncendida(bool si) async {
    try {
      if (si) {
        await WakelockPlus.enable();
      } else {
        await WakelockPlus.disable();
      }
    } catch (e) {
      debugPrint('Entreno: no pude mantener la pantalla ($e).');
    }
  }
}

final vozEntrenoProvider = Provider<VozEntreno>((_) => VozEntrenoReal());

const _kVoz = 'entreno_voz_activa';

/// Voz encendida o no (guardada en el teléfono; por defecto sí).
class VozActivaNotifier extends Notifier<bool> {
  @override
  bool build() {
    unawaited(_cargar());
    return true;
  }

  Future<void> _cargar() async {
    try {
      final p = await SharedPreferences.getInstance();
      final v = p.getBool(_kVoz);
      if (v != null && v != state) state = v;
    } catch (_) {}
  }

  Future<void> cambiar() async {
    state = !state;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setBool(_kVoz, state);
    } catch (_) {}
  }
}

final vozActivaProvider = NotifierProvider<VozActivaNotifier, bool>(
  VozActivaNotifier.new,
);
