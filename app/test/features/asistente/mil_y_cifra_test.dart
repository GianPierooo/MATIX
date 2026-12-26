// El dictado mezcla palabra y cifra: «mil 200» se guardaba como S/ 200.
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/asistente/entender/cosa.dart';
import 'package:matix/features/asistente/entender/entender.dart';
import 'package:matix/features/modo_cama/domain/ruta_cama.dart';

import 'voz_chat.dart';

MundoVoz _mundo() => MundoVoz(conversa: true, conFijos: false, confirma: true);

void main() {
  const formas = {
    'mil 200': 1200.0,
    'mil 50': 1050.0,
    '2 mil 500': 2500.0,
    'dos mil 300': 2300.0,
    'mil doscientos': 1200.0,
    '1 200': 1200.0,
    '1,200': 1200.0,
    '1.200': 1200.0,
    'mil 200 con 50': 1200.5,
    'mil 200 soles': 1200.0,
    'dos mil 300 lucas': 2300.0,
    '1 200 con 50 soles': 1200.5,
    'treinta y cinco mil 50': 35050.0,
  };

  for (final MapEntry(key: dicho, value: monto) in formas.entries) {
    test('«$dicho» vale $monto en gasto, ingreso, pago, deuda y meta', () {
      for (final (frase, tipo) in [
        ('gasté $dicho en la laptop', TipoCosa.gasto),
        ('me pagaron $dicho de la quincena', TipoCosa.ingreso),
        ('tengo que pagar $dicho de alquiler el viernes', TipoCosa.pago),
        ('le presté $dicho a Rosa', TipoCosa.deuda),
        ('quiero juntar $dicho para un viaje', TipoCosa.meta),
      ]) {
        final cs = entender(frase, ahoraBanco);
        expect(cs, hasLength(1), reason: frase);
        expect(cs.single.tipo, tipo, reason: frase);
        if (tipo != TipoCosa.deuda) {
          expect(cs.single.monto, monto, reason: frase);
        }
        // De noche la plata nunca se guarda directo: va al mismo chat.
        final cama = rutaCama(frase, ahoraBanco);
        expect(cama.tipo, RutaCama.asistente, reason: frase);
        expect(cama.frase, frase);
      }
    });
  }

  test('la deuda guarda el monto entero', () async {
    final m = _mundo();
    final t = await m.chat.enviar(historial: const [], mensaje: 'le presté mil 200 a Rosa');
    expect(t.respuesta, contains('1,200.00'));
    expect(m.tarjeta.actual, isNotNull);
  });

  test('dos montos siguen siendo dos', () async {
    for (final (frase, montos) in [
      ('gasté mil en la laptop y 200 en el cable', {1000.0, 200.0}),
      ('gasté mil en ropa, 200 en taxi', {1000.0, 200.0}),
      ('gasté mil 200 en la laptop y mil 50 en el celular', {1200.0, 1050.0}),
    ]) {
      final m = _mundo();
      await m.chat.enviar(historial: const [], mensaje: frase);
      expect({for (final x in m.movs.lista) x.monto}, montos, reason: frase);
    }
  });

  test('«mil gracias» no es plata', () async {
    final m = _mundo();
    await m.chat.enviar(historial: const [], mensaje: 'mil gracias');
    expect(m.movs.lista, isEmpty);
    expect(m.tarjeta.actual, isNull);
  });

  test('si no se sabe cuánto es, tarjeta y nada guardado', () async {
    for (final frase in [
      'gasté mil 5 en la laptop',
      'pagué 5 mil 1200 en la moto',
      'gasté mil 200 cincuenta en la llanta',
      'gasté mil y 200 en el cable',
    ]) {
      final m = _mundo();
      await m.chat.enviar(historial: const [], mensaje: frase);
      expect(m.movs.lista, isEmpty, reason: frase);
      expect(m.tarjeta.actual, isNotNull, reason: frase);
    }
  });

  test('«mil 15 de enero»: el 15 es el día, no parte del monto', () {
    final cs = entender('tengo que pagar mil 15 de enero', ahoraBanco);
    expect(cs.single.dia?.day, 15);
    expect(cs.single.titulo, isNot(contains('1015')));
  });
}
