import 'dart:async';

import 'package:flutter/foundation.dart' show ValueNotifier, debugPrint;
import 'package:flutter_tts/flutter_tts.dart';

import 'voz_config.dart';

/// Voz NATIVA del teléfono. Interfaz chica para poder inyectar un fake en
/// tests.
abstract class VozDispositivo {
  /// Lee `texto` con la voz del teléfono SIN esperar a que termine (modo
  /// interrumpible: una nueva `hablar` corta la anterior). Para la cámara en
  /// vivo. Devuelve `true` si arrancó a hablar.
  Future<bool> hablar(String texto);

  /// Lee `texto` y RESUELVE cuando el audio TERMINA (o lo cortó `detener`).
  /// Para el chat / manos libres / briefings / cierre, donde el flujo espera a
  /// que Matix termine de hablar antes de seguir. Devuelve `true` si habló.
  Future<bool> hablarYEsperar(String texto);

  Future<void> detener();

  /// Inicializa el motor EAGER (idioma + voz/tono/velocidad de la config
  /// centralizada `VozConfig`). Idempotente. Devuelve true si quedó listo para
  /// hablar de inmediato. Hacerlo al arrancar/abrir pantalla evita que la
  /// primera frase pague la latencia de configuración.
  Future<bool> preparar();

  /// El último idioma TTS que se logró setear (`es-419`, `es-PE`, …). Útil para
  /// diagnosticar en qué locale habla el motor. Null si nada.
  String? get idiomaActivo;
}

/// Implementación real con `flutter_tts` (motor TTS del sistema).
///
/// Optimizada para narración EN VIVO (cámara): idioma con fallback Latam-first,
/// volumen y rate altos, modo FLUSH (una `speak` nueva CORTA la anterior), y
/// `awaitSpeakCompletion(false)` para que `speak()` retorne ya y el caller
/// pueda interrumpir al siguiente frame sin esperar a que termine la frase.
///
/// La instancia de `FlutterTts` es LAZY (requiere el binding de Flutter, no
/// existe en tests). `preparar()` es idempotente y se debe llamar al abrir la
/// pantalla — antes el config corría dentro de `hablar()` y la primera frase
/// pagaba la latencia.
class VozDispositivoFlutterTts implements VozDispositivo {
  VozDispositivoFlutterTts({VozPrefs? prefs}) : _prefs = prefs ?? VozPrefs();

  /// Matix está hablando en alguna parte de la app: los efectos callan y el
  /// ambiente baja. Es de todas las instancias porque el motor es uno solo.
  static final ValueNotifier<bool> hablando = ValueNotifier(false);

  /// Por si el motor nunca avisa que terminó.
  static Timer? _seguroHabla;

  static void _habla(String texto) {
    _seguroHabla?.cancel();
    _seguroHabla = Timer(_tope(texto) * 1.5, _callo);
    hablando.value = true;
  }

  /// El motor (uno solo para toda la app) quedó hablando otro idioma: antes
  /// de la siguiente frase en español hay que devolverlo.
  static bool _enOtroIdioma = false;

  static void _callo() {
    _seguroHabla?.cancel();
    _seguroHabla = null;
    hablando.value = false;
  }

  /// Cuánto puede durar una frase: ~12 letras por segundo y margen.
  static Duration _tope(String texto) =>
      Duration(milliseconds: (texto.length * 90).clamp(2000, 60000));

  /// La última frase pedida, para volver a marcarla cuando arranca.
  static String _frase = '';

  final VozPrefs _prefs;
  FlutterTts? _instancia;
  FlutterTts get _tts => _instancia ??= FlutterTts();
  bool _configurado = false;
  String? _idiomaActivo;
  // Completer que resuelve cuando la frase TERMINA de sonar (lo dispara el
  // completion/cancel/error handler). Lo usa `hablarYEsperar`. Para la cámara
  // (`hablar`) no se setea → su completion no espera a nadie.
  Completer<void>? _finHabla;
  bool _handlersListos = false;

  /// Orden de intento: español Latam primero (el motor del Honor del user suele
  /// venir con `es-419`/`es-PE` y NO con `es-ES`). Antes solo intentábamos
  /// `es-ES` y, si el motor no lo tenía, `setLanguage` lanzaba y la voz quedaba
  /// muda sin un mensaje claro.
  static const List<String> _idiomasEnOrden = [
    'es-419', // Latin American Spanish
    'es-PE',
    'es-MX',
    'es-US',
    'es-CO',
    'es-AR',
    'es-ES',
  ];

  @override
  String? get idiomaActivo => _idiomaActivo;

