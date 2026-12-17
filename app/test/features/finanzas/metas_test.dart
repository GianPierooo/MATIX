import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/finanzas/application/metas_acciones.dart';
import 'package:matix/features/finanzas/data/metas_repository.dart';
import 'package:matix/features/finanzas/data/movimientos_repository.dart';
import 'package:matix/features/finanzas/domain/catalogo_finanzas.dart';
import 'package:matix/features/finanzas/domain/metas.dart';
import 'package:matix/features/finanzas/domain/movimiento.dart';

String _s(double v) => 'S/ ${v.toStringAsFixed(2)}';

AporteMeta _ap(double m, {String meta = 'm'}) =>
    AporteMeta(id: 'a$m', metaId: meta, monto: m, fecha: DateTime(2026, 12, 1));

MetaCompra _meta({
  String id = 'm',
  double monto = 1200,
  List<double> aportes = const [],
  DateTime? creada,
  DateTime? fecha,
  String? cuenta = 'bcp',
  EstadoMeta estado = EstadoMeta.activa,
}) =>
    MetaCompra(
      id: id,
      nombre: 'Celular',
      monto: monto,
      creadoEn: creada ?? DateTime(2026, 12, 1),
      fechaMeta: fecha,
      cuentaId: cuenta,
      estado: estado,
      aportes: [for (final a in aportes) _ap(a, meta: id)],
    );

class _Movs extends Fake implements MovimientosRepository {
  final creados = <Movimiento>[];
  final borrados = <String>[];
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
    final m = Movimiento(
      id: 'g${creados.length}',
      tipo: tipo,
      monto: monto,
      categoria: categoria,
      fecha: fecha,
      nota: nota,
      cuentaId: cuentaId,
      creadoEn: fecha,
      actualizadoEn: fecha,
    );
    creados.add(m);
    return m;
  }

  @override
  Future<void> borrar(String id) async => borrados.add(id);
}

class _Metas extends Fake implements MetasRepository {
  _Metas({this.falla = false});
  final bool falla;
  final cambios = <String, Map<String, dynamic>>{};
  @override
  Future<void> actualizar(String id, Map<String, dynamic> c) async {
    if (falla) throw Exception('sin red');
    cambios[id] = c;
  }
}

