// El aviso `hablando`: verdadero solo mientras suena la voz de Matix.
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/matix/data/tts_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final canal = const MethodChannel('flutter_tts');
  bool hablando() => VozDispositivoFlutterTts.hablando.value;
  dynamic Function()? alHablar;

  void motor(WidgetTester t) {
    SharedPreferences.setMockInitialValues({});
    alHablar = () => 1;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      canal,
      (c) async => switch (c.method) {
        'isLanguageAvailable' => true,
        'speak' => alHablar!(),
        _ => 1,
      },
    );
  }

  Future<void> avisa(WidgetTester t, String que) =>
      t.binding.defaultBinaryMessenger.handlePlatformMessage(
        'flutter_tts',
        const StandardMethodCodec().encodeMethodCall(MethodCall(que, 'x')),
        (_) {},
      );

  testWidgets('al empezar y al terminar', (t) async {
    motor(t);
    final v = VozDispositivoFlutterTts();
    await v.preparar();
    expect(hablando(), isFalse, reason: 'preparar no es hablar');
    final fin = v.hablarYEsperar('hola');
    await t.pump();
    expect(hablando(), isTrue);
    await avisa(t, 'speak.onStart');
    await avisa(t, 'speak.onComplete');
    expect(await fin, isTrue);
    expect(hablando(), isFalse);
  });

  testWidgets('al cancelar y al fallar', (t) async {
    motor(t);
    final v = VozDispositivoFlutterTts();
    await v.hablar('hola');
    expect(hablando(), isTrue);
    await v.detener();
    expect(hablando(), isFalse);

    await v.hablar('hola');
    await avisa(t, 'speak.onError');
    expect(hablando(), isFalse);

    alHablar = () => 0;
    expect(await v.hablar('hola'), isFalse);
    expect(hablando(), isFalse);
    expect(await v.hablarYEsperar('hola'), isFalse);
    expect(hablando(), isFalse);

    alHablar = () => throw PlatformException(code: 'x');
    expect(await v.hablar('hola'), isFalse);
    expect(hablando(), isFalse);
    expect(await v.hablarYEsperar('hola'), isFalse);
    expect(hablando(), isFalse);
  });

  testWidgets('una frase corta a otra: el corte tardío no la calla', (t) async {
    motor(t);
    final v = VozDispositivoFlutterTts();
    await v.hablar('uno');
    await v.hablar('dos');
    await avisa(t, 'speak.onCancel');
    await avisa(t, 'speak.onStart');
    expect(hablando(), isTrue);
    await avisa(t, 'speak.onComplete');
    expect(hablando(), isFalse);
  });

  testWidgets('si el motor nunca avisa que terminó, no se queda', (t) async {
    motor(t);
    await VozDispositivoFlutterTts().hablar('hola');
    expect(hablando(), isTrue);
    await t.pump(const Duration(seconds: 4));
    expect(hablando(), isFalse);
  });

  testWidgets('vale para todas las voces de la app', (t) async {
    motor(t);
    final a = VozDispositivoFlutterTts(), b = VozDispositivoFlutterTts();
    await a.preparar();
    await b.preparar();
    await a.hablar('hola');
    expect(hablando(), isTrue);
    // El motor solo le contesta a la última que se creó.
    await avisa(t, 'speak.onComplete');
    expect(hablando(), isFalse);
  });

  testWidgets('tras hablar inglés, la siguiente frase vuelve al español', (
    t,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final idiomas = <String>[];
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, (c) async {
      if (c.method == 'setLanguage') idiomas.add(c.arguments as String);
      return c.method == 'isLanguageAvailable' ? true : 1;
    });
    final matix = VozDispositivoFlutterTts();
    await matix.preparar();
    // Otra instancia: el motor es uno solo.
    final fin = VozDispositivoFlutterTts().hablarEn('Hello', 'en-US');
    await t.pump();
    await avisa(t, 'speak.onComplete');
    expect(await fin, isTrue);
    await matix.hablar('hola');
    expect(idiomas, ['es-419', 'en-US', 'es-419']);
    await matix.detener();
  });

  testWidgets('sin voz en ese idioma no habla', (t) async {
    motor(t);
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      canal,
      (c) async => c.method == 'isLanguageAvailable' ? false : 1,
    );
    expect(await VozDispositivoFlutterTts().hablarEn('Hi', 'en-US'), isFalse);
    expect(hablando(), isFalse);
  });
}