  void _instalarHandlers() {
    if (_handlersListos) return;
    void resolver() {
      _callo();
      final c = _finHabla;
      if (c != null && !c.isCompleted) c.complete();
      _finHabla = null;
    }

    // El "cortada" de la frase anterior puede llegar con la nueva ya pedida:
    // al arrancar la nueva se vuelve a marcar.
    _tts.setStartHandler(() => _habla(_frase));
    _tts.setCompletionHandler(resolver);
    _tts.setCancelHandler(resolver);
    _tts.setErrorHandler((_) => resolver());
    _handlersListos = true;
  }

  @override
  Future<bool> preparar() async {
    if (_configurado) return true;
    try {
      _instalarHandlers();
      // Config CENTRALIZADA: tono y velocidad salen de `VozConfig` (misma para
      // toda la app). Si el storage no tiene nada, usa los defaults del modelo.
      VozConfig cfg;
      try {
        cfg = await _prefs.cargar();
      } catch (_) {
        cfg = const VozConfig();
      }
      await _tts.setVolume(1.0);
      await _tts.setSpeechRate(cfg.rate);
      await _tts.setPitch(cfg.pitch);
      // Modo FLUSH: una nueva `speak()` corta la anterior. Si el motor no lo
      // soporta (algún OEM raro), no es fatal: caemos a `stop()` antes de cada
      // speak. Por eso va en try/catch.
      try {
        await _tts.setQueueMode(0);
      } catch (_) {}
      // FALSO: `speak()` retorna al ENCOLAR, no al terminar. La cámara lo
      // necesita así (interrumpible); el chat usa `hablarYEsperar`, que espera
      // el handler de completion. (No mezclamos con awaitSpeakCompletion(true)
      // para no romper el modo interrumpible de la cámara.)
      await _tts.awaitSpeakCompletion(false);
      // Idioma: primero el preferido disponible, sin lanzar si no está.
      _idiomaActivo = await _setearPrimerIdiomaDisponible();
      if (_idiomaActivo == null) {
        debugPrint('[tts][dispositivo] ningún idioma es-* disponible en el motor');
        return false;
      }
      // Voz elegida por el usuario (Ajustes → Voz de Matix), si la hay. Es lo
      // que unifica el TIMBRE en todos los puntos. Si no eligió, queda la voz
      // por defecto del motor para el idioma.
      await _aplicarVozElegida(cfg);
      _enOtroIdioma = false;
      debugPrint('[tts][dispositivo] preparado (lang=$_idiomaActivo, voz=${cfg.voiceName ?? "default"})');
      _configurado = true;
      return true;
    } catch (e) {
      debugPrint('[tts][dispositivo] preparar falló: $e');
      return false;
    }
  }

  Future<void> _aplicarVozElegida(VozConfig cfg) async {
    if (!cfg.tieneVozElegida) return;
    try {
      await _tts.setVoice({
        'name': cfg.voiceName!,
        if ((cfg.locale ?? '').isNotEmpty) 'locale': cfg.locale!,
      });
    } catch (e) {
      // Voz ya no disponible (se desinstaló): seguimos con la del idioma.
      debugPrint('[tts][dispositivo] setVoice falló (${cfg.voiceName}): $e');
    }
  }

  /// Voces del dispositivo en español, ordenadas (mejor primero). Para el
  /// ajuste "Voz de Matix". Vacío si el motor no expone voces.
  Future<List<VozDisponible>> voces() async {
    try {
      final crudas = await _tts.getVoices as List<dynamic>?;
      return vocesEspanol(normalizarVoces(crudas));
    } catch (e) {
      debugPrint('[tts][dispositivo] getVoices falló: $e');
      return const [];
    }
  }

  /// Re-aplica una `VozConfig` AL VUELO (tras elegir en Ajustes / para "probar
  /// voz"). No persiste (de eso se encarga `VozPrefs`); solo configura el motor.
  Future<void> aplicar(VozConfig cfg) async {
    final c = cfg.saneada;
    if (!_configurado) await preparar();
    try {
      await _tts.setSpeechRate(c.rate);
      await _tts.setPitch(c.pitch);
      await _aplicarVozElegida(c);
    } catch (e) {
      debugPrint('[tts][dispositivo] aplicar falló: $e');
    }
  }

  /// Intenta cada idioma del orden hasta que uno responde "disponible". Devuelve
  /// el que quedó seteado o null si ninguno aplicó.
  Future<String?> _setearPrimerIdiomaDisponible() async {
    for (final lang in _idiomasEnOrden) {
      try {
        final disp = await _tts.isLanguageAvailable(lang);
        if (disp != true) continue;
        final r = await _tts.setLanguage(lang);
        // Android: 1 = OK. Algunos motores devuelven null en éxito.
        if (r == 1 || r == null) return lang;
      } catch (_) {
        // Sigue con el próximo.
      }
    }
    // Último recurso: intentar `es-ES` a ciegas (algunos motores no implementan
    // isLanguageAvailable y siempre lo reportan como false).
    try {
      final r = await _tts.setLanguage('es-ES');
      if (r == 1 || r == null) return 'es-ES';
    } catch (_) {}
    return null;
  }

