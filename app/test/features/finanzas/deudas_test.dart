import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/finanzas/application/finanzas_chat.dart';
import 'package:matix/features/finanzas/data/catalogo_finanzas_repository.dart';
import 'package:matix/features/finanzas/data/deudas_repository.dart';
import 'package:matix/features/finanzas/data/movimientos_repository.dart';
import 'package:matix/features/finanzas/domain/catalogo_finanzas.dart';
import 'package:matix/features/finanzas/domain/deudas.dart';
import 'package:matix/features/finanzas/domain/movimiento.dart';

/// Bloque E de Finanzas (0069): deudas. Dominio puro y chat con repos falsos.

const _me = DireccionDeuda.meDeben;
const _debo = DireccionDeuda.debo;

Deuda _d(String persona, DireccionDeuda dir, double monto,
        {List<Abono> abonos = const [], String? cuenta, bool cerrada = false, String id = 'd'}) =>
    Deuda(
      id: id,
      persona: persona,
      direccion: dir,
      monto: monto,
      fecha: DateTime(2026, 12, 1),
      abonos: abonos,
      cuentaId: cuenta,
      cerrada: cerrada,
    );

Abono _a(double m, {String? cuenta}) =>
    Abono(id: 'a$m', deudaId: 'd', monto: m, fecha: DateTime(2026, 12, 5), cuentaId: cuenta);

class _Deudas extends Fake implements DeudasRepository {
  final lista = <Deuda>[];
  var n = 0;

  @override
  Future<List<Deuda>> listar() async => List.of(lista);

  @override
  Future<Deuda> crear({
    required String persona,
    required DireccionDeuda direccion,
    required double monto,
    required DateTime fecha,
    DateTime? vence,
    String nota = '',
    String? cuentaId,
  }) async {
    final d = Deuda(id: 'd${n++}', persona: persona, direccion: direccion,
        monto: monto, fecha: fecha, cuentaId: cuentaId);
    lista.add(d);
    return d;
  }

  @override
  Future<void> abonar(String deudaId,
      {required double monto, required DateTime fecha, String? cuentaId, String nota = ''}) async {
    final i = lista.indexWhere((d) => d.id == deudaId);
    final d = lista[i];
    final abonos = [...d.abonos, Abono(id: 'x', deudaId: d.id, monto: monto, fecha: fecha, cuentaId: cuentaId)];
    final abonado = abonos.fold<double>(0, (s, a) => s + a.monto);
    lista[i] = Deuda(id: d.id, persona: d.persona, direccion: d.direccion, monto: d.monto,
        fecha: d.fecha, cuentaId: d.cuentaId, abonos: abonos, cerrada: abonado >= d.monto);
  }
}

class _Movs extends Fake implements MovimientosRepository {
  final creados = <String>[];
  @override
  Future<List<Movimiento>> listar() async => const [];
  @override
  Future<Movimiento> crear({
    required TipoMovimiento tipo,
    required double monto,
    required String categoria,
    required DateTime fecha,
    String nota = '',
    String? categoriaId,
    String? cuentaId,
    String? cuentaDestinoId,
    List<String> etiquetas = const [],
    Divisa? divisa,
  }) async {
    creados.add('$tipo $monto');
    return Movimiento(id: 'm', tipo: tipo, monto: monto, categoria: categoria, fecha: fecha,
        creadoEn: fecha, actualizadoEn: fecha);
  }
}

class _Cat extends Fake implements CatalogoFinanzasRepository {
  @override
  Future<List<CategoriaFin>> listarCategorias() async => const [];
  @override
  Future<List<Cuenta>> listarCuentas() async =>
      const [Cuenta(id: 'yape', nombre: 'Yape', tipo: TipoCuenta.billetera)];
}

