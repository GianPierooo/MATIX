// Cuándo el segundo verbo habla de lo mismo, y qué clase de asunto es algo.
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/asistente/conversar/asunto.dart';
import 'package:matix/features/asistente/entender/entender.dart';

void main() {
  final ahora = DateTime.utc(2026, 12, 17, 10);

  test('una sola cosa cuando el segundo verbo apunta a lo mismo', () {
    for (final f in [
      'pagar la luz antes que me la corten',
      'crear un curso y venderlo',
      'comprar una torta y llevarla a la oficina',
      'recoger el terno y plancharlo',
      'sacar una copia de la llave y dársela a mi hermana',
      'hacer el informe y mandarlo el viernes',
      'comprar el regalo y lo envuelvo',
      'cargar el celular antes que se apague',
      'renovar mi licencia, se me vence así que para marzo máximo',
    ]) {
      final cs = entender(f, ahora);
      expect(cs, hasLength(1), reason: '$f -> $cs');
    }
  });

  test('dos cosas de verdad siguen siendo dos', () {
    for (final f in [
      'llamar a mi mamá y comprarle un regalo',
      'comprar pan y lavar el carro',
      'pagar la luz y llamarlo a Luis',
      'llamar al dentista y pagar la luz antes que me la corten',
      'comprar la torta el viernes y recogerla el sábado',
      'comprar tinta e imprimir la tesis',
    ]) {
      final cs = entender(f, ahora);
      expect(cs, hasLength(2), reason: '$f -> $cs');
    }
  });

  test('qué clase de asunto es', () {
    const casos = {
      'sacar mi línea de cremas': Asunto.grande,
      'juntar plata para una moto': Asunto.grande,
      'poner una barbería': Asunto.grande,
      'vender postres por internet': Asunto.grande,
      'dejar de fumar': Asunto.grande,
      'sacar la basura': Asunto.general,
      'juntar la ropa sucia': Asunto.general,
      'poner una lavadora': Asunto.general,
      'vender mi celular viejo': Asunto.general,
      'lavar la mochila del viaje': Asunto.general,
      'ver zapatos para la boda': Asunto.compra,
      'firmar el contrato de alquiler': Asunto.tramite,
      'reservar el hotel en Cusco': Asunto.viaje,
      'pasarle la plata del almuerzo a Diego': Asunto.pago,
      'pasarle la voz a Luis': Asunto.llamada,
      'resolver la guía de ejercicios': Asunto.entrega,
    };
    for (final MapEntry(key: f, value: a) in casos.entries) {
      final c = entender(f, ahora).single;
      expect(
        asuntoDe(c.titulo, tipo: c.tipo, conHora: c.conHora, dicho: c.texto),
        a,
        reason: f,
      );
    }
  });
}
