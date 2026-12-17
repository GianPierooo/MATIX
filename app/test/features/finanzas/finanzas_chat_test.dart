import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/finanzas/application/finanzas_chat.dart';
import 'package:matix/features/finanzas/data/catalogo_finanzas_repository.dart';
import 'package:matix/features/finanzas/data/movimientos_repository.dart';
import 'package:matix/features/finanzas/data/planificacion_repository.dart';
import 'package:matix/features/finanzas/domain/catalogo_finanzas.dart';
import 'package:matix/features/finanzas/domain/movimiento.dart';
import 'package:matix/features/finanzas/domain/planificacion.dart';
import 'package:matix/features/matix/domain/respuesta_asistente.dart';

/// Finanzas en el chat local (bloque B): registra, pregunta y borra el último
/// sin IA, con repos falsos en memoria.

const _g = TipoMovimiento.gasto;

class _Movs extends Fake implements MovimientosRepository {
  final lista = <Movimiento>[];
  var n = 0;

  @override
  Future<List<Movimiento>> listar() async => List.of(lista);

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
    n++;
    final m = Movimiento(
      id: 'id$n',
      tipo: tipo,
      monto: monto,
      categoria: categoria,
      fecha: fecha,
      nota: nota,
      creadoEn: DateTime(2026, 12, 10, 0, 0, n),
      actualizadoEn: DateTime(2026, 12, 10),
      categoriaId: categoriaId,
      cuentaId: cuentaId,
      cuentaDestinoId: cuentaDestinoId,
      etiquetas: etiquetas,
    );
    lista.insert(0, m);
    return m;
  }

  @override
  Future<void> borrar(String id) async => lista.removeWhere((m) => m.id == id);

  @override
  Future<Movimiento> actualizar({
    required String id,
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
    final i = lista.indexWhere((m) => m.id == id);
    final m = Movimiento(
      id: id,
      tipo: tipo,
      monto: monto,
      categoria: categoria,
      fecha: fecha,
      nota: nota,
      creadoEn: lista[i].creadoEn,
      actualizadoEn: DateTime(2026, 12, 10),
      categoriaId: categoriaId,
      cuentaId: cuentaId,
      cuentaDestinoId: cuentaDestinoId,
      etiquetas: etiquetas,
    );
    lista[i] = m;
    return m;
  }
}

class _Cat extends Fake implements CatalogoFinanzasRepository {
  @override
  Future<List<CategoriaFin>> listarCategorias() async => const [
    CategoriaFin(id: 'comida', nombre: 'Comida', tipo: _g),
    CategoriaFin(id: 'almuerzo', nombre: 'Almuerzo', tipo: _g, padreId: 'comida'),
    CategoriaFin(id: 'otros', nombre: 'Otros', tipo: _g),
    CategoriaFin(id: 'sueldo', nombre: 'Sueldo', tipo: TipoMovimiento.ingreso),
  ];

  @override
  Future<List<Cuenta>> listarCuentas() async => const [
    Cuenta(id: 'yape', nombre: 'Yape', tipo: TipoCuenta.billetera),
    Cuenta(id: 'banco', nombre: 'Banco', tipo: TipoCuenta.banco),
  ];
}

class _Plan extends Fake implements PlanificacionRepository {
  @override
  Future<List<Programado>> listarProgramados() async => [
    Programado(id: 'a', nombre: 'Netflix', tipo: _g, monto: 44.9,
        proximaFecha: DateTime(2026, 12, 12), diaAncla: 12),
    Programado(id: 'b', nombre: 'Luz', tipo: _g, monto: 80,
        proximaFecha: DateTime(2026, 12, 8), diaAncla: 8),
    Programado(id: 'c', nombre: 'Alquiler', tipo: _g, monto: 800,
        proximaFecha: DateTime(2026, 12, 30), diaAncla: 30),
  ];

  @override
  Future<List<Presupuesto>> listarPresupuestos() async =>
      const [Presupuesto(id: 'z', categoriaId: 'comida', monto: 100)];
}

