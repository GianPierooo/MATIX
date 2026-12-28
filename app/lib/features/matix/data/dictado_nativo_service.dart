import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'package:speech_to_text_platform_interface/speech_to_text_platform_interface.dart'
    show SpeechToTextPlatform;

import '../../../core/comandos/fechas_es.dart' show ahoraLima;
import '../../asistente/entender/alternativas.dart';

/// Por qué terminó el dictado, cuando no fue porque simplemente se calló.
enum FinDictado {
  sinPermiso('Falta el permiso del micrófono. Actívalo en los ajustes del teléfono.'),
  sinReconocedor('Este teléfono no tiene el dictado activo. Revisa la app de Google o escríbelo.'),
  sinInternet('El dictado se quedó sin internet. Escríbelo o prueba en un rato.'),
  interrumpido('Se cortó el dictado. Revisa si quedó completo.'),
  tope('Paré porque ya iba minuto y medio. Toca el micrófono y sigue.'),
  dictadoApagado('El dictado del iPhone está apagado. Préndelo en Ajustes, General, Teclado, Activar dictado.'),
  cancelado('');

  const FinDictado(this.aviso);
  final String aviso;
}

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
/// - En el iPhone es distinto: Apple no corta en las pausas, y abrir el
///   micrófono otra vez hace que el cierre del oído anterior apague al nuevo.
///   Ahí se escucha de corrido: un rato largo para empezar y, ya hablando,
///   [calla] de silencio para terminar. Oye el reconocedor normal de Apple
///   (el de adentro del teléfono falla callado si no tiene el español); si
///   ese falla, se prueba el otro una vez.
/// - Con la app fuera de pantalla no se queda escuchando: vale lo oído.
class DictadoNativoService with WidgetsBindingObserver {
  DictadoNativoService({
    SpeechToText? stt,
    String Function(List<String>)? elegir,
    List<String> Function()? palabras,
    Future<bool> Function()? oyeSinRed,
    this.otroIdioma,
    this.unaFrase = false,
    this.calla = const Duration(seconds: 4),
    bool? iphone,
  }) : _iphone =
           iphone ?? (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS),
       _palabras = palabras,
       _oyeSinRed =
           oyeSinRed ?? (() => SpeechToTextPlatform.instance.hasOnDeviceSupport()),
       _stt = stt ?? SpeechToText(),
       _elegir = elegir ?? ((v) => mejorAlternativa(v, ahoraLima()));

  final SpeechToText _stt;

  /// Para practicar: 'en_US'. null = el español de siempre.
  final String? otroIdioma;

  /// Termina apenas se calla, sin esperar por si sigue (una frase y ya).
  final bool unaFrase;

  /// En el iPhone: cuánto silencio, ya con algo dicho, da por terminado.
  final Duration calla;
  final bool _iphone;

  /// En el iPhone: cuánto espera la primera palabra.
  static const paraEmpezar = Duration(seconds: 10);

  /// Apple corta cada dictado cerca del minuto: pasado esto, se sigue.
  static const _largoApple = Duration(seconds: 50);

  /// El micrófono ya está abierto DE VERDAD: recién ahora se puede decir "te
  /// escucho".
  final ValueNotifier<bool> oyendo = ValueNotifier(false);

  /// Sus nombres y palabras, para que el reconocedor los espere.
  final List<String> Function()? _palabras;
  final Future<bool> Function() _oyeSinRed;

  /// Solo si se oye dentro del teléfono: con el reconocedor de internet esos
  /// nombres saldrían a Apple o Google. Ante la duda, no se mandan.
  Future<List<String>?> _paraOir() async {
    if (_palabras == null || !_enTelefono) return null;
    try {
      final si = await _oyeSinRed().timeout(const Duration(milliseconds: 500));
      final ps = si ? _palabras() : const <String>[];
      return ps.isEmpty ? null : ps;
    } catch (_) {
      return null;
    }
  }

  final String Function(List<String>) _elegir;

  /// Lo oído hasta ahora, con lo que aún está por confirmar.
  final ValueNotifier<String> enVivo = ValueNotifier('');

