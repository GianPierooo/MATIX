import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/finanzas/domain/deudas.dart';
import 'package:matix/features/finanzas/domain/movimiento.dart';
import 'package:matix/features/finanzas/domain/pagos.dart';
import 'package:matix/features/finanzas/domain/planificacion.dart';

String _s(double v) => 'S/ ${v.toStringAsFixed(2)}';

Programado _p(String id, double monto, DateTime proxima,
        {Frecuencia frec = Frecuencia.mensual,
        TipoMovimiento tipo = TipoMovimiento.gasto,
        bool activo = true}) =>
    Programado(
      id: id,
      nombre: id,
      tipo: tipo,
      monto: monto,
      proximaFecha: proxima,
      diaAncla: proxima.day,
      frecuencia: frec,
      activo: activo,
    );

Deuda _d(String id, double monto, DateTime? vence,
        {DireccionDeuda dir = DireccionDeuda.debo, bool cerrada = false}) =>
    Deuda(
      id: id,
      persona: 'Ana',
      direccion: dir,
      monto: monto,
      fecha: DateTime(2026, 11, 1),
      vence: vence,
      cerrada: cerrada,
    );

void main() {
  // Miércoles 9 de diciembre de 2026; la semana cierra el domingo 13.
  final hoy = DateTime(2026, 12, 9, 15);

  test('une programados de gasto y deudas que debes, con atrasados', () {
    final pagos = pagosPrevistos(
      programados: [
        _p('luz', 80, DateTime(2026, 11, 20)), // atrasado desde noviembre
        _p('netflix', 45, DateTime(2026, 12, 11)),
        _p('sueldo', 3000, DateTime(2026, 12, 15), tipo: TipoMovimiento.ingreso),
        _p('pausado', 10, DateTime(2026, 12, 10), activo: false),
      ],
      deudas: [
        _d('d1', 100, DateTime(2026, 12, 12)),
        _d('d2', 50, DateTime(2026, 12, 12), dir: DireccionDeuda.meDeben),
        _d('d3', 50, null),
        _d('d4', 50, DateTime(2026, 12, 1), cerrada: true),
      ],
      desde: DateTime(2026, 12, 1),
      hasta: DateTime(2026, 12, 31),
      hoy: hoy,
    );
    expect([for (final p in pagos) '${p.id} ${p.fecha.day} ${p.atrasado}'], [
      'luz 20 true', // solo una vez aunque diciembre 20 también pase
      'netflix 11 false',
      'd1 12 false',
      'luz 20 false',
    ]);
    expect(pagos.first.sePuedePagar, isTrue);
    expect(pagos.last.sePuedePagar, isFalse); // la de diciembre aún no toca
    expect(pagos[2].nombre, 'Devolver a Ana');
  });

  test('esta semana pagas: de hoy al domingo, aparte lo atrasado', () {
    final pagos = pagosPrevistos(
      programados: [
        _p('luz', 80, DateTime(2026, 11, 20)),
        _p('netflix', 45.5, DateTime(2026, 12, 11)),
        _p('agua', 30, DateTime(2026, 12, 14)), // lunes: otra semana
      ],
      deudas: [_d('d1', 100, DateTime(2026, 12, 13))],
      desde: DateTime(2026, 12, 1),
      hasta: DateTime(2026, 12, 31),
      hoy: hoy,
    );
    final r = resumenPagosSemana(pagos, hoy);
    expect(r.estaSemana, 145.5);
    expect(r.nSemana, 2);
    expect(r.atrasado, 80);
    expect(r.nAtrasados, 1);
    expect(finDeSemana(hoy), DateTime(2026, 12, 13));
  });

  test('pagos por día del mes para el calendario', () {
    final pagos = pagosPrevistos(
      programados: [_p('gym', 20, DateTime(2026, 12, 2), frec: Frecuencia.semanal)],
      deudas: const [],
      desde: DateTime(2026, 12, 1),
      hasta: DateTime(2027, 1, 31),
      hoy: DateTime(2026, 12, 1),
    );
    final dic = pagosPorDia(pagos, 2026, 12);
    expect(dic.keys.toList(), [2, 9, 16, 23, 30]);
    expect(pagosPorDia(pagos, 2027, 1).keys.first, 6);
  });

  test('avisos de deudas: un día antes y el mismo día, solo futuros', () {
    final avisos = avisosDeudasPorVencer(
      [
        _d('d1', 100, DateTime(2026, 12, 12)),
        _d('d2', 100, DateTime(2026, 12, 9)), // hoy, ya pasaron las 9
        _d('d3', 100, DateTime(2026, 12, 12), dir: DireccionDeuda.meDeben),
      ],
      hoy,
      soles: _s,
    );
    expect([for (final a in avisos) a.clave], [
      'fin-deuda-d1-2026-12-12-antes',
      'fin-deuda-d3-2026-12-12-antes',
      'fin-deuda-d1-2026-12-12-dia',
      'fin-deuda-d3-2026-12-12-dia',
    ]);
    expect(avisos.first.cuando, DateTime(2026, 12, 11, 9));
    expect(avisos.first.titulo, 'Mañana vence lo de Ana');
    expect(avisos.first.cuerpo, startsWith('S/ 100.00.'));
  });

  test('avisos de deudas: pasadas las 9 de hoy ya no hay aviso de hoy', () {
    final avisos = avisosDeudasPorVencer(
      [_d('d1', 100, DateTime(2026, 12, 9))],
      DateTime.utc(2026, 12, 9, 10), // la hora de Lima viene así
      soles: _s,
    );
    expect(avisos, isEmpty);
  });

  test('resto del mes y próximos: atrasados primero, luego por fecha', () {
    final pagos = pagosPrevistos(
      programados: [
        _p('luz', 80, DateTime(2026, 11, 20)), // atrasado
        _p('netflix', 45, DateTime(2026, 12, 11)), // esta semana
        _p('alquiler', 900, DateTime(2026, 12, 30)), // resto del mes
        _p('cable', 60, DateTime(2027, 1, 5)), // otro mes
      ],
      deudas: [_d('d1', 100, DateTime(2026, 12, 16))],
      desde: DateTime(2026, 12, 1),
      hasta: DateTime(2027, 1, 31),
      hoy: hoy,
    );
    // Alquiler + deuda del 16 + la luz del 20 (la siguiente, aparte de la atrasada).
    expect(restoDelMes(pagos, hoy), 1080);
    expect([for (final p in proximosPagos(pagos, hoy)) p.id],
        ['luz', 'netflix', 'd1', 'luz', 'alquiler', 'cable']);
    expect([for (final p in proximosPagos(pagos, hoy, dias: 5)) p.id],
        ['luz', 'netflix']);
    expect(clavePago(pagos.first), 'programado-luz-2026-11-20');
  });
}
