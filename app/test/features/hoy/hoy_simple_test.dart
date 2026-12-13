import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/finanzas/domain/movimiento.dart';
import 'package:matix/features/hoy/domain/hoy.dart';
import 'package:matix/features/tareas/domain/tarea.dart';

Tarea t(String id, {DateTime? recordar}) {
  final base = DateTime.utc(2026, 1, 1);
  return Tarea(
    id: id,
    titulo: id,
    recordarEn: recordar,
    vecesReprogramada: 2,
    creadaEn: base,
    actualizadaEn: base,
  );
}

Movimiento m(TipoMovimiento tipo, double monto, DateTime fecha) {
  final base = DateTime.utc(2026, 1, 1);
  return Movimiento(
    id: '$tipo$monto$fecha',
    tipo: tipo,
    monto: monto,
    categoria: 'x',
    fecha: fecha,
    nota: '',
    creadoEn: base,
    actualizadoEn: base,
  );
}

void main() {
  test('AHORA: sin bloque con hora, la primera de hoy; sin nada, null', () {
    expect(tareaAhora(null, [t('a'), t('b')])!.id, 'a');
    expect(tareaAhora(null, const []), isNull);
  });

  test('gastado hoy suma solo gastos del día', () {
    final hoy = DateTime(2026, 12, 13);
    final l = [
      m(TipoMovimiento.gasto, 20, DateTime(2026, 12, 13)),
      m(TipoMovimiento.gasto, 15.5, DateTime(2026, 12, 13)),
      m(TipoMovimiento.ingreso, 100, DateTime(2026, 12, 13)),
      m(TipoMovimiento.gasto, 9, DateTime(2026, 12, 12)),
    ];
    expect(gastadoHoy(l, hoy), 35.5);
  });

  test('posponer a un instante mueve plazo y recordatorio', () {
    final cuando = DateTime.utc(2026, 12, 13, 23);
    final c = cambiosPosponerA(t('a', recordar: DateTime.utc(2026)), cuando);
    expect(c['vence_en'], cuando.toIso8601String());
    expect(c['recordar_en'], cuando.toIso8601String());
    expect(c['bloque_inicio'], isNull);
    expect(c['veces_reprogramada'], 3);
    expect(cambiosPosponerA(t('b'), cuando)['recordar_en'], isNull);
  });
}