void main() {
  group('dominio', () {
    test('pendiente y totales', () {
      final d = _d('Juan', _me, 50, abonos: [_a(20)]);
      expect(d.abonado, 20);
      expect(d.pendiente, 30);
      final t = totalesDeudas([d, _d('Ana', _debo, 15), _d('X', _me, 99, cerrada: true)]);
      expect(t.meDeben, 30);
      expect(t.debo, 15);
    });

    test('mueve saldos: prestar saca, devolver mete', () {
      final aj = ajusteSaldosPorDeudas([
        _d('Juan', _me, 50, cuenta: 'yape', abonos: [_a(20, cuenta: 'yape')]),
        _d('Ana', _debo, 100, cuenta: 'banco'),
        _d('Sin', _me, 10),
      ]);
      expect(aj, {'yape': -30, 'banco': 100});
      expect(sumarAjuste({'yape': 100, 'banco': 0}, aj), {'yape': 70, 'banco': 100});
    });

    test('fromJson con abonos embebidos', () {
      final d = Deuda.fromJson({
        'id': 'd', 'persona': 'Juan', 'direccion': 'me_deben', 'monto': 50,
        'fecha': '2026-12-01', 'cerrada': false,
        'fin_deuda_abonos': [
          {'id': 'a', 'deuda_id': 'd', 'monto': 10, 'fecha': '2026-12-05'},
        ],
      });
      expect(d.pendiente, 40);
      expect(filaDeuda(persona: ' Ana ', direccion: _debo, monto: 5, fecha: DateTime(2026, 12, 1))['direccion'], 'debo');
    });

    test('frases', () {
      OrdenDeuda? o(String t) => detectarDeuda(t, cuentasNombres: ['Yape', 'Banco']);
      var x = o('le presté 50 a Juan')!;
      expect((x.accion, x.direccion, x.persona, x.monto), (AccionDeuda.prestamo, _me, 'Juan', 50.0));
      x = o('le presté 50 a juan perez con yape')!;
      expect((x.persona, x.cuenta), ('Juan Perez', 'Yape'));
      x = o('Juan me prestó 20.50')!;
      expect((x.direccion, x.monto), (_debo, 20.5));
      x = o('le debo 30 a Ana')!;
      expect((x.accion, x.direccion, x.persona), (AccionDeuda.prestamo, _debo, 'Ana'));
      x = o('Juan me devolvió 20')!;
      expect((x.accion, x.direccion), (AccionDeuda.abono, _me));
      x = o('le pagué 30 a Ana')!;
      expect((x.accion, x.direccion), (AccionDeuda.abono, _debo));
      x = o('¿cuánto me debe Juan?')!;
      expect((x.accion, x.persona), (AccionDeuda.consulta, 'Juan'));
      expect(o('quién me debe')!.accion, AccionDeuda.consulta);
      expect(o('le pagué 30 a la luz'), isNull);
      expect(o('gasté 15 en almuerzo'), isNull);
      expect(o('crea tarea prestarle el libro a Juan'), isNull);
    });
  });

  group('chat', () {
    late _Deudas deudas;
    late _Movs movs;
    late FinanzasChat chat;
    setUp(() {
      deudas = _Deudas();
      movs = _Movs();
      chat = FinanzasChat(
        movimientos: movs,
        catalogo: _Cat(),
        deudas: deudas,
        hoy: () => DateTime(2026, 12, 10),
      );
    });

    test('prestar, abonar y saldar', () async {
      var t = await chat.intentar('le presté 50 a Juan con yape');
      expect(t!.respuesta, startsWith('Anotado: Juan te debe S/ 50.00.'));
      expect(t.tablasCambiadas, ['fin_deudas']);
      expect(deudas.lista.single.cuentaId, 'yape');
      t = await chat.intentar('Juan me devolvió 20');
      expect(t!.respuesta, 'Anotado. Juan todavía te debe S/ 30.00.');
      t = await chat.intentar('juan me devolvió 30');
      expect(t!.respuesta, 'Listo, Juan ya te pagó todo.');
      t = await chat.intentar('quién me debe');
      expect(t!.respuesta, 'No tienes deudas abiertas. Bien ahí.');
    });

    test('«le pagué 30 a Ana» sin deuda es un gasto normal', () async {
      final t = await chat.intentar('le pagué 30 a Ana');
      expect(t!.respuesta, startsWith('Listo, anoté un gasto de S/ 30.00'));
      expect(movs.creados, ['TipoMovimiento.gasto 30.0']);
    });

    test('con deuda abierta, «le pagué» es abono', () async {
      await chat.intentar('le debo 100 a Ana');
      final t = await chat.intentar('le pagué 30 a Ana');
      expect(t!.respuesta, 'Anotado. Todavía le debes S/ 70.00 a Ana.');
      expect(movs.creados, isEmpty);
      final q = await chat.intentar('¿quién me debe?');
      expect(q!.respuesta, 'Debes S/ 70.00: Ana S/ 70.00.');
    });
  });

  group('repartirAbono', () {
    test('llena la más vieja primero y no se pasa', () {
      final vieja = Deuda(id: 'v', persona: 'Ana', direccion: _me, monto: 30,
          fecha: DateTime(2026, 11, 1));
      final nueva = Deuda(id: 'n', persona: 'ana', direccion: _me, monto: 50,
          fecha: DateTime(2026, 12, 1));
      final r = repartirAbono([nueva, vieja], 'Ána', _me, 40);
      expect([for (final p in r.partes) (p.deuda.id, p.monto)],
          [('v', 30.0), ('n', 10.0)]);
      expect(r.sobra, 0);
    });

    test('lo que sobra no se anota', () {
      final r = repartirAbono(
          [_d('Ana', _me, 50, abonos: [_a(20)])], 'Ana', _me, 100);
      expect(r.partes.single.monto, 30);
      expect(r.sobra, 70);
    });

    test('sin deudas abiertas no reparte nada', () {
      final r = repartirAbono([_d('Ana', _me, 50, cerrada: true)], 'Ana', _me, 10);
      expect(r.partes, isEmpty);
      expect(r.sobra, 10);
    });
  });
}
