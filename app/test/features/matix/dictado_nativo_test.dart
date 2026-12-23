// El dictado del teléfono con un reconocedor de mentira: en vivo, sin cortar
// en las pausas, con la mejor versión y con respaldo si falta el idioma.
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/asistente/entender/alternativas.dart';
import 'package:matix/features/matix/data/dictado_nativo_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

class _Oido extends Fake implements SpeechToText {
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
  }) async => true;

  @override
  Future<List<LocaleName>> locales() async => [
    LocaleName('es_ES', ''),
    LocaleName('es_PE', ''),
  ];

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
  Future<void> cancel() async {}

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

  test('parar a mano vale lo dicho aunque no llegue el resultado final', () async {
    final o = _Oido();
    final d = DictadoNativoService(stt: o);
    expect(await d.iniciarSesion(), isTrue);
    o.dice(['llamar a Ana']);
    expect(await d.terminarSesion(), 'llamar a Ana');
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