  @override
  Future<bool> hablar(String texto) async {
    try {
      if (_enOtroIdioma) _configurado = false;
      if (!_configurado) {
        final ok = await preparar();
        if (!ok) return false;
      }
      // En modo FLUSH `stop()` no haría falta, pero algunos motores no respetan
      // el queueMode al pie de la letra; con esto garantizamos interrupción.
      await _tts.stop();
      _habla(_frase = texto);
      final r = await _tts.speak(texto);
      final ok = r == null || r == 1;
      if (!ok) _callo();
      return ok;
    } catch (e) {
      _callo();
      debugPrint('[tts][dispositivo] speak falló: $e');
      return false;
    }
  }

  /// Lee [texto] en otro [idioma] ('en-US') y resuelve cuando termina.
  /// [velocidad]: 0.5 es la normal. `false` si el teléfono no tiene esa voz.
  /// La siguiente frase en español devuelve el motor a la voz de Matix.
  Future<bool> hablarEn(
    String texto,
    String idioma, {
    double velocidad = 0.5,
  }) async {
    try {
      _instalarHandlers();
      await _tts.stop();
      if (await _tts.isLanguageAvailable(idioma) != true) return false;
      _enOtroIdioma = true;
      await _tts.setLanguage(idioma);
      await _tts.setPitch(1);
      await _tts.setVolume(1);
      await _tts.setSpeechRate(velocidad);
      await _tts.awaitSpeakCompletion(false);
      final fin = _finHabla = Completer<void>();
      _habla(_frase = texto);
      final r = await _tts.speak(texto);
      if (r != null && r != 1) {
        _finHabla = null;
        _callo();
        return false;
      }
      await fin.future.timeout(_tope(texto) * 2, onTimeout: () {});
      return true;
    } catch (e) {
      debugPrint('[tts][dispositivo] hablarEn falló: $e');
      _finHabla = null;
      _callo();
      return false;
    }
  }

  @override
  Future<bool> hablarYEsperar(String texto) async {
    try {
      if (_enOtroIdioma) _configurado = false;
      if (!_configurado) {
        final ok = await preparar();
        if (!ok) return false;
      }
      await _tts.stop();
      final fin = _finHabla = Completer<void>();
      _habla(_frase = texto);
      final r = await _tts.speak(texto);
      if (r != null && r != 1) {
        _finHabla = null;
        _callo();
        return false;
      }
      // Espera a que el handler de completion resuelva. Tope de seguridad por
      // si el motor no dispara el handler (algún OEM), para no colgar el flujo
      // manos-libres.
      await fin.future.timeout(_tope(texto), onTimeout: () {});
      return true;
    } catch (e) {
      debugPrint('[tts][dispositivo] hablarYEsperar falló: $e');
      _finHabla = null;
      _callo();
      return false;
    }
  }

  @override
  Future<void> detener() async {
    if (_instancia == null) return; // no instanciar solo para parar
    try {
      await _instancia!.stop();
    } catch (_) {}
    _callo();
    // Resuelve cualquier `hablarYEsperar` en curso (el stop no siempre dispara
    // el cancel handler en todos los motores).
    final c = _finHabla;
    if (c != null && !c.isCompleted) c.complete();
    _finHabla = null;
  }
}

/// Contrato del TTS (permite inyectar un fake en tests).
abstract class TtsBase {
  /// Lee `texto` con la voz de Matix. `onInicio` se llama cuando empieza a
  /// sonar. Devuelve cuando el audio termina (o lo cortó `detener`).
  Future<void> hablar(String texto, {void Function()? onInicio});

  /// Corta la lectura y resuelve el `hablar` en curso.
  Future<void> detener();

  Future<void> dispose();
}

/// La voz de Matix: la del teléfono (gratis, sin red). Si el motor no puede
/// hablar, se queda en silencio: el texto ya está en pantalla.
class TtsService implements TtsBase {
  TtsService({VozDispositivo? vozDispositivo})
    : _voz = vozDispositivo ?? VozDispositivoFlutterTts();

  final VozDispositivo _voz;

  @override
  Future<void> hablar(String texto, {void Function()? onInicio}) async {
    final t = texto.trim();
    if (t.isEmpty) return;
    await _voz.detener();
    onInicio?.call();
    await _voz.hablarYEsperar(t);
  }

  @override
  Future<void> detener() => _voz.detener();

  @override
  Future<void> dispose() => detener();
}