  /// El micrófono está abierto en alguna parte de la app: mientras sea true
  /// nada debe sonar (el teléfono se oiría a sí mismo).
  static final ValueNotifier<bool> microfonoAbierto = ValueNotifier(false);

  /// Hay un solo reconocedor en el teléfono: quién lo está usando.
  static DictadoNativoService? _duenio;

  /// Por qué terminó la última vez; null = se calló o la paraste tú.
  FinDictado? fin;

  /// Por idioma: puede tener el español descargado y el inglés no.
  String get _kSinLocal => otroIdioma == null
      ? 'dictado_sin_idioma_en_telefono'
      : 'dictado_sin_idioma_en_telefono_$otroIdioma';

  /// Cuánto silencio aguanta antes de dar por terminado un trozo y, ya con
  /// algo dicho, cuánto espera por si sigue.
  static const pausa = Duration(seconds: 4);
  static const pausaExtra = Duration(seconds: 3);

  static String? _idioma;
  static bool _idiomaVisto = false;

  @visibleForTesting
  static void olvidarIdioma() => _idiomaVisto = false;

  bool _inicializado = false;
  bool _enTelefono = true;

  Completer<String>? _sesion;
  final _trozos = <String>[];
  String _parcial = '';

  /// Cada vuelta de escucha; lo que llegue tarde de la anterior se ignora.
  int _vuelta = 0;

  /// Cada pedido de escuchar: uno cancelado mientras salía el permiso del
  /// micrófono no debe abrirlo después.
  int _pedido = 0;

  /// Reintentos de esta sesión tras un tropiezo del reconocedor.
  int _rescates = 0;
  int _vacias = 0;

  /// Si el reconocedor se queda mudo del todo, no se espera para siempre.
  Timer? _vigia;
  bool _cerrando = false;
  DateTime _tope = DateTime(0);
  Duration _limite = Duration.zero;
  Duration? _siHabla;
  bool _hablo = false;

  Future<bool> _asegurarInit() async {
    if (_inicializado) return true;
    try {
      _inicializado = await _stt.initialize(
        onError: (_) {},
        onStatus: (_) {},
        // Cuánto se espera la versión final tras callarse: ya se tiene la
        // que se fue oyendo.
        finalTimeout: _iphone
            ? const Duration(seconds: 1)
            : SpeechToText.defaultFinalTimeout,
      );
      final p = await SharedPreferences.getInstance();
      _enTelefono = !(p.getBool(_kSinLocal) ?? false);
      if (_inicializado && !_idiomaVisto && otroIdioma == null) {
        _idiomaVisto = true;
        _idioma = elegirIdioma([
          // En Android 13 o más, sin dictado dentro del teléfono, esta
          // pregunta no se contesta nunca.
          for (final l in await _stt.locales().timeout(
            const Duration(milliseconds: 1500),
          ))
            l.localeId,
        ], iphone: _iphone);
      }
    } catch (_) {
      // Sin saber los idiomas igual se puede escuchar en el del sistema.
    }
    return _inicializado;
  }

