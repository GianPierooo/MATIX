import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/finanzas/domain/avisos_hoy_plata.dart';
import 'package:matix/features/finanzas/domain/movimiento.dart';
import 'package:matix/features/finanzas/domain/pagos.dart';
import 'package:matix/features/finanzas/domain/planificacion.dart';
import 'package:matix/features/hoy/domain/aviso_hoy.dart';

String _s(double v) => 'S/ ${v.toStringAsFixed(2)}';

Programado _p(String id, double monto, DateTime proxima) => Programado(
      id: id,
      nombre: id,
      tipo: TipoMovimiento.gasto,
      monto: monto,
      proximaFecha: proxima,
      diaAncla: proxima.day,
      frecuencia: Frecuencia.mensual,
    );

AvancePresupuesto _tope(double gastado) => AvancePresupuesto(
      presupuesto: const Presupuesto(id: 't', categoriaId: '', monto: 1000),
      gastado: gastado,
      diasRestantes: 18,
      diasTotales: 31,
      diaActual: 13,
    );

void main() {
  final hoy = DateTime(2026, 12, 13, 9);
  final pagos = pagosPrevistos(
    programados: [
      _p('Luz', 80, DateTime(2026, 12, 10)), // atrasada
      _p('Internet', 99, DateTime(2026, 12, 13)), // hoy
      _p('Celular', 59, DateTime(2026, 12, 14)), // mañana
      _p('Alquiler', 900, DateTime(2026, 12, 30)), // lejos: no avisa
    ],
    deudas: const [],
    desde: DateTime(2026, 12, 13),
    hasta: DateTime(2026, 12, 31),
    hoy: hoy,
  );

  test('pagos atrasados, de hoy y de mañana, con Ya pagué', () {
    final a = ordenarAvisos(avisosHoyPlata(pagos: pagos, hoy: hoy, soles: _s));
    expect([for (final x in a) x.titulo], [
      'Luz está atrasado',
      'Internet vence hoy',
      'Celular vence mañana',
    ]);
    expect(a.first.area, AreaAviso.plata);
    expect(a.first.accion, 'Ya pagué');
    expect(a.first.ruta, 'pagos');
    expect(a[1].id, 'pago:programado-Internet-2026-12-13');
    expect(a[1].detalle, 'S/ 99.00');
    expect(a[2].prioridad, PrioridadAviso.alta);
  });

  test('tope al 80 % y al 100 %', () {
    List<AvisoHoy> con(double g) =>
        avisosHoyPlata(pagos: const [], hoy: hoy, tope: _tope(g), soles: _s);
    expect(con(500), isEmpty);
    final a80 = con(850).single;
    expect(a80.id, 'plata:tope-80');
    expect(a80.titulo, 'Llevas 85 % de tu tope del mes');
    expect(a80.detalle, 'Te quedan S/ 150.00');
    final a100 = con(1200).single;
    expect(a100.id, 'plata:tope-100');
    expect(a100.prioridad, PrioridadAviso.alta);
    expect(a100.detalle, 'S/ 1200.00 de S/ 1000.00');
  });
}
