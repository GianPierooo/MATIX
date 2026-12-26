import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/matix/data/tts_service.dart';

/// La voz de Matix es la del teléfono, sin red.
class _VozFake implements VozDispositivo {
  _VozFake({this.ok = true});
  final bool ok;
  final dichos = <String>[];
  int detenido = 0;

  @override
  Future<bool> hablar(String texto) async {
    dichos.add(texto);
    return ok;
  }

  @override
  Future<bool> hablarYEsperar(String texto) async {
    dichos.add(texto);
    return ok;
  }

  @override
  Future<void> detener() async => detenido++;

  @override
  Future<bool> preparar() async => ok;

  @override
  String? get idiomaActivo => ok ? 'es-419' : null;
}

void main() {
  test('hablar lee con la voz del teléfono y avisa al empezar', () async {
    final voz = _VozFake();
    final tts = TtsService(vozDispositivo: voz);
    var inicio = 0;
    await tts.hablar('  hola Gian  ', onInicio: () => inicio++);
    expect(voz.dichos, ['hola Gian']);
    expect(inicio, 1);
    expect(voz.detenido, 1, reason: 'corta lo anterior antes de hablar');
  });

  test('texto vacío no habla', () async {
    final voz = _VozFake();
    await TtsService(vozDispositivo: voz).hablar('   ');
    expect(voz.dichos, isEmpty);
  });

  test('si el motor no puede hablar, no lanza', () async {
    final voz = _VozFake(ok: false);
    await TtsService(vozDispositivo: voz).hablar('hola');
    expect(voz.dichos, ['hola']);
  });

  test('detener corta la voz', () async {
    final voz = _VozFake();
    await TtsService(vozDispositivo: voz).detener();
    expect(voz.detenido, 1);
  });
}
