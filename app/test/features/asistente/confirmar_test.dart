// La tarjeta antes de guardar: pagos, deudas y metas dichos no se escriben
// hasta que se confirman, y lo pendiente no se pierde.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/asistente/entender/confirmar.dart';
import 'package:matix/features/asistente/entender/cosa.dart';
import 'package:matix/features/asistente/entender/cosa_json.dart';
import 'package:matix/features/asistente/entender/entender.dart';
import 'package:matix/features/asistente/entender/por_confirmar.dart';
import 'package:matix/features/finanzas/domain/deudas.dart';
import 'package:matix/features/matix/data/matix_chat_local.dart';
import 'package:matix/features/matix/data/matix_chat_repository.dart';

import 'plata_graves_medidor.dart';
import 'voz_chat.dart';

Future<ChatTurno> _di(MundoVoz m, String s) async =>
    m.ultimo = await m.chat.enviar(historial: const [], mensaje: s);

MundoVoz _mundo({MemAlmacen? almacen, ConfirmacionPendiente? tarjeta}) =>
    MundoVoz(
      conversa: true,
      confirma: true,
      conFijos: false,
      almacen: almacen,
      tarjeta: tarjeta,
    );

bool _nada(MundoVoz m) =>
    m.deudas.lista.isEmpty &&
    m.plan.nuevos.isEmpty &&
    m.metasCompra.filas.isEmpty &&
    m.metas.filas.isEmpty &&
    m.movs.lista.isEmpty;