  /// es-PE, luego un español de América, luego cualquiera. null = no se sabe:
  /// se pide es-PE y el teléfono decide. El iPhone pone su idioma primero en
  /// la lista aunque no sepa dictarlo: el es-PE no lo tiene, se usa es-419.
  @visibleForTesting
  static String? elegirIdioma(List<String> hay, {bool iphone = false}) {
    String plano(String s) => s.toLowerCase().replaceAll('_', '-');
    for (final q in [
      if (!iphone) 'es-pe',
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
      if (iphone && plano(h) == 'es-pe') continue;
      if (plano(h).split('-').first == 'es') return h;
    }
    return iphone ? 'es-419' : null;
  }

  /// ¿Hay reconocedor nativo disponible en este dispositivo?
  Future<bool> disponible() => _asegurarInit();

  /// Escucha hasta que se calla y devuelve lo dicho ('' si nada). Con
  /// [siHabla], [limite] es solo para empezar: ya hablando, vale el otro.
  Future<String> escuchar({
    Duration limite = const Duration(seconds: 90),
    Duration? siHabla,
  }) async {
    if (!await iniciarSesion(limite: limite, siHabla: siHabla)) return '';
    final s = _sesion;
    if (s == null) return '';
    final t = await s.future;
    if (identical(_sesion, s)) _sesion = null;
    return t;
  }

  /// Empieza a escuchar. `false` si no hay reconocedor o falta el permiso del
  /// micrófono ([fin] dice cuál). El texto se recoge con [terminarSesion].
  Future<bool> iniciarSesion({
    Duration limite = const Duration(seconds: 90),
    Duration? siHabla,
  }) async {
    final pedido = ++_pedido;
    fin = null;
    // Otra hoja, o esta misma, seguía escuchando: lo suyo termina con lo oído.
    final otro = _duenio;
    if (otro != null) await otro._cortar(null);
    if (!await _asegurarInit()) {
      var permiso = true;
      try {
        permiso = await _stt.hasPermission;
      } catch (_) {}
      fin = permiso ? FinDictado.sinReconocedor : FinDictado.sinPermiso;
      return false;
    }
    if (pedido != _pedido) {
      fin = FinDictado.cancelado;
      return false;
    }
    _sesion = Completer<String>();
    _duenio = this;
    _trozos.clear();
    _parcial = '';
    enVivo.value = '';
    _cerrando = false;
    _rescates = _vacias = 0;
    _limite = limite;
    _siHabla = siHabla;
    _hablo = false;
    if (_iphone) _enTelefono = false;
    _tope = DateTime.now().add(limite);
    microfonoAbierto.value = true;
    WidgetsBinding.instance.addObserver(this);
    if (await _arrancar(_primerSilencio)) return true;
    fin ??= FinDictado.sinReconocedor;
    _acabar();
    _sesion = null;
    return false;
  }

  Duration get _primerSilencio => _iphone
      ? (_limite < paraEmpezar ? _limite : paraEmpezar)
      : unaFrase
      ? pausaExtra
      : pausa;

  /// Salió de la app o entró una llamada a pantalla completa.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      unawaited(_cortar(FinDictado.interrumpido));
    }
  }

  /// Suelta el micrófono ya; lo oído queda para quien lo esperaba.
  Future<void> _cortar(FinDictado? por) async {
    final s = _sesion;
    if (s == null || s.isCompleted) return;
    fin = por;
    _cerrando = true;
    _vuelta++;
    _acabar();
    try {
      await _stt.cancel();
    } catch (_) {}
  }

  Future<bool> _arrancar(Duration silencio) async {
    final v = ++_vuelta;
    var cerrada = false;
    final desde = DateTime.now();
    void cerrar({bool conError = false}) {
      if (cerrada || v != _vuelta) return;
      cerrada = true;
      unawaited(
        _cerrarVuelta(
          conError: conError,
          cortoApple: DateTime.now().difference(desde) >= _largoApple,
        ),
      );
    }

    void vigilar() {
      _vigia?.cancel();
      _vigia = Timer(silencio + const Duration(seconds: 6), cerrar);
    }

    _stt.errorListener = (e) {
      if (v != _vuelta || cerrada) return;
      final m = e.errorMsg;
      if (_iphone) {
        // No oyó nada, o ya tiene lo que dijo: vale lo que hay.
        if (_hablo || m.contains('no_match')) return cerrar(conError: true);
        if (_rescates < 1) {
          cerrada = true;
          // Si no pudo abrir el micrófono es el mismo oído otra vez; si
          // falló el oído, el otro.
          if (!m.contains('listen_failed')) _enTelefono = !_enTelefono;
          unawaited(_reintentar(silencio));
          return;
        }
        fin = m.contains('disabled')
            ? FinDictado.dictadoApagado
            : m.contains('listen_failed')
            ? FinDictado.interrumpido
            : FinDictado.sinInternet;
        return cerrar(conError: true);
      }
      // El idioma no está descargado: se usa el reconocedor de siempre y no
      // se vuelve a intentar.
      if (_enTelefono && m.contains('language')) {
        cerrada = true;
        unawaited(_sinIdiomaEnTelefono(silencio));
        return;
      }
      if (m.contains('permission')) fin = FinDictado.sinPermiso;
      if (m.contains('language')) fin = FinDictado.sinReconocedor;
      if (m.contains('network') || m == 'error_server') {
        // Quizá ya descargó el idioma: se prueba dentro del teléfono.
        if (!_enTelefono && _rescates < 2) {
          cerrada = true;
          unawaited(_probarEnTelefono(silencio));
          return;
        }
        fin = FinDictado.sinInternet;
      }
      if (m.contains('audio') || m == 'error_client') {
        fin = FinDictado.interrumpido;
      }
      if (_rescates < 2 &&
          (m.contains('busy') ||
              m.contains('disconnected') ||
              m.contains('too_many'))) {
        cerrada = true;
        unawaited(_reintentar(silencio));
        return;
      }
      cerrar(conError: true);
    };
    _stt.statusListener = (s) {
      if (s != SpeechToText.doneStatus) return;
      // El resultado final puede llegar un instante después.
      Future<void>.delayed(const Duration(milliseconds: 350), cerrar);
    };
    try {
      vigilar();
      final suyas = await _paraOir();
      if (v != _vuelta || cerrada) return false;
      await _stt.listen(
        onResult: (r) {
          if (v != _vuelta || cerrada) return;
          vigilar();
          if (r.recognizedWords.trim().isNotEmpty) _empezoAHablar();
          if (!r.finalResult) {
            _oir(r.recognizedWords);
            return;
          }
          final versiones = [
            r.recognizedWords,
            for (final a in r.alternates)
              if (a.recognizedWords != r.recognizedWords) a.recognizedWords,
          ];
          final elegida = _elegir(versiones);
          // Hay teléfonos cuyo resultado final llega vacío o mocho.
          if (_cuantas(elegida) * 2 >= _cuantas(_parcial)) _parcial = elegida;
          cerrar();
        },
        listenOptions: SpeechListenOptions(
          partialResults: true,
          onDevice: _enTelefono,
          listenMode: ListenMode.dictation,
          cancelOnError: true,
          pauseFor: silencio,
          listenFor: _siHabla != null && _siHabla! > _queda()
              ? _siHabla!
              : _queda(),
          localeId: otroIdioma ?? _idioma ?? 'es_PE',
          contextualPhrases: suyas,
        ),
      );
      if (v == _vuelta && !cerrada) oyendo.value = true;
      return true;
    } catch (_) {
      // El iPhone avisa así cuando ese oído no existe en el teléfono.
      if (_iphone && _enTelefono && v == _vuelta) {
        _enTelefono = false;
        return _arrancar(silencio);
      }
      return false;
    }
  }

  /// La primera palabra: desde aquí manda cuánto se calla, no cuánto demoró
  /// en empezar.
  void _empezoAHablar() {
    if (_hablo) return;
    _hablo = true;
    final h = _siHabla;
    if (h != null) _tope = DateTime.now().add(h);
    if (!_iphone) return;
    try {
      _stt.changePauseFor(calla);
    } catch (_) {}
  }

  static int _cuantas(String s) =>
      s.trim().isEmpty ? 0 : s.trim().split(RegExp(r'\s+')).length;

  /// Lo que va oyendo. Algunos teléfonos, tras una pausa corta, empiezan de
  /// cero sin avisar: lo anterior se guarda como un trozo.
  void _oir(String nuevo) {
    final antes = _cuantas(_parcial), n = _cuantas(nuevo);
    if (n == 0) return;
    if (antes >= 3 &&
        n * 2 <= antes &&
        _norma(nuevo).split(' ').first != _norma(_parcial).split(' ').first) {
      _trozos.add(_parcial.trim());
    }
    _parcial = nuevo;
    _publicar();
  }

  static String _norma(String s) => s.trim().toLowerCase();

  /// Junta dos trozos sin repetir lo que el teléfono volvió a entregar.
  @visibleForTesting
  static String unir(String antes, String nuevo) {
    final a = antes.trim(), b = nuevo.trim();
    if (a.isEmpty || b.isEmpty) return a.isEmpty ? b : a;
    final pa = a.split(RegExp(r'\s+')), pb = b.split(RegExp(r'\s+'));
    final na = _norma(a).split(RegExp(r'\s+')),
        nb = _norma(b).split(RegExp(r'\s+'));
    for (var k = na.length < nb.length ? na.length : nb.length; k >= 2; k--) {
      if (listEquals(na.sublist(na.length - k), nb.sublist(0, k))) {
        return [...pa, ...pb.skip(k)].join(' ');
      }
    }
    return '$a $b';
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
    await _seguir(silencio);
  }

  Future<void> _probarEnTelefono(Duration silencio) async {
    _rescates++;
    _enTelefono = true;
    try {
      await (await SharedPreferences.getInstance()).remove(_kSinLocal);
    } catch (_) {}
    await _reintentar(silencio);
  }

  /// Otro intento, dejando que el reconocedor termine de soltarse.
  Future<void> _reintentar(Duration silencio) async {
    _rescates++;
    await Future<void>.delayed(const Duration(milliseconds: 300));
    await _seguir(silencio);
  }

  /// Escucha otra vuelta, si nadie paró mientras tanto.
  Future<void> _seguir(Duration silencio) async {
    final s = _sesion;
    if (s == null || s.isCompleted) return;
    if (_cerrando) return _acabar();
    if (!await _arrancar(silencio) && identical(_sesion, s)) _acabar();
  }

  /// Terminó una vuelta. Si dijo algo, se escucha otra vez por si sigue; si
  /// no dijo nada más, se acabó. Al empezar se perdona un silencio: tocó el
  /// micrófono y está pensando.
  Future<void> _cerrarVuelta({
    bool conError = false,
    bool cortoApple = false,
  }) async {
    final dijo = _parcial.trim();
    if (dijo.isNotEmpty) _trozos.add(dijo);
    _parcial = '';
    _publicar();
    if (_queda() < pausaExtra) {
      if (!_cerrando) fin ??= FinDictado.tope;
      return _acabar();
    }
    if (unaFrase && dijo.isNotEmpty) return _acabar();
    if (_iphone) {
      if (_cerrando || fin != null || dijo.isEmpty || !cortoApple) {
        return _acabar();
      }
      return _seguir(calla);
    }
    final piensa = dijo.isEmpty && _trozos.isEmpty && _vacias++ == 0;
    if (_cerrando || fin != null || dijo.isEmpty && !piensa) return _acabar();
    // Tras un error el complemento cancela lo suyo un instante después, y se
    // llevaría la vuelta nueva.
    if (conError) await Future<void>.delayed(const Duration(milliseconds: 80));
    await _seguir(piensa ? pausa : pausaExtra);
  }

  void _publicar() =>
      enVivo.value = [..._trozos, _parcial].fold('', unir);

  void _acabar() {
    _vigia?.cancel();
    oyendo.value = false;
    _publicar();
    if (identical(_duenio, this)) {
      _duenio = null;
      microfonoAbierto.value = false;
    }
    WidgetsBinding.instance.removeObserver(this);
    final s = _sesion;
    if (s != null && !s.isCompleted) s.complete(enVivo.value.trim());
  }

  /// Termina cuando la sesión se acaba sola (silencio, tope, llamada).
  Future<void>? get alTerminar => _sesion?.future;

  /// Para la sesión y devuelve lo reconocido. No espera más de [espera] al
  /// resultado final: si no llega, usa lo último que se escuchó.
  Future<String> terminarSesion({
    Duration espera = const Duration(milliseconds: 1500),
  }) async {
    final s = _sesion;
    _pedido++;
    if (s == null) return '';
    _cerrando = true;
    if (!s.isCompleted) {
      try {
        await _stt.stop();
      } catch (_) {}
    }
    final t = await s.future.timeout(espera, onTimeout: () => enVivo.value);
    _vuelta++;
    _acabar();
    if (identical(_sesion, s)) _sesion = null;
    return t.trim();
  }

  /// Aborta la sesión sin devolver nada. No toca la de otra hoja.
  Future<void> cancelarSesion() async {
    _pedido++;
    final s = _sesion;
    if (s == null) return;
    _vuelta++;
    fin = FinDictado.cancelado;
    final viva = !s.isCompleted;
    if (viva) s.complete('');
    _acabar();
    _sesion = null;
    if (!viva) return;
    try {
      await _stt.cancel();
    } catch (_) {}
  }

  /// Deja de escuchar ya: lo dicho hasta aquí es lo que vale.
  Future<void> detener() async {
    await terminarSesion();
  }
}
