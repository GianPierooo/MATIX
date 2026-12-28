// El dictado del teléfono con un reconocedor de mentira: en vivo, sin cortar
// en las pausas, con la mejor versión y con respaldo si falta el idioma.
import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/asistente/aprendizaje/palabras_para_oir.dart';
import 'package:matix/features/asistente/entender/alternativas.dart';
import 'package:matix/features/matix/data/dictado_nativo_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

class _Oido extends Fake implements SpeechToText {
  /// Android 13 sin dictado propio: nunca contesta qué idiomas hay.
  bool mudo = false;
  bool permiso = true;
  Completer<void>? preguntaPermiso;
  int cancelados = 0;
  final pausas = <Duration>[];

  @override
  void changePauseFor(Duration pauseFor) => pausas.add(pauseFor);
  final opciones = <SpeechListenOptions>[];
  SpeechResultListener? _oye;
  @override
  SpeechErrorListener? errorListener;
  @override
  SpeechStatusListener? statusListener;

  @override
  Future<bool> initialize({
    SpeechErrorListener? onError,
    SpeechStatusListener? onStatus,
    dynamic debugLogging = false,
    Duration finalTimeout = SpeechToText.defaultFinalTimeout,
    List<SpeechConfigOption>? options,
  }) async {
    await preguntaPermiso?.future;
    return permiso;
  }

  @override
  Future<bool> get hasPermission async => permiso;

  @override
  Future<List<LocaleName>> locales() => mudo
      ? Completer<List<LocaleName>>().future
      : Future.value([LocaleName('es_ES', ''), LocaleName('es_PE', '')]);

  @override
  // ignore: type_annotate_public_apis
  Future listen({
    SpeechResultListener? onResult,
    Duration? listenFor,
    Duration? pauseFor,
    String? localeId,
    SpeechSoundLevelChange? onSoundLevelChange,
    dynamic cancelOnError = false,
    dynamic partialResults = true,
    dynamic onDevice = false,
    ListenMode listenMode = ListenMode.confirmation,
    dynamic sampleRate = 0,
    SpeechListenOptions? listenOptions,
  }) async {
    opciones.add(listenOptions!);
    _oye = onResult;
  }

  @override
  Future<void> stop() async => statusListener?.call(SpeechToText.doneStatus);
  @override
  Future<void> cancel() async => cancelados++;
  void falla(String m) {
    errorListener!(SpeechRecognitionError(m, true));
    statusListener!(SpeechToText.doneStatus);
  }

  void dice(List<String> versiones, {bool fin = false}) => _oye!(
    SpeechRecognitionResult([
      for (final v in versiones) SpeechRecognitionWords(v, null, .9),
    ], fin ? 2 : 0),
  );
  void silencio() => statusListener!(SpeechToText.doneStatus);
}

