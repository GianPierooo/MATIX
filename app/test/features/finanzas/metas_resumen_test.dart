import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/finanzas/application/metas_resumen.dart';
import 'package:matix/features/finanzas/domain/metas.dart';
import 'package:matix/features/finanzas/domain/movimiento.dart';
import 'package:matix/features/finanzas/domain/pagos.dart';
import 'package:matix/features/finanzas/domain/planificacion.dart';
import 'package:matix/features/metas/domain/resumen_meta.dart';

String _s(double v) => 'S/ ${v.toStringAsFixed(2)}';

MetaCompra _m(double monto, double apartado,
        {DateTime? fecha, EstadoMeta estado = EstadoMeta.activa}) =>
    MetaCompra(
      id: 'x',
      nombre: 'la bici',
      monto: monto,
      creadoEn: DateTime(2026, 12, 1),
      fechaMeta: fecha,
      estado: estado,
      aportes: [
        if (apartado != 0)
          AporteMeta(id: 'a', metaId: 'x', monto: apartado, fecha: DateTime(2026, 12, 1)),
      ],
    );

void main() {
  final hoy = DateTime(2026, 12, 16);
  final fecha = DateTime(2027, 3, 1);

  test('meta de compra como ResumenMeta', () {
    final r = resumenDeMetaCompra(_m(900, 100, fecha: fecha), hoy, soles: _s);
    expect(r.id, 'compra-x');
    expect(r.area, AreaMeta.finanzas);
    expect(r.estado, EstadoAvanceMeta.enCamino);
    expect(r.detalle, 'Te faltan S/ 800.00 para la bici.');
    expect(r.siguientePaso, startsWith('Aparta S/ '));
    expect(resumenDeMetaCompra(_m(900, 400, fecha: fecha), hoy, soles: _s).estado,
        EstadoAvanceMeta.adelantada);
    expect(resumenDeMetaCompra(_m(900, 0), hoy, soles: _s).estado,
        EstadoAvanceMeta.sinRitmo);
    expect(resumenDeMetaCompra(_m(100, 100), hoy, soles: _s).estado,
        EstadoAvanceMeta.cumplida);
    expect(resumenDeMetaCompra(_m(900, 0, fecha: DateTime(2026, 12, 10)), hoy, soles: _s)
        .estado, EstadoAvanceMeta.enRiesgo);
    expect(resumenDeMetaCompra(_m(900, 0, estado: EstadoMeta.archivada), hoy, soles: _s)
        .estado, EstadoAvanceMeta.pausada);
  });

  test('pagos del mes: atrasado = en riesgo; progreso = pagados / del mes', () {
    final luz = Programado(
        id: 'luz', nombre: 'Luz', tipo: TipoMovimiento.gasto, monto: 80,
        proximaFecha: DateTime(2026, 12, 10), diaAncla: 10);
    final pagos = pagosPrevistos(
        programados: [luz], deudas: const [],
        desde: DateTime(2026, 12, 1), hasta: DateTime(2026, 12, 31), hoy: hoy);
    final pagado = Movimiento(
        id: 'm', tipo: TipoMovimiento.gasto, monto: 45, categoria: 'Netflix',
        fecha: DateTime(2026, 12, 5), creadoEn: hoy, actualizadoEn: hoy,
        programadoId: 'netflix');
    final r = resumenDePagosMes(
        pagos: pagos, movimientos: [pagado], hoy: hoy, soles: _s)!;
    expect(r.estado, EstadoAvanceMeta.enRiesgo);
    expect(r.progreso, 0.5);
    expect(r.detalle, 'Tienes un pago atrasado de S/ 80.00.');
    expect(resumenDePagosMes(pagos: const [], movimientos: const [], hoy: hoy, soles: _s),
        isNull);
  });
}
