import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../../../core/comandos/fechas_es.dart' show ahoraLima;
import '../../asistente/entender/alternativas.dart';

/// Dictado con el reconocimiento de voz del TELÉFONO (speech_to_text): es el
/// camino principal, sin servidor ni IA (Plan_Sin_Servidor 1.5).
///
/// - Va mostrando lo que oye en [enVivo], mientras se habla.
/// - Español de Perú si el teléfono lo tiene; si no, el más cercano.
/// - Dentro del teléfono cuando tiene el idioma descargado; si no, lo de
///   siempre. Se acuerda de cuál funcionó.
/// - Una pausa no corta: al callarse vuelve a escuchar y junta los trozos.
///   Termina cuando de verdad no se dice nada más.
/// - De las versiones que da el reconocedor se queda con la que mejor se
///   entiende.
class DictadoNativoService {
  DictadoNativoService({
    SpeechToText? stt,
    String Function(List<String>)? elegir,
  }) : _stt = stt ?? SpeechToText(),
       _elegir = elegir ?? ((v) => mejorAlternativa(v, ahoraLima()));

  final SpeechToText _stt;
  final String Function(List<String>) _elegir;

  /// Lo oído hasta ahora, con lo que aún está por confirmar.
  final ValueNotifier<String> enVivo = ValueNotifier('');

  static const _kSinLocal = 'dictado_sin_idioma_en_telefono';

  /// Cuánto silencio aguanta antes de dar por terminado un trozo y, ya con
  /// algo dicho, cuánto espera por si sigue.
  static const pausa = Duration(seconds: 4);
  static const pausaExtra = Duration(seconds: 3);

  static String? _idioma;
  static bool _idiomaVisto = false;

  bool _inicializado = false;
  bool _enTelefono = true;

  Completer<String>? _sesion;
  final _trozos = <String>[];
  String _parcial = '';

  /// Cada vuelta de escucha; lo que llegue tarde de la anterior se ignora.
  int _vuelta = 0;
  bool _cerrando = false;
  DateTime _tope = DateTime(0);

  Future<bool> _asegurarInit() async {
    if (_inicializado) return true;
    try {
      _inicializado = await _stt.initialize(onError: (_) {}, onStatus: (_) {});
      final p = await SharedPreferences.getInstance();
      _enTelefono = !(p.getBool(_kSinLocal) ?? false);
      if (_inicializado && !_idiomaVisto) {
        _idiomaVisto = true;
        _idioma = elegirIdioma([
          for (final l in await _stt.locales()) l.localeId,
        ]);
      }
    } catch (_) {
      // Sin saber los idiomas igual se puede escuchar en el del sistema.
    }
    return _inicializado;
  }

  /// es-PE, luego un español de América, luego cualquiera. null = no se sabe:
  /// se pide es-PE y el teléfono decide.
  @visibleForTesting
  static String? elegirIdioma(List<String> hay) {
    String plano(String s) => s.toLowerCase().replaceAll('_', '-');
    for (final q in [
      'es-pe',
      'es-419',
      'es-us',
      'es-mx',
      'es-co',
      'es-cl',
      'es-ar',
    ]) {
      for (final h in hay) {
        if (plano(h) == q) return h;
      }
    }
    for (final h in hay) {
      if (plano(h).split('-').first == 'es') return h;
    }
    return null;
  }

  /// ¿Hay reconocedor nativo disponible en este dispositivo?
  Future<bool> disponible() => _asegurarInit();

  /// Escucha hasta que se calla y devuelve lo dicho ('' si nada).
  Future<String> escuchar({
    Duration limite = const Duration(seconds: 90),
  }) async {
    if (!await iniciarSesion(limite: limite)) return '';
    final s = _sesion;
    if (s == null) return '';
    final t = await s.future;
    if (identical(_sesion, s)) _sesion = null;
    return t;
  }

  /// Empieza a escuchar. `false` si no hay reconocedor o falta el permiso del
  /// micrófono. El texto se recoge con [terminarSesion].
  Future<bool> iniciarSesion({
    Duration limite = const Duration(seconds: 90),
  }) async {
    if (!await _asegurarInit()) return false;
    _sesion = Completer<String>();
    _trozos.clear();
    _parcial = '';
    enVivo.value = '';
    _cerrando = false;
    _tope = DateTime.now().add(limite);
    if (await _arrancar(pausa)) return true;
    _sesion = null;
    return false;
  }