void main() {
  test('los tres bancos: nada de plata por venir se guarda sin tarjeta', () async {
    for (final n in [1, 2, 3]) {
      final m = await medirGraves(
        '../docs/fixtures/plata_reservado_$n.json',
        confirma: true,
      );
      expect(m.sinVer, isEmpty, reason: 'banco $n');
      expect(m.enTarjeta, isEmpty, reason: 'banco $n');
      expect(m.fuera, isEmpty, reason: 'banco $n');
      expect(m.tarjetas, greaterThan(60));
    }
  }, timeout: const Timeout(Duration(minutes: 3)));

  test('el sentido de la deuda se dice claro', () {
    String s(DireccionDeuda d, String p, [AccionDeuda a = AccionDeuda.prestamo]) =>
        sentidoDicho(OrdenDeuda(a, d, p, 50));
    expect(s(DireccionDeuda.debo, 'Luis'), 'Tú le debes a Luis');
    expect(s(DireccionDeuda.meDeben, 'Ana'), 'Ana te debe');
    expect(s(DireccionDeuda.meDeben, 'Los chicos'), 'Los chicos te deben');
    expect(
      s(DireccionDeuda.meDeben, 'Ana', AccionDeuda.abono),
      'Ana te pagó lo que te debía',
    );
  });

  test('lo entendido va y vuelve igual del teléfono', () {
    for (final f in [
      'le debo 50 a Luis para el viernes',
      'el internet 79 cada mes el 5',
      'quiero juntar 1500 dólares para una moto hasta julio',
      'mi meta es correr tres veces por semana',
      'lavar la ropa mañana en la tarde',
      'gimnasio los lunes y miércoles a las 7pm',
      'gasté 15 en almuerzo',
    ]) {
      for (final c in entender(f, ahoraBanco)) {
        final j = jsonEncode(cosaAJson(c));
        final v = cosaDeJson(jsonDecode(j) as Map<String, dynamic>);
        expect(jsonEncode(cosaAJson(v)), j, reason: f);
      }
    }
  });

  test('qué gastos piden tarjeta y cuáles no', () {
    for (final f in [
      'gasté 15 en almuerzo',
      'compré pan 5 soles en la mañana',
      'pagué la luz 80',
    ]) {
      expect(suenaADeudaOFuturo(f, ahoraBanco), isFalse, reason: f);
    }
    for (final f in [
      'gasté 50 que me prestó Ana',
      'saqué fiado 38 soles',
      'necesito 300 para el pasaje',
      'pago 40 mañana',
    ]) {
      expect(suenaADeudaOFuturo(f, ahoraBanco), isTrue, reason: f);
    }
  });

  test('deuda: se ve, se corrige hablando y "sí" guarda', () async {
    final m = _mundo();
    final t = await _di(m, 'le debo 50 a Luis para el viernes');
    expect(t.conTarjeta, isTrue);
    expect(t.respuesta, contains('Tú le debes a Luis'));
    expect(t.tablasCambiadas, isEmpty);
    expect(_nada(m), isTrue);
    await _di(m, 'no, son 60');
    await _di(m, 'para el sábado');
    expect(_nada(m), isTrue);
    await _di(m, 'sí');
    final d = m.deudas.lista.single;
    expect(d.monto, 60);
    expect(d.persona, 'Luis');
    expect(d.direccion, DireccionDeuda.debo);
    expect(d.vence, DateTime(2026, 12, 19));
    expect(m.tarjeta.actual, isNull);
    await m.ultimo.deshacer!.ejecutar();
    expect(m.deudas.lista, isEmpty);
  });

  test('"no" y Cancelar no guardan nada', () async {
    for (final r in ['no', MatixChatLocal.cancelarTarjeta]) {
      final m = _mundo();
      await _di(m, 'mañana pago 80 de internet');
      await _di(m, r);
      expect(m.tarjeta.actual, isNull);
      expect(_nada(m), isTrue);
    }
  });

  test('varias cosas: una tarjeta y un solo Guardar', () async {
    final m = _mundo();
    await _di(m, 'mañana pago 80 de internet, le presté 20 a Ana y comprar pan');
    expect(m.tarjeta.actual!.cosas, hasLength(3));
    expect(_nada(m), isTrue);
    expect(await m.tareas.listar(), isEmpty);
    await _di(m, MatixChatLocal.guardarTarjeta);
    expect(m.plan.nuevos, hasLength(1));
    expect(m.deudas.lista.single.direccion, DireccionDeuda.meDeben);
    expect(await m.tareas.listar(), hasLength(1));
  });

  test('un gasto hecho se guarda al momento', () async {
    final m = _mundo();
    final t = await _di(m, 'gasté 15 en taxi');
    expect(m.movs.lista, hasLength(1));
    expect(t.deshacer, isNotNull);
    expect(m.tarjeta.actual, isNull);
  });

  test('hablar de otra cosa no la pierde ni la guarda', () async {
    final m = _mundo();
    await _di(m, 'mañana pago 80 de internet');
    final t = await _di(m, 'gasté 15 en taxi');
    expect(t.respuesta, contains('sigue sin guardar'));
    expect(m.plan.nuevos, isEmpty);
    expect(m.tarjeta.actual, isNotNull);
    // Lo recuerda una sola vez y un "sí" suelto después vuelve a mostrarla.
    await _di(m, 'qué tengo mañana');
    final u = await _di(m, 'sí');
    expect(u.conTarjeta, isTrue);
    expect(m.plan.nuevos, isEmpty);
    await _di(m, 'sí');
    expect(m.plan.nuevos, hasLength(1));
  });

  test('cerrar y abrir la app: la tarjeta sigue ahí', () async {
    final a = MemAlmacen();
    await _di(_mundo(almacen: a), 'le debo 50 a Luis para el viernes');
    final m = _mundo(almacen: a);
    final t = await m.chat.pendiente();
    expect(t!.respuesta, contains('Tú le debes a Luis'));
    await _di(m, 'sí');
    expect(m.deudas.lista.single.vence, DateTime(2026, 12, 18));
    final otra = ConfirmacionPendiente(almacen: a);
    await otra.cargar();
    expect(otra.actual, isNull);
  });

  test('lo que había en la hoja al cerrarse la app también vuelve', () async {
    final a = MemAlmacen();
    final s = ConfirmacionPendiente(almacen: a);
    final cs = entender('le debo 50 a Luis', ahoraBanco);
    await s.borradorHoja(PorConfirmar('le debo 50 a Luis', cs));
    final otra = ConfirmacionPendiente(almacen: a);
    await otra.cargar();
    expect(otra.actual!.cosas, hasLength(1));
    // Y no se duplica al volver a abrir.
    final tercera = ConfirmacionPendiente(almacen: a);
    await tercera.cargar();
    expect(tercera.actual!.cosas, hasLength(1));
  });

  test('un guardado ilegible no deja mudo al chat', () async {
    final a = MemAlmacen()..m['matix_por_confirmar_v1'] = '{roto';
    final m = _mundo(almacen: a);
    expect(await _di(m, 'le debo 50 a Luis'), isNotNull);
    expect(m.tarjeta.actual!.cosas, hasLength(1));
  });

  test('sin internet, lo que falló sigue en la tarjeta', () async {
    final m = _mundo();
    await _di(m, 'mañana pago 80 de internet y le debo 50 a Luis');
    m.plan.caido = true;
    final t = await _di(m, 'sí');
    expect(m.deudas.lista, hasLength(1));
    expect(m.tarjeta.actual!.cosas.single.tipo, TipoCosa.pago);
    expect(t.respuesta, contains('Lo dejé en la tarjeta'));
    m.plan.caido = false;
    await _di(m, 'sí');
    expect(m.plan.nuevos, hasLength(1));
    expect(m.deudas.lista, hasLength(1));
    expect(m.tarjeta.actual, isNull);
  });

  test('apagado: guarda al momento como antes', () async {
    final m = MundoVoz(conversa: true, conFijos: false);
    await _di(m, 'mañana pago 80 de internet');
    expect(m.plan.nuevos, hasLength(1));
    expect(m.tarjeta.actual, isNull);
  });

  test('un resto sin entender no entra como tarea', () async {
    final m = _mundo();
    final t = await _di(m, 'me gustaria nadar dos veces por semana');
    expect(m.tarjeta.actual!.cosas.single.tipo, TipoCosa.meta);
    expect(t.respuesta, contains('No supe qué hacer'));
  });

  group('más tarde', () {
    Future<DateTime?> vence(String f, DateTime ahora) async {
      final m = MundoVoz(conversa: true, confirma: true, reloj: () => ahora);
      await _di(m, f);
      final v = (await m.tareas.listar()).single.venceEn;
      return v?.toUtc().subtract(const Duration(hours: 5));
    }

    test('queda para hoy, con hora y aviso', () async {
      final m = _mundo();
      await _di(m, 'sacar 200 del cajero más tarde');
      final t = (await m.tareas.listar()).single;
      expect(t.titulo, 'Sacar 200 del cajero');
      expect(t.venceEn!.toUtc(), DateTime.utc(2026, 12, 17, 17));
      expect(t.recordarEn!.toUtc(), DateTime.utc(2026, 12, 17, 16, 45));
      expect(m.movs.lista, isEmpty);
    });

    test('casi medianoche pasa a mañana temprano', () async {
      expect(
        await vence(
          'llamar a mi mamá más tarde',
          DateTime.utc(2026, 12, 17, 22, 30),
        ),
        DateTime.utc(2026, 12, 18, 9),
      );
    });

    test('"una hora más tarde" y "no más tarde de las 5" dicen otra cosa', () {
      for (final f in [
        'llamar a Ana una hora más tarde',
        'entregar no más tarde de las 5',
      ]) {
        expect(
          entender(f, ahoraBanco).any((c) => c.momento?.momento.enRato ?? false),
          isFalse,
          reason: f,
        );
      }
    });
  });
}