void main() {
  late _Movs movs;
  late FinanzasChat chat;

  setUp(() {
    movs = _Movs();
    chat = FinanzasChat(
      movimientos: movs,
      catalogo: _Cat(),
      planificacion: _Plan(),
      hoy: () => DateTime(2026, 12, 10),
    );
  });

  test('registra un gasto con verbo y avisa', () async {
    final t = await chat.intentar('gasté 15 en almuerzo con yape');
    expect(t, isNotNull);
    expect(t!.respuesta,
        'Listo, anoté un gasto de S/ 15.00 en Comida · Almuerzo, con Yape, hoy. '
        'Si algo no va, dime «borra el último».');
    expect(t.tablasCambiadas, ['movimientos']);
    expect(movs.lista.single.categoria, 'Comida');
    expect(movs.lista.single.cuentaId, 'yape');
  });

  test('el gasto sale como tarjeta con Deshacer y sin chips si dijiste todo',
      () async {
    final t = await chat.intentar('gasté 15 en almuerzo con yape');
    final tarjeta = t!.tarjetas.single as TarjetaGasto;
    expect(tarjeta.id, movs.lista.single.id);
    expect(tarjeta.monto, 15);
    expect(tarjeta.categoria, 'Comida · Almuerzo');
    expect(tarjeta.cuenta, 'Yape');
    expect(tarjeta.ingreso, isFalse);
    expect(t.correcciones, isEmpty);
    final r = await t.deshacer!.ejecutar();
    expect(r, contains('deshice'));
    expect(movs.lista, isEmpty);
  });

  test('ingreso y transferencia también salen como tarjeta', () async {
    final i = await chat.intentar('me pagaron 500 de sueldo en banco');
    expect((i!.tarjetas.single as TarjetaGasto).ingreso, isTrue);
    final tr = await chat.intentar('pasé 100 del banco a yape');
    final tt = tr!.tarjetas.single as TarjetaGasto;
    expect(tt.descripcion, 'Transferencia');
    expect(tt.cuenta, 'Banco a Yape');
    expect(tr.correcciones, isEmpty);
  });

  test('lo que supuse trae chips y el chip corrige lo último', () async {
    final t = await chat.intentar('gasté 20 con yape');
    // Sin categoría: cayó en Otros y ofrece las otras principales.
    expect(t!.correcciones.map((c) => c.etiqueta), ['Comida']);
    expect(movs.lista.single.categoriaId, 'otros');
    final c = await chat.intentar(t.correcciones.single.mensaje);
    expect(c!.respuesta, 'Listo, ahora está en Comida.');
    expect(movs.lista.single.categoriaId, 'comida');
    expect(movs.lista.single.categoria, 'Comida');

    final t2 = await chat.intentar('gasté 8 en almuerzo');
    // Sin cuenta: tomó la última usada (Yape) y ofrece el Banco.
    expect(t2!.correcciones.map((c) => c.mensaje), ['fue con banco']);
    final c2 = await chat.intentar('fue con banco');
    expect(c2!.respuesta, 'Listo, lo pasé a Banco.');
    expect(movs.lista.first.cuentaId, 'banco');
    expect(movs.lista.length, 2);
  });

  test('sin nada anotado, «fue con yape» no es una corrección', () async {
    expect(await chat.intentar('fue con yape'), isNull);
  });

  test('sin monto lo pregunta y luego guarda', () async {
    final t = await chat.intentar('pagué el almuerzo');
    expect(t!.respuesta, contains('¿Cuánto fue?'));
    expect(movs.lista, isEmpty);
    final t2 = await chat.intentar('12.50 soles');
    expect(t2!.respuesta, contains('S/ 12.50'));
    expect(movs.lista.single.monto, 12.5);
  });

  test('frases que no son de plata pasan de largo', () async {
    expect(await chat.intentar('crea tarea pagar la luz el 15'), isNull);
    expect(await chat.intentar('almorcé lomo saltado'), isNull);
    expect(await chat.intentar('qué tareas tengo hoy'), isNull);
    expect(await chat.intentar('cuánto tengo que estudiar'), isNull);
  });

  test('responde cuánto gasté', () async {
    await chat.intentar('gasté 15 en almuerzo');
    await chat.intentar('gasté 5 en almuerzo');
    final t = await chat.intentar('¿cuánto gasté en comida este mes?');
    expect(t!.respuesta, 'Este mes gastaste S/ 20.00 en Comida (2 movimientos).');
    expect(t.tablasCambiadas, isEmpty);
  });

  test('borra el último solo si confirma', () async {
    await chat.intentar('gasté 15 en almuerzo');
    await chat.intentar('me pagaron 500 de sueldo');
    final t = await chat.intentar('borra el último gasto');
    expect(t!.respuesta, contains('gasto de S/ 15.00'));
    expect(t.opciones, isNotNull);
    final no = await chat.intentar('no');
    expect(no!.respuesta, contains('no borré'));
    expect(movs.lista, hasLength(2));

    await chat.intentar('borra el último');
    final si = await chat.intentar('Sí, bórralo');
    expect(si!.respuesta, startsWith('Borrado'));
    expect(movs.lista.single.tipo, _g); // se fue el ingreso (el último)
  });

  test('qué me toca pagar', () async {
    final t = await chat.intentar('¿qué me toca pagar?');
    expect(t!.respuesta,
        'En los próximos 7 días: Luz S/ 80.00 (vencido), Netflix S/ 44.90 (el 12). '
        'Total S/ 124.90.');
  });

  test('avisa al cruzar el presupuesto', () async {
    final t = await chat.intentar('gasté 85 en almuerzo');
    expect(t!.respuesta, contains('Ojo: ya vas 85 % del presupuesto de Comida'));
  });

  test('cómo cierro el mes', () async {
    await chat.intentar('me pagaron 1000 de sueldo');
    await chat.intentar('gasté 100 en almuerzo');
    final t = await chat.intentar('¿cómo cierro el mes?');
    // 100 en 10 días = 10/día; faltan 21 días → 210; programados 924.90.
    expect(t!.respuesta, startsWith('Si sigues gastando S/ 10.00 al día, cierras el mes con'));
    expect(t.respuesta, contains('S/ 924.90 de pagos programados'));
  });
}
