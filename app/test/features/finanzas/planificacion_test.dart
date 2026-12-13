import 'package:flutter_test/flutter_test.dart';
import 'package:matix/core/notificaciones/plan_avisos.dart';
import 'package:matix/features/finanzas/application/avisos_programados.dart';
import 'package:matix/features/finanzas/domain/catalogo_finanzas.dart';
import 'package:matix/features/finanzas/domain/movimiento.dart';
import 'package:matix/features/finanzas/domain/planificacion.dart';

/// Bloque C de Finanzas (0068): pagos programados y presupuestos. Puro.

const _g = TipoMovimiento.gasto;
final hoy = DateTime(2026, 12, 10);

final arbol = ArbolCategorias(const [
  CategoriaFin(id: 'comida', nombre: 'Comida', tipo: _g),
  CategoriaFin(id: 'almuerzo', nombre: 'Almuerzo', tipo: _g, padreId: 'comida'),
  CategoriaFin(id: 'taxi', nombre: 'Taxi', tipo: _g),
]);

Movimiento _m(double monto, String? cat, {DateTime? fecha, String id = 'x', String texto = 'Otros'}) =>
    Movimiento(
      id: id,
      tipo: _g,
      monto: monto,
      categoria: texto,
      fecha: fecha ?? hoy,
      creadoEn: hoy,
      actualizadoEn: hoy,
      categoriaId: cat,
    );

Programado _p({
  DateTime? proxima,
  Frecuencia frec = Frecuencia.mensual,
  int ancla = 10,
  int aviso = 1,
  DateTime? hasta,
  bool activo = true,
}) => Programado(
  id: 'p1',
  nombre: 'Netflix',
  tipo: _g,
  monto: 44.9,
  proximaFecha: proxima ?? hoy,
  diaAncla: ancla,
  frecuencia: frec,
  avisarDiasAntes: aviso,
  hasta: hasta,
  activo: activo,
);

