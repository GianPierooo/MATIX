// Pagos por hacer, deudas con fecha y metas dichos en el chat, sin IA.
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/finanzas/domain/planificacion.dart';

import 'plata_metas_medidor.dart';
import 'voz_chat.dart';

Future<MundoVoz> _di(List<String> frases) async {
  final m = MundoVoz(conversa: true);
  for (final f in frases) {
    m.ultimo = await m.chat.enviar(historial: const [], mensaje: f);
  }
  return m;
}

void main() {
  test('banco a ciegas: no baja de 97 %', () {
    // Primera medición, sin tocar el motor: 72,2 %.
    final m = medirPlata('../docs/fixtures/plata_metas_ciego.json');
    // ignore: avoid_print
    print('plata_metas_ciego ${m.resumen}');
    expect(m.pct, greaterThanOrEqualTo(97), reason: m.fallas.join('\n'));
  });

  group('pagos', () {
    test('mañana pago 80 de internet: pago con aviso, no tarea', () async {
      final m = await _di(['mañana pago 80 de internet']);
      final p = m.plan.nuevos.values.single;
      expect((p.nombre, p.monto), ('Internet', 80.0));
      expect(p.proximaFecha, DateTime(2026, 12, 18));
      expect(m.avisosPago[p.id], isNotEmpty);
      expect(await m.tareas.listar(), isEmpty);
      await m.ultimo.deshacer!.ejecutar();
      expect(m.plan.nuevos, isEmpty);
      expect(m.avisosPago, isEmpty);
    });

    test('pregunta solo el monto o el día que falta', () async {
      var m = await _di(['el 5 pago el gimnasio']);
      expect(m.plan.nuevos, isEmpty);
      expect(m.ultimo.respuesta, contains('¿Cuánto'));
      m = await _di(['el 5 pago el gimnasio', '120']);
      expect(m.plan.nuevos.values.single.proximaFecha, DateTime(2027, 1, 5));

      m = await _di(['cada mes pago 20 de iCloud']);
      expect(m.ultimo.respuesta, contains('¿Qué día'));
      m = await _di(['cada mes pago 20 de iCloud', 'el 10']);
      final p = m.plan.nuevos.values.single;
      expect((p.diaAncla, p.frecuencia), (10, Frecuencia.mensual));
    });

    test('el pago fijo que ya existe no se duplica', () async {
      final m = await _di(['cada mes pago 45 de Netflix']);
      expect(m.plan.nuevos, isEmpty);
      expect(m.ultimo.respuesta, contains('Ya tenías Netflix'));
    });

    test('dos mil es 2000, no 1000', () async {
      final m = await _di(['gasté 2 mil en la laptop']);
      expect(m.movs.lista.single.monto, 2000);
    });
  });

  group('deudas con fecha', () {
    test('en los dos sentidos, con vencimiento y Deshacer', () async {
      var m = await _di(['le debo 50 a Luis para el viernes']);
      expect(m.deudas.lista.single.vence, DateTime(2026, 12, 18));
      m = await _di(['Ana me debe 30, me paga el lunes']);
      final d = m.deudas.lista.single;
      expect((d.persona, d.monto, d.vence), ('Ana', 30, DateTime(2026, 12, 21)));
      await m.ultimo.deshacer!.ejecutar();
      expect(m.deudas.lista, isEmpty);
    });

    test('si falta quién, basta el nombre y no se pierde el día', () async {
      final m = await _di([
        'me prestaron 100 soles tengo que devolverlos el 30',
        'a mi primo Luis',
      ]);
      final d = m.deudas.lista.single;
      expect((d.persona, d.vence), ('Mi primo Luis', DateTime(2026, 12, 30)));
    });

    test('si cambia de tema no lo toma como nombre', () async {
      final m = await _di(['me prestaron 80', 'gasté 20 en taxi']);
      expect(m.deudas.lista, isEmpty);
      expect(m.movs.lista.single.monto, 20);
    });
  });

  group('metas', () {
    test('se muestra antes de guardar y Deshacer la quita', () async {
      final m = await _di(['quiero ahorrar 500 para marzo']);
      expect(m.ultimo.respuesta, contains('¿La guardo?'));
      expect(m.metasCompra.filas, isEmpty);
      m.ultimo = await m.chat.enviar(historial: const [], mensaje: 'sí');
      expect(m.metasCompra.filas.values.single['monto'], 500);
      await m.ultimo.deshacer!.ejecutar();
      expect(m.metasCompra.filas, isEmpty);
    });

    test('libros al año y veces por semana', () async {
      var m = await _di(['quiero leer 12 libros este año', 'sí']);
      expect(m.metas.filas.values.single['objetivo'], 12);
      m = await _di(['entrenar 4 veces por semana', 'sí']);
      expect(m.metas.filas.values.single['veces_semana'], 4);
    });

    test('en duda pregunta con dos botones', () async {
      final m = await _di(['quiero aprender inglés']);
      expect(m.ultimo.correcciones.map((c) => c.etiqueta), ['Meta', 'Tarea']);
      expect(m.metas.filas, isEmpty);
    });

    test('un encargo con número sigue siendo tarea', () async {
      for (final f in [
        'cotizar 3 laptops antes de fin de mes',
        'quiero comprar 3 polos',
      ]) {
        final m = await _di([f]);
        expect(await m.tareas.listar(), hasLength(1), reason: f);
      }
    });
  });
}