  Future<bool> _arrancar(Duration silencio) async {
    final v = ++_vuelta;
    var cerrada = false;
    void cerrar() {
      if (cerrada || v != _vuelta) return;
      cerrada = true;
      unawaited(_cerrarVuelta());
    }

    _stt.errorListener = (e) {
      if (v != _vuelta) return;
      // El idioma no está descargado: se usa el reconocedor de siempre y no
      // se vuelve a intentar.
      if (_enTelefono && e.errorMsg.contains('language')) {
        cerrada = true;
        unawaited(_sinIdiomaEnTelefono(silencio));
        return;
      }
      cerrar();
    };
    _stt.statusListener = (s) {
      if (s != SpeechToText.doneStatus) return;
      // El resultado final puede llegar un instante después.
      Future<void>.delayed(const Duration(milliseconds: 350), cerrar);
    };
    try {
      await _stt.listen(
        onResult: (r) {
          if (v != _vuelta || cerrada) return;
          if (!r.finalResult) {
            _parcial = r.recognizedWords;
            _publicar();
            return;
          }
          final versiones = [
            r.recognizedWords,
            for (final a in r.alternates)
              if (a.recognizedWords != r.recognizedWords) a.recognizedWords,
          ];
          _parcial = _elegir(versiones);
          cerrar();
        },
        listenOptions: SpeechListenOptions(
          partialResults: true,
          onDevice: _enTelefono,
          listenMode: ListenMode.dictation,
          cancelOnError: true,
          pauseFor: silencio,
          listenFor: _queda(),
          localeId: _idioma ?? 'es_PE',
        ),
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  Duration _queda() {
    final d = _tope.difference(DateTime.now());
    return d.isNegative ? Duration.zero : d;
  }

  Future<void> _sinIdiomaEnTelefono(Duration silencio) async {
    _enTelefono = false;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setBool(_kSinLocal, true);
    } catch (_) {}
    if (_cerrando || _sesion == null) return _acabar();
    if (!await _arrancar(silencio)) _acabar();
  }

  /// Terminó una vuelta. Si dijo algo, se escucha otra vez por si sigue; si
  /// no dijo nada más, se acabó.
  Future<void> _cerrarVuelta() async {
    final dijo = _parcial.trim();
    if (dijo.isNotEmpty) _trozos.add(dijo);
    _parcial = '';
    _publicar();
    if (_cerrando || dijo.isEmpty || _queda() < pausaExtra) return _acabar();
    if (!await _arrancar(pausaExtra)) _acabar();
  }

  void _publicar() => enVivo.value = [
    ..._trozos,
    if (_parcial.trim().isNotEmpty) _parcial.trim(),
  ].join(' ');

  void _acabar() {
    _publicar();
    final s = _sesion;
    if (s != null && !s.isCompleted) s.complete(enVivo.value.trim());
  }

  /// Para la sesión y devuelve lo reconocido. No espera más de [espera] al
  /// resultado final: si no llega, usa lo último que se escuchó.
  Future<String> terminarSesion({
    Duration espera = const Duration(milliseconds: 1500),
  }) async {
    final s = _sesion;
    _cerrando = true;
    try {
      await _stt.stop();
    } catch (_) {}
    if (s == null) return '';
    final t = await s.future.timeout(espera, onTimeout: () => enVivo.value);
    _sesion = null;
    _vuelta++;
    return t.trim();
  }

  /// Aborta la sesión sin devolver nada.
  Future<void> cancelarSesion() async {
    _vuelta++;
    final s = _sesion;
    _sesion = null;
    if (s != null && !s.isCompleted) s.complete('');
    try {
      await _stt.cancel();
    } catch (_) {}
  }

  /// Deja de escuchar ya: lo dicho hasta aquí es lo que vale.
  Future<void> detener() async {
    if (_sesion != null) {
      await terminarSesion();
      return;
    }
    try {
      await _stt.stop();
    } catch (_) {}
  }
}