Future<void> _espera([int ms = 0]) =>
    Future<void>.delayed(Duration(milliseconds: ms));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('muestra en vivo, junta tras una pausa y termina al callarse', () async {
    final o = _Oido();
    final d = DictadoNativoService(stt: o);
    final texto = d.escuchar();
    await _espera(20);
    expect(o.opciones.single.localeId, 'es_PE');
    expect(o.opciones.single.onDevice, isTrue);
    expect(o.opciones.single.partialResults, isTrue);

    o.dice(['gasté 25']);
    expect(d.enVivo.value, 'gasté 25');
    o.dice(['gasté 25 en taxi'], fin: true);
    await _espera(20);
    expect(o.opciones, hasLength(2), reason: 'la pausa no corta');
    o.dice(['y comprar pan']);
    expect(d.enVivo.value, 'gasté 25 en taxi y comprar pan');
    o.dice(['y comprar pan'], fin: true);
    await _espera(20);
    o.silencio();
    expect(await texto, 'gasté 25 en taxi y comprar pan');
  });

  test('sin el idioma en el teléfono usa el de siempre y se acuerda', () async {
    final o = _Oido();
    final d = DictadoNativoService(stt: o);
    final texto = d.escuchar();
    await _espera(20);
    o.errorListener!(SpeechRecognitionError('error_language_unavailable', true));
    await _espera(20);
    expect(o.opciones.last.onDevice, isFalse);
    o.dice(['comprar pan'], fin: true);
    await _espera(20);
    o.silencio();
    expect(await texto, 'comprar pan');

    final o2 = _Oido();
    await DictadoNativoService(stt: o2).iniciarSesion();
    expect(o2.opciones.single.onDevice, isFalse);
  });

  test('en inglés, una frase y termina, sin tocar lo del español', () async {
    final o = _Oido();
    final d = DictadoNativoService(stt: o, otroIdioma: 'en_US', unaFrase: true);
    final texto = d.escuchar();
    await _espera(20);
    expect(o.opciones.single.localeId, 'en_US');
    o.errorListener!(SpeechRecognitionError('error_language_unavailable', true));
    await _espera(20);
    o.dice(['I live in Lima'], fin: true);
    expect(await texto, 'I live in Lima');

    final o2 = _Oido();
    final es = DictadoNativoService(stt: o2);
    await es.iniciarSesion();
    expect(o2.opciones.single.onDevice, isTrue);
    expect(o2.opciones.single.localeId, 'es_PE');
    await es.terminarSesion();
  });

  test('parar a mano vale lo dicho aunque no llegue el resultado final', () async {
    final o = _Oido();
    final d = DictadoNativoService(stt: o);
    expect(await d.iniciarSesion(), isTrue);
    o.dice(['llamar a Ana']);
    expect(await d.terminarSesion(), 'llamar a Ana');
  });

  group('casos reales', () {
    Future<(DictadoNativoService, _Oido, Future<String>)> abre() async {
      final o = _Oido();
      final d = DictadoNativoService(stt: o);
      final t = d.escuchar();
      await _espera(20);
      return (d, o, t);
    }

    test('pensar antes de hablar no lo cierra', () async {
      final (d, o, t) = await abre();
      o.falla('error_speech_timeout');
      await _espera(120);
      expect(o.opciones, hasLength(2));
      o.dice(['comprar pan'], fin: true);
      await _espera(20);
      o.silencio();
      expect(await t, 'comprar pan');
      expect(d.fin, isNull);
    });

    test('callado del todo termina, sin quedarse escuchando', () async {
      final (_, o, t) = await abre();
      o.falla('error_no_match');
      await _espera(120);
      o.falla('error_no_match');
      expect(await t, '');
      expect(DictadoNativoService.microfonoAbierto.value, isFalse);
    });

    test('la segunda vuelta que repite no duplica', () async {
      final (_, o, t) = await abre();
      o.dice(['mañana pago 80 de internet'], fin: true);
      await _espera(20);
      o.dice(['de internet y comprar pan'], fin: true);
      await _espera(20);
      o.silencio();
      expect(await t, 'mañana pago 80 de internet y comprar pan');
    });

    test('unir trozos', () {
      const u = DictadoNativoService.unir;
      expect(u('gasté 20', 'gasté 20 en pan'), 'gasté 20 en pan');
      expect(u('dos panes', 'dos panes'), 'dos panes');
      // Una sola palabra igual puede ser de verdad.
      expect(u('son 20', '20 soles'), 'son 20 20 soles');
    });

    test('el final que llega vacío o mocho no borra lo oído', () async {
      final (_, o, t) = await abre();
      o.dice(['le debo cincuenta a Luis para el viernes']);
      o.dice([''], fin: true);
      await _espera(20);
      o.silencio();
      expect(await t, 'le debo cincuenta a Luis para el viernes');
    });

    test('si tras una pausa empieza de cero, guarda lo anterior', () async {
      final (_, o, t) = await abre();
      o.dice(['mañana pago ochenta de internet']);
      o.dice(['comprar']);
      o.dice(['comprar pan'], fin: true);
      await _espera(20);
      o.silencio();
      expect(await t, 'mañana pago ochenta de internet comprar pan');
    });

    test('corregirse a sí mismo no parte la frase', () async {
      final (_, o, t) = await abre();
      o.dice(['gasté 20 en taxis y']);
      o.dice(['gasté 20']);
      o.dice(['gasté 20 en taxi'], fin: true);
      await _espera(20);
      o.silencio();
      expect(await t, 'gasté 20 en taxi');
    });

    test('sin permiso lo dice', () async {
      final o = _Oido()..permiso = false;
      final d = DictadoNativoService(stt: o);
      expect(await d.escuchar(), '');
      expect(d.fin, FinDictado.sinPermiso);
      expect(DictadoNativoService.microfonoAbierto.value, isFalse);
    });

    test('parar mientras pregunta el permiso no abre el micrófono', () async {
      final o = _Oido()..preguntaPermiso = Completer();
      final d = DictadoNativoService(stt: o);
      final t = d.escuchar();
      await _espera(20);
      await d.detener();
      o.preguntaPermiso!.complete();
      expect(await t, '');
      expect(o.opciones, isEmpty);
    });

    test('tocar dos veces no deja a nadie esperando', () async {
      final (d, o, t) = await abre();
      o.dice(['comprar pan']);
      final t2 = d.escuchar();
      expect(await t, 'comprar pan');
      await _espera(20);
      await d.cancelarSesion();
      expect(await t2, '');
    });

    test('cerrar una hoja no corta el dictado de otra', () async {
      final (_, o, t) = await abre();
      await DictadoNativoService(stt: o).cancelarSesion();
      expect(o.cancelados, 0);
      o.dice(['comprar pan'], fin: true);
      await _espera(20);
      o.silencio();
      expect(await t, 'comprar pan');
    });

    test('sin internet: prueba en el teléfono y si no, avisa', () async {
      SharedPreferences.setMockInitialValues({
        'dictado_sin_idioma_en_telefono': true,
      });
      final (d, o, t) = await abre();
      expect(o.opciones.single.onDevice, isFalse);
      o.dice(['comprar pan']);
      o.falla('error_network');
      await _espera(450);
      expect(o.opciones.last.onDevice, isTrue);
      o.errorListener!(SpeechRecognitionError('error_language_unavailable', true));
      await _espera(50);
      o.falla('error_network');
      expect(await t, 'comprar pan');
      expect(d.fin, FinDictado.sinInternet);
    });

    test('ocupado: lo intenta otra vez', () async {
      final (_, o, t) = await abre();
      o.falla('error_busy');
      await _espera(450);
      expect(o.opciones, hasLength(2));
      o.dice(['comprar pan'], fin: true);
      await _espera(20);
      o.silencio();
      expect(await t, 'comprar pan');
    });

    test('una llamada o salir de la app: vale lo oído y suelta el micrófono', () async {
      final (d, o, t) = await abre();
      expect(DictadoNativoService.microfonoAbierto.value, isTrue);
      o.dice(['le debo 50 a']);
      d.didChangeAppLifecycleState(AppLifecycleState.paused);
      expect(await t, 'le debo 50 a');
      expect(d.fin, FinDictado.interrumpido);
      expect(o.cancelados, 1);
      expect(DictadoNativoService.microfonoAbierto.value, isFalse);
    });

    test('se acaba el tiempo: guarda lo dicho y avisa', () async {
      final o = _Oido();
      final d = DictadoNativoService(stt: o);
      final t = d.escuchar(limite: const Duration(seconds: 2));
      await _espera(20);
      o.dice(['comprar pan'], fin: true);
      expect(await t, 'comprar pan');
      expect(d.fin, FinDictado.tope);
    });

    test('el teléfono no contesta qué idiomas tiene: igual escucha', () async {
      DictadoNativoService.olvidarIdioma();
      final o = _Oido()..mudo = true;
      final d = DictadoNativoService(stt: o);
      expect(await d.iniciarSesion(), isTrue);
      expect(o.opciones.single.localeId, 'es_PE');
      await d.cancelarSesion();
    });
  });

  group('iPhone', () {
    DictadoNativoService iphone(_Oido o) =>
        DictadoNativoService(stt: o, iphone: true);

    test('escucha de corrido con el oído normal, sin reabrir', () async {
      final o = _Oido();
      final d = iphone(o);
      final texto = d.escuchar();
      expect(d.oyendo.value, isFalse, reason: 'aún no abre el micrófono');
      await _espera(20);
      expect(d.oyendo.value, isTrue);
      expect(o.opciones.single.onDevice, isFalse);
      expect(o.opciones.single.pauseFor, DictadoNativoService.paraEmpezar);
      o.dice(['qué tengo']);
      o.dice(['qué tengo mañana']);
      expect(o.pausas, [d.calla], reason: 'una vez, con la primera palabra');
      o.dice(['qué tengo mañana'], fin: true);
      expect(await texto, 'qué tengo mañana');
      expect(o.opciones, hasLength(1));
      expect(d.oyendo.value, isFalse);
    });

    test('callado: termina sin abrirlo de nuevo', () async {
      final o = _Oido();
      final texto = iphone(o).escuchar();
      await _espera(20);
      o.falla('error_no_match');
      expect(await texto, '');
      expect(o.opciones, hasLength(1));
    });

    test('si falla el oído prueba el otro; si no, lo dice', () async {
      final o = _Oido();
      final d = iphone(o);
      final texto = d.escuchar();
      await _espera(20);
      o.falla('error_unknown (300)');
      await _espera(350);
      expect(o.opciones.last.onDevice, isTrue);
      o.falla('error_assets_not_installed');
      expect(await texto, '');
      expect(d.fin, FinDictado.sinInternet);
      // La próxima vuelve a empezar por el normal.
      final otra = d.escuchar();
      await _espera(20);
      expect(o.opciones.last.onDevice, isFalse);
      o.dice(['hola'], fin: true);
      expect(await otra, 'hola');
    });

    test('un error con algo ya dicho no lo pierde', () async {
      final o = _Oido();
      final texto = iphone(o).escuchar();
      await _espera(20);
      o.dice(['comprar pan']);
      o.falla('error_unknown (300)');
      expect(await texto, 'comprar pan');
    });

    test('dictado apagado en Ajustes lo dice', () async {
      final o = _Oido();
      final d = iphone(o);
      final texto = d.escuchar();
      await _espera(20);
      o.falla('error_speech_recognizer_disabled');
      await _espera(350);
      o.falla('error_speech_recognizer_disabled');
      expect(await texto, '');
      expect(d.fin, FinDictado.dictadoApagado);
    });

    test('empezar tiene su tiempo; ya hablando, otro más largo', () async {
      final o = _Oido();
      final d = iphone(o);
      final texto = d.escuchar(
        limite: const Duration(seconds: 7),
        siHabla: const Duration(seconds: 50),
      );
      await _espera(20);
      expect(o.opciones.single.pauseFor, const Duration(seconds: 7));
      expect(o.opciones.single.listenFor, const Duration(seconds: 50));
      o.dice(['ya'], fin: true);
      expect(await texto, 'ya');
    });

    test('el idioma: el es-PE del iPhone no sabe dictar', () {
      String? e(List<String> l) =>
          DictadoNativoService.elegirIdioma(l, iphone: true);
      expect(e(['es-PE', 'es-MX', 'es-419']), 'es-419');
      expect(e(['es-PE', 'en-US']), 'es-419');
    });
  });

  test('sus palabras para oír: sin repetir, sin montos y con tope', () {
    expect(
      ordenarParaOir([
        ['Tambora', 'tambora', 'ab', 'recibo 120'],
        ['una frase muy larga que no es un nombre', 'Jimena'],
      ]),
      ['Tambora', 'Jimena'],
    );
    expect(
      ordenarParaOir([
        for (var i = 0; i < 200; i++)
          ['x${String.fromCharCode(97 + i % 26)}${String.fromCharCode(97 + i ~/ 26)}'],
      ]),
      hasLength(maxPalabrasParaOir),
    );
  });

  group('sus palabras para el reconocedor', () {
    Future<List<String>?> manda(Future<bool> Function() sinRed) async {
      final o = _Oido();
      final d = DictadoNativoService(
        stt: o,
        palabras: () => ['Tambora', 'Carla'],
        oyeSinRed: sinRed,
      );
      expect(await d.iniciarSesion(), isTrue);
      final r = o.opciones.single.contextualPhrases;
      await d.cancelarSesion();
      return r;
    }

    test('van si se oye dentro del teléfono', () async {
      expect(await manda(() async => true), ['Tambora', 'Carla']);
    });

    test('no salen si se oye por internet o no se sabe', () async {
      expect(await manda(() async => false), isNull);
      expect(await manda(() async => throw Exception('no sé')), isNull);
      expect(await manda(() => Completer<bool>().future), isNull);
      SharedPreferences.setMockInitialValues({
        'dictado_sin_idioma_en_telefono': true,
      });
      expect(await manda(() async => true), isNull);
    });
  });

  test('elige la versión que mejor se entiende', () {
    final ahora = DateTime.utc(2026, 12, 17, 10);
    expect(
      mejorAlternativa(['haste 20 en taxi', 'gasté 20 en taxi'], ahora),
      'gasté 20 en taxi',
    );
    // Si las dos se entienden, la primera del teléfono.
    expect(
      mejorAlternativa(['gasté 20 en taxi', 'gasté 30 en taxi'], ahora),
      'gasté 20 en taxi',
    );
  });
}