void main() {
  group('siguienteFecha (espejo de fin_siguiente_fecha)', () {
    test('mismos casos que la prueba SQL como anon', () {
      expect(siguienteFecha(DateTime(2027, 1, 31), Frecuencia.mensual, 1, 31), DateTime(2027, 2, 28));
      expect(siguienteFecha(DateTime(2027, 2, 28), Frecuencia.mensual, 1, 31), DateTime(2027, 3, 31));
      expect(siguienteFecha(DateTime(2026, 12, 10), Frecuencia.semanal, 2, 10), DateTime(2026, 12, 24));
      expect(siguienteFecha(DateTime(2028, 2, 29), Frecuencia.anual, 1, 29), DateTime(2029, 2, 28));
      expect(siguienteFecha(hoy, Frecuencia.unica, 1, 10), isNull);
      expect(siguienteFecha(DateTime(2026, 12, 15), Frecuencia.mensual, 1, 15), DateTime(2027, 1, 15));
    });

    test('fechasHasta respeta el fin y lo único', () {
      expect(_p().fechasHasta(DateTime(2027, 2, 10)),
          [DateTime(2026, 12, 10), DateTime(2027, 1, 10), DateTime(2027, 2, 10)]);
      expect(_p(hasta: DateTime(2027, 1, 1)).fechasHasta(DateTime(2027, 6, 1)), [hoy]);
      expect(_p(frec: Frecuencia.unica).fechasHasta(DateTime(2027, 6, 1)), [hoy]);
      expect(_p(activo: false).fechasHasta(DateTime(2027, 6, 1)), isEmpty);
    });
  });

  test('filaProgramado', () {
    final f = filaProgramado(
      nombre: ' Netflix ',
      tipo: _g,
      monto: 44.899,
      proximaFecha: DateTime(2026, 12, 31),
      categoriaId: 'c',
      cuentaDestinoId: 'no-va',
    );
    expect(f['nombre'], 'Netflix');
    expect(f['monto'], 44.9);
    expect(f['proxima_fecha'], '2026-12-31');
    expect(f['dia_ancla'], 31);
    expect(f['cuenta_destino_id'], isNull);
    expect(f['frecuencia'], 'mensual');
  });

  test('fromJson', () {
    final p = Programado.fromJson({
      'id': 'a', 'nombre': 'Alquiler', 'tipo': 'gasto', 'monto': 800,
      'proxima_fecha': '2026-12-31', 'dia_ancla': 31, 'frecuencia': 'mensual',
      'cada': 1, 'avisar_dias_antes': 2, 'activo': true, 'etiquetas': ['casa'],
    });
    expect(p.monto, 800.0);
    expect(p.diaAviso, DateTime(2026, 12, 29));
    expect(p.etiquetas, ['casa']);
  });

  test('estado y por pagar', () {
    expect(estadoPago(_p(proxima: DateTime(2026, 12, 8)), hoy), EstadoPago.vencido);
    expect(estadoPago(_p(), hoy), EstadoPago.hoy);
    expect(estadoPago(_p(proxima: DateTime(2026, 12, 11)), hoy), EstadoPago.pronto);
    expect(estadoPago(_p(proxima: DateTime(2026, 12, 12)), hoy), EstadoPago.despues);
    expect(estadoPago(_p(proxima: DateTime(2026, 12, 12), aviso: 3), hoy), EstadoPago.pronto);
    final lista = porPagar([
      _p(proxima: DateTime(2026, 12, 11)),
      _p(proxima: DateTime(2026, 12, 8)),
      _p(proxima: DateTime(2026, 12, 20)),
    ], hoy);
    expect(lista.map((p) => p.proximaFecha.day), [8, 11]);
  });

  test('avisos del pago: antes, el día y atrasado, con Ya pagué', () {
    // 9 dic 2026, 8:00 en Lima (13:00 UTC).
    final ahora = DateTime.utc(2026, 12, 9, 13);
    final s = solicitudesPago(pagoAvisoDe(_p(proxima: DateTime(2026, 12, 11))), ahora);
    expect(s.map((x) => x.titulo), [
      'Te toca pagar Netflix mañana',
      'Hoy vence Netflix',
      'Se te pasó Netflix',
    ]);
    expect(s.first.cuerpo, startsWith('S/ 44.90.'));
    expect(s.first.payload, 'pago:p1:2026-12-11');
    expect(s.every((x) => x.acciones == AccionesAviso.pago), isTrue);
    expect(idAvisoPrevio('p1'), isNot(idAvisoDia('p1')));
  });

  group('presupuestos', () {
    const pz = Presupuesto(id: 'z', categoriaId: 'comida', monto: 300);

    test('suma la principal con sus subcategorías y textos viejos', () {
      final a = avancePresupuesto(pz, [
        _m(100, 'almuerzo'),
        _m(50, 'comida', fecha: DateTime(2026, 12, 1)),
        _m(20, null, texto: 'Comida'),
        _m(99, 'taxi'),
        _m(500, 'almuerzo', fecha: DateTime(2026, 11, 30)),
      ], arbol, hoy);
      expect(a.gastado, 170);
      expect(a.restante, 130);
      expect(a.diasTotales, 31);
      expect(a.diaActual, 10);
      expect(a.diasRestantes, 22);
      expect(a.porDia, closeTo(130 / 22, 0.001));
      expect(a.nivel, NivelPresupuesto.bien);
      // A día 10 de 31, lo parejo es ~96.8; 170 es ir rápido.
      expect(a.adelantado, isTrue);
    });

    test('semanal va de lunes a domingo', () {
      final (d, h) = periodoPresupuesto(true, hoy); // jueves
      expect(d, DateTime(2026, 12, 7));
      expect(h, DateTime(2026, 12, 13));
    });

    test('aviso al cruzar el 80 % y el 100 %', () {
      final antes = [_m(200, 'almuerzo', id: 'a')];
      String soles(double v) => 'S/ ${v.toStringAsFixed(2)}';
      expect(
        avisoTrasGasto(nuevo: _m(30, 'almuerzo', id: 'b'), antes: antes,
            presupuestos: [pz], arbol: arbol, hoy: hoy, soles: soles),
        isNull, // 230 = 77 %
      );
      final a80 = avisoTrasGasto(nuevo: _m(50, 'almuerzo', id: 'b'), antes: antes,
          presupuestos: [pz], arbol: arbol, hoy: hoy, soles: soles);
      expect(a80, startsWith('Ojo: ya vas 83 % del presupuesto de Comida este mes.'));
      final a100 = avisoTrasGasto(nuevo: _m(120, 'almuerzo', id: 'b'), antes: antes,
          presupuestos: [pz], arbol: arbol, hoy: hoy, soles: soles);
      expect(a100, 'Ojo: te pasaste del presupuesto de Comida este mes (S/ 320.00 de S/ 300.00).');
      // Otra categoría: nada.
      expect(
        avisoTrasGasto(nuevo: _m(500, 'taxi', id: 'b'), antes: antes,
            presupuestos: [pz], arbol: arbol, hoy: hoy, soles: soles),
        isNull,
      );
    });
  });

  group('tope general del mes (0071) y avisos de tope', () {
    String soles(double v) => 'S/ ${v.toStringAsFixed(2)}';
    const tope = Presupuesto(id: 't1', categoriaId: kTopeGeneral, monto: 1000);

    test('sin categoría en la BD = tope general que cuenta todo el gasto', () {
      final p = Presupuesto.fromJson(const {
        'id': 't1', 'categoria_id': null, 'monto': 1000, 'periodo': 'mensual',
      });
      expect(p.esTopeGeneral, isTrue);
      final a = avancePresupuesto(p, [
        _m(300, 'almuerzo'), _m(200, 'taxi'), _m(100, null),
        _m(999, 'taxi', fecha: DateTime(2026, 11, 30)), // otro mes
      ], arbol, hoy);
      expect(a.gastado, 600);
    });

    test('avisoTope: nada bajo 80 %, alerta y excedido con clave única', () {
      expect(avisoTope(tope, [_m(790, 'taxi')], arbol, hoy, soles: soles), isNull);
      final a = avisoTope(tope, [_m(850, 'taxi')], arbol, hoy, soles: soles)!;
      expect(a.nivel, NivelPresupuesto.alerta);
      expect(a.titulo, 'Ya vas 85 % de tu tope este mes');
      expect(a.cuerpo, startsWith('Te quedan S/ 150.00 de tu tope del mes'));
      expect(a.clave, 'fin-tope-t1-2026-12-01-alerta');
      final e = avisoTope(tope, [_m(1200, 'taxi')], arbol, hoy, soles: soles)!;
      expect(e.nivel, NivelPresupuesto.excedido);
      expect(e.titulo, 'Te pasaste de tu tope este mes');
      expect(e.clave, 'fin-tope-t1-2026-12-01-excedido');
      expect('${e.titulo}${e.cuerpo}', isNot(contains('*')));
    });

    test('avisosTope ordena del más grave y nombra la categoría', () {
      const comida = Presupuesto(id: 'c1', categoriaId: 'comida', monto: 100);
      final l = avisosTope([tope, comida], [_m(120, 'almuerzo'), _m(700, 'taxi')],
          arbol, hoy, soles: soles);
      expect(l.map((a) => a.clave), [
        'fin-tope-c1-2026-12-01-excedido',
        'fin-tope-t1-2026-12-01-alerta',
      ]);
      expect(l.first.titulo, 'Te pasaste en Comida este mes');
    });

    test('avisoTrasGasto también avisa por el tope del mes', () {
      final t = avisoTrasGasto(nuevo: _m(100, 'taxi', id: 'b'),
          antes: [_m(750, 'almuerzo', id: 'a')], presupuestos: [tope],
          arbol: arbol, hoy: hoy, soles: soles);
      expect(t, startsWith('Ojo: ya vas 85 % de tu tope del mes.'));
    });
  });
}
