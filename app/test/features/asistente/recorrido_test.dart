// De punta a punta, tipo por tipo: decirlo, corregirlo, guardarlo, que quede
// su aviso y deshacerlo. Con el mismo chat de la app y repos en memoria.
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/finanzas/domain/deudas.dart' show DireccionDeuda;

import 'voz_chat.dart';

void main() {
  late MundoVoz m;
  setUp(() => m = MundoVoz(conversa: true, confirma: true));

  Future<String> di(String t) async {
    m.ultimo = await m.chat.enviar(historial: const [], mensaje: t);
    return m.ultimo.respuesta;
  }

  Future<void> deshaz() async {
    expect(m.ultimo.deshacer, isNotNull, reason: m.ultimo.respuesta);
    await m.ultimo.deshacer!.ejecutar();
  }

  test('tarea y evento: con aviso; se corrigen y vuelven', () async {
    await di('recuérdame llamar al dentista mañana a las 4 de la tarde');
    var t = (await m.tareas.listar()).single;
    expect(t.recordarEn, isNotNull);
    final antes = t.venceEn!;
    await di('no a las 5');
    t = (await m.tareas.listar()).single;
    expect(t.venceEn!.difference(antes), const Duration(hours: 1));
    await deshaz();
    expect((await m.tareas.listar()).single.venceEn, antes);

    m = MundoVoz(conversa: true, confirma: true);
    await di('reunión con Ana el viernes a las 3 de la tarde');
    expect((await m.eventos.listar()).single.recordatorioOffsetMin, 10);
    await deshaz();
    expect(await m.eventos.listar(), isEmpty);
  });

  test('gasto e ingreso: queda el corregido y se quita', () async {
    for (final (dicho, cambia, monto) in const [
      ('gasté 25 en taxi', 'eran 30', 30.0),
      ('me pagaron 300 por una clase', 'no eran 350', 350.0),
    ]) {
      m = MundoVoz(conversa: true, confirma: true);
      await di(dicho);
      await di(cambia);
      expect(m.movs.lista.single.monto, monto);
      await deshaz();
      expect(m.movs.lista, isEmpty);
    }
  });

  test('pago: se ve, se corrige, avisa y se deshace', () async {
    expect(await di('el lunes pago 80 de internet'), contains('¿Lo guardo'));
    expect(m.plan.nuevos, isEmpty);
    await di('son 90');
    await di('sí');
    final p = m.plan.nuevos.values.single;
    expect(p.monto, 90);
    expect(m.avisosPago[p.id], isNotEmpty);
    await deshaz();
    expect(m.plan.nuevos, isEmpty);
    expect(m.avisosPago, isEmpty);
  });

  test('deuda: cambia la persona y el sentido antes de guardar', () async {
    await di('le debo 50 a luis para el viernes');
    expect(await di('no a marco'), contains('Marco'));
    expect(await di('no al revés'), contains('Marco te debe'));
    // Lo que no entiende lo dice corto y no pierde la tarjeta.
    expect(await di('no lo otro'), startsWith('No supe qué cambiar'));
    await di('sí');
    expect(m.deudas.lista.single.persona, 'Marco');
    expect(m.deudas.lista.single.direccion, DireccionDeuda.meDeben);
    await deshaz();
    expect(m.deudas.lista, isEmpty);
  });

  test('meta y meta de ahorro', () async {
    await di('quiero ahorrar 500 para marzo para una bici');
    await di('mejor 600');
    await di('sí');
    expect(m.metasCompra.filas, hasLength(1));
    await deshaz();
    expect(m.metasCompra.filas, isEmpty);
    await di('quiero leer 12 libros el próximo año');
    await di('sí');
    expect(m.metas.filas, hasLength(1));
    await deshaz();
    expect(m.metas.filas, isEmpty);
  });

  test('comida y agua: dicen cómo va el día y se deshacen', () async {
    expect(await di('almorcé lomo saltado'), contains('Hoy vas'));
    expect(m.nutri.registros, hasLength(1));
    await deshaz();
    expect(m.nutri.registros, isEmpty);
    expect(await di('tomé dos vasos de agua'), contains('Hoy llevas'));
    await di('no fueron tres');
    expect(m.nutri.agua.single.ml, 750);
    await di('deshaz eso');
    expect(m.nutri.agua, isEmpty);
  });

  test('"almorcé lomo saltado de 12 soles" es comida y gasto', () async {
    await di('almorcé lomo saltado de 12 soles');
    expect(m.nutri.registros, hasLength(1));
    expect(m.movs.lista.single.monto, 12);
    await deshaz();
    expect(m.nutri.registros, isEmpty);
    expect(m.movs.lista, isEmpty);
  });

  test('sueño: "no a las 7" cambia la noche, no crea un evento', () async {
    await di('dormí de 11 de la noche a 6 de la mañana');
    expect(await di('no a las 7'), contains('7:00 am'));
    expect(m.sueno.lista, hasLength(1));
    expect(await m.eventos.listar(), isEmpty);
    await deshaz();
    expect(m.sueno.lista, isEmpty);
  });

  test('entreno y peso', () async {
    await di('corrí 30 minutos');
    expect(await di('no 40'), contains('40 min'));
    expect(m.ejercicio.lista.single.minutos, 40);
    // Dicho también: quita el corregido, no el de antes.
    await di('deshaz eso');
    expect(m.ejercicio.lista, isEmpty);
    await di('peso 72.5 kg');
    await di('no 73');
    expect(m.nutri.pesosG.values.single, 73);
  });

  test('apunte: "deshaz eso" también dicho', () async {
    await di('anota que la clave del wifi está en el cuaderno');
    expect(m.apuntes, hasLength(1));
    // No hay hora que corregir: lo dice y no crea nada.
    expect(await di('no a las 7'), startsWith('No supe qué corregir'));
    expect(await m.eventos.listar(), isEmpty);
    await di('deshaz eso');
    expect(m.apuntes, isEmpty);
  });
}
