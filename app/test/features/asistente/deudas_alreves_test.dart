// "Es al revés, ella me debe a mí": se voltea lo recién anotado; si hay duda,
// se pregunta y no se toca nada. Y quitar una alarma del Reloj, que no se puede.
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/asistente/entender/direccion_dicha.dart';
import 'package:matix/features/finanzas/domain/deudas.dart';
import 'package:matix/features/matix/data/matix_chat_local.dart' show MatixChatLocal;

import 'voz_chat.dart';

Future<MundoVoz> _dice(List<String> dichos, {bool confirma = true, bool hayReloj = true}) async {
  final m = MundoVoz(conversa: true, confirma: confirma)..hayReloj = hayReloj;
  for (final d in dichos) {
    await m.correr(d);
  }
  return m;
}

List<(String, DireccionDeuda, double)> _deudas(MundoVoz m) =>
    [for (final d in m.deudas.lista) (d.persona, d.direccion, d.monto)];

void main() {
  const debo = DireccionDeuda.debo, meDeben = DireccionDeuda.meDeben;

  for (final (dichos, espera) in <(List<String>, List<(String, DireccionDeuda, double)>)>[
    (['le debo 40 a Rosa', 'es al revés, ella me debe a mí'], [('Rosa', meDeben, 40)]),
    (['Hugo me debe 25', 'no, yo le debo a él'], [('Hugo', debo, 25)]),
    (['le presté 70 a Karina', 'no, ella me prestó a mí y eran 90'], [('Karina', debo, 90)]),
    (['Rosa me debe 20 y Hugo me debe 30', 'lo de Hugo es al revés'], [('Rosa', meDeben, 20), ('Hugo', debo, 30)]),
    (['le debo 40 a Rosa, no, al revés, ella me debe'], [('Rosa', meDeben, 40)]),
    // Deuda nueva: no voltea la otra.
    (['le debo 40 a Rosa', 'Hugo me debe 20'], [('Rosa', debo, 40), ('Hugo', meDeben, 20)]),
  ]) {
    test(dichos.join(' // '), () async {
      final m = await _dice([...dichos, MatixChatLocal.guardarTarjeta]);
      expect(_deudas(m), unorderedEquals(espera));
    });
  }

  test('ya guardada: quita la de antes y guarda la volteada', () async {
    final m = await _dice(['le debo 40 a Rosa', 'es al revés, ella me debe a mí'], confirma: false);
    expect(_deudas(m), [('Rosa', meDeben, 40.0)]);
  });

  test('dos y «al revés» a secas: pregunta cuál y no cambia nada', () async {
    final m = await _dice(['Rosa me debe 20 y Hugo me debe 30', 'es al revés']);
    expect(m.ultimo.respuesta, contains('¿Cuál'));
    expect(m.ultimo.opciones!.opciones, hasLength(3));
    await m.correr('la de Rosa');
    await m.correr(MatixChatLocal.guardarTarjeta);
    expect(_deudas(m), unorderedEquals([('Rosa', debo, 20.0), ('Hugo', meDeben, 30.0)]));
  });

  test('sin deuda reciente lo dice y no inventa', () async {
    final m = await _dice(['es al revés, ella me debe a mí']);
    expect(m.ultimo.respuesta, contains('No tengo ninguna deuda'));
    expect(m.deudas.lista, isEmpty);
  });

  test('lo que no habla de quién debe no es una corrección', () {
    for (final f in ['no me gusta', 'y además Pedro me debe 20', 'él me debe un favor', '¿cuánto me debe Rosa?', 'ya le pagué a Rosa']) {
      expect(leerLados(f, ['Rosa']), isNull, reason: f);
    }
  });

  test('«me debe doce cincuenta» es 12.50', () async {
    final m = await _dice(['Hugo me debe doce cincuenta'], confirma: false);
    expect(_deudas(m), [('Hugo', meDeben, 12.5)]);
  });

  test('quitar una alarma: abre el Reloj y nunca dice que la quitó', () async {
    for (final f in [
      'quita la alarma de las 6',
      'la alarma de las 7 ya no la necesito',
      'mañana no trabajo así que elimina el despertador',
    ]) {
      final m = await _dice([f]);
      expect(m.habitosDia.abierto, 'reloj', reason: f);
      expect(m.ultimo.respuesta, contains('No puedo quitar'));
    }
  });

  test('sin poder abrir el Reloj (iPhone) dice que sigue puesta', () async {
    final m = await _dice(['quita la alarma'], hayReloj: false);
    expect(m.habitosDia.abierto, isNull);
    expect(m.ultimo.respuesta, contains('sigue puesta'));
  });

  test('con otra cosa en la frase, van las dos', () async {
    var m = await _dice(['quita la alarma y recuérdame comprar pan']);
    expect((m.habitosDia.abierto, m.tareas.filas.length), ('reloj', 1));
    m = await _dice(['gasté 20 en taxi y quita la alarma']);
    expect((m.habitosDia.abierto, m.movs.lista.single.monto), ('reloj', 20.0));
    m = await _dice(['quita la alarma y pon otra a las 7']);
    expect((m.habitosDia.abierto, m.alarmas.single.hour), ('reloj', 7));
    expect(m.ultimo.respuesta, contains('No puedo quitar'));
  });

  test('otras alarmas, y «no la quites», no abren el Reloj', () async {
    for (final f in [
      'recuérdame comprar una alarma para el carro',
      'no quites la alarma',
    ]) {
      expect((await _dice([f])).habitosDia.abierto, isNull, reason: f);
    }
  });
}