void main() {
  group('apartado', () {
    test('suma aportes, resta lo que sacas y nunca da negativo', () {
      expect(_meta(aportes: [100, 50.5, -30]).apartado, 120.5);
      expect(_meta(aportes: [10, -20]).apartado, 0);
      expect(_meta(aportes: [0.1, 0.2]).apartado, 0.3);
      expect(_meta(monto: 100, aportes: [40]).falta, 60);
      expect(_meta(monto: 100, aportes: [140]).falta, 0);
    });

    test('apartar no cambia el saldo: solo reserva dentro de la cuenta', () {
      final cuentas = [const Cuenta(id: 'bcp', nombre: 'BCP', saldoInicial: 1000)];
      final metas = [
        _meta(aportes: [300]),
        _meta(id: 'b', aportes: [200]),
        _meta(id: 'c', aportes: [999], estado: EstadoMeta.comprada),
        _meta(id: 'd', aportes: [50], cuenta: null),
      ];
      // El saldo sale solo de movimientos: las metas no lo tocan.
      expect(saldosPorCuenta(cuentas, const [])['bcp'], 1000);
      // Solo las activas con cuenta apartan.
      expect(apartadoPorCuenta(metas), {'bcp': 500});
    });
  });

  group('validarAporte', () {
    final m = _meta(monto: 500, aportes: [200]);
    test('no se aparta más de lo que falta ni de lo libre', () {
      expect(validarAporte(m, 100, libreCuenta: 1000, soles: _s), isNull);
      expect(validarAporte(m, 400, soles: _s), contains('300.00'));
      expect(validarAporte(m, 100, libreCuenta: 80, soles: _s),
          'En esa cuenta solo tienes S/ 80.00 libres.');
      expect(validarAporte(m, 100, libreCuenta: 0, soles: _s),
          contains('no tiene plata libre'));
    });
    test('no se saca más de lo apartado', () {
      expect(validarAporte(m, -200, soles: _s), isNull);
      expect(validarAporte(m, -201, soles: _s), contains('200.00'));
    });
    test('una meta comprada no recibe aportes', () {
      expect(validarAporte(_meta(estado: EstadoMeta.comprada), 10, soles: _s),
          isNotNull);
    });
  });

  group('ritmo', () {
    final creada = DateTime(2026, 12, 1);
    final fecha = DateTime(2027, 3, 1); // 90 días
    test('sin fecha: solo cuánto falta', () {
      final p = progresoMeta(_meta(aportes: [200]), DateTime(2026, 12, 13));
      expect(p.ritmo, RitmoMeta.sinFecha);
      expect(p.porSemana, isNull);
    });
    test('vas bien y cuánto toca por semana y por mes', () {
      final m = _meta(monto: 900, aportes: [150], creada: creada, fecha: fecha);
      final p = progresoMeta(m, DateTime(2026, 12, 16)); // 15/90 → esperado 150
      expect(p.ritmo, RitmoMeta.bien);
      expect(p.diasRestantes, 75);
      expect(p.porSemana, 68.19); // 750 / 11 semanas, hacia arriba
      expect(p.porMes, 250); // 750 / 3 meses
      expect(p.fraccion, closeTo(1 / 6, 1e-9));
    });
    test('te atrasaste si vas por debajo de lo esperado (con holgura)', () {
      final m = _meta(monto: 900, aportes: [100], creada: creada, fecha: fecha);
      expect(progresoMeta(m, DateTime(2026, 12, 31)).ritmo, RitmoMeta.atrasada);
      // 10 % de holgura: 150 esperado, 100 apartado → sigue bien.
      expect(progresoMeta(m, DateTime(2026, 12, 16)).ritmo, RitmoMeta.bien);
    });
    test('lista, vencida y comprada', () {
      expect(progresoMeta(_meta(monto: 100, aportes: [100]), creada).ritmo,
          RitmoMeta.lista);
      expect(
          progresoMeta(_meta(fecha: fecha), DateTime(2027, 3, 2)).ritmo,
          RitmoMeta.vencida);
      expect(
          progresoMeta(_meta(estado: EstadoMeta.comprada), creada).ritmo,
          RitmoMeta.comprada);
    });
  });

  group('avisos', () {
    final fecha = DateTime(2027, 3, 1);
    test('clave semanal para bien y atrasada; única para lista', () {
      final m = _meta(monto: 900, aportes: [100], fecha: fecha);
      final lunes = avisoMeta(m, DateTime(2026, 12, 28), soles: _s)!;
      final domingo = avisoMeta(m, DateTime(2027, 1, 3), soles: _s)!;
      expect(lunes.ritmo, RitmoMeta.atrasada);
      expect(lunes.clave, 'fin-meta-m-atrasada-2026-12-28');
      expect(domingo.clave, lunes.clave); // misma semana
      expect(lunes.titulo, 'Te atrasaste con Celular');
      expect(lunes.cuerpo, contains('1 de mar'));
      final lista = avisoMeta(_meta(monto: 50, aportes: [50]), fecha, soles: _s)!;
      expect(lista.clave, 'fin-meta-m-lista');
      expect(lista.titulo, 'Ya juntaste para Celular');
    });
    test('sin fecha o comprada no avisa; la lista va primero', () {
      expect(avisoMeta(_meta(), DateTime(2026, 12, 10), soles: _s), isNull);
      final todos = avisosMetas([
        _meta(id: 'a', monto: 900, aportes: [150], fecha: fecha),
        _meta(id: 'b', monto: 10, aportes: [10]),
        _meta(id: 'c', estado: EstadoMeta.comprada),
      ], DateTime(2026, 12, 16), soles: _s);
      expect([for (final a in todos) a.metaId], ['b', 'a']);
    });
  });

  group('comprar', () {
    test('crea UN gasto y marca la meta comprada (libera lo apartado)', () async {
      final movs = _Movs();
      final metas = _Metas();
      final m = _meta(monto: 1200, aportes: [1200]);
      final g = await comprarMeta(
        movimientos: movs,
        metas: metas,
        meta: m,
        precio: 1150,
        fecha: DateTime(2027, 1, 5, 18),
        categoriaTexto: 'Compras',
      );
      expect(movs.creados.single.monto, 1150);
      expect(movs.creados.single.cuentaId, 'bcp');
      expect(movs.creados.single.fecha, DateTime(2027, 1, 5));
      expect(metas.cambios['m']!['estado'], 'comprada');
      expect(metas.cambios['m']!['movimiento_id'], g.id);
      // Saldo: 2000 − el gasto, una sola vez; nada queda apartado.
      final cuentas = [const Cuenta(id: 'bcp', nombre: 'BCP', saldoInicial: 2000)];
      expect(saldosPorCuenta(cuentas, movs.creados)['bcp'], 850);
      expect(apartadoPorCuenta([_meta(aportes: [1200], estado: EstadoMeta.comprada)]),
          isEmpty);
    });

    test('si no se puede marcar, deshace el gasto', () async {
      final movs = _Movs();
      await expectLater(
        comprarMeta(
          movimientos: movs,
          metas: _Metas(falla: true),
          meta: _meta(),
          precio: 100,
          fecha: DateTime(2027, 1, 5),
          categoriaTexto: 'Otros',
        ),
        throwsException,
      );
      expect(movs.borrados, ['g0']);
    });
  });

  test('filaMeta y filaAporte', () {
    expect(
      filaMeta(nombre: ' Celular ', monto: 1199.999, fechaMeta: DateTime(2027, 3, 1)),
      {
        'nombre': 'Celular',
        'monto': 1200.0,
        'fecha_meta': '2027-03-01',
        'cuenta_id': null,
        'icono': 'meta',
        'nota': '',
      },
    );
    expect(
      filaAporte('m', monto: -20, fecha: DateTime(2026, 12, 13), origen: OrigenAporte.ahorro),
      {'meta_id': 'm', 'monto': -20.0, 'fecha': '2026-12-13', 'origen': 'ahorro', 'nota': ''},
    );
  });
}
