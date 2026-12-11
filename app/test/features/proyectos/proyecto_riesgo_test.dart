import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/proyectos/domain/proyecto.dart';

Proyecto _p({required int diasQuieto, DateTime? meta, bool activo = true}) {
  final ultima = DateTime.now().subtract(Duration(days: diasQuieto, hours: 1));
  return Proyecto(
    id: 'p',
    nombre: 'p',
    estado: activo ? EstadoProyecto.activo : EstadoProyecto.aparcado,
    ultimaActividadEn: ultima,
    creadoEn: ultima,
    actualizadoEn: ultima,
    fechaMeta: meta,
  );
}

void main() {
  final meta = DateTime(2027, 3, 1);

  test('en riesgo solo con 14 días quieto Y fecha meta', () {
    expect(_p(diasQuieto: 14, meta: meta).enRiesgo, isTrue);
    expect(_p(diasQuieto: 13, meta: meta).enRiesgo, isFalse);
    expect(_p(diasQuieto: 30).enRiesgo, isFalse);
    expect(_p(diasQuieto: 30, meta: meta, activo: false).enRiesgo, isFalse);
  });

  test('sin fecha meta y quieto queda en gris "Sin actividad"', () {
    final p = _p(diasQuieto: 20);
    expect(p.sinActividad, isTrue);
    expect(p.etiquetaEstado, 'Sin actividad');
    expect(_p(diasQuieto: 5).sinActividad, isFalse);
    expect(_p(diasQuieto: 20, meta: meta).etiquetaEstado, contains('En riesgo'));
  });

  test('fromJson lee la fecha meta', () {
    final p = Proyecto.fromJson({
      'id': 'x',
      'nombre': 'x',
      'estado': 'activo',
      'ultima_actividad_en': '2026-12-01T00:00:00Z',
      'creado_en': '2026-12-01T00:00:00Z',
      'actualizado_en': '2026-12-01T00:00:00Z',
      'fecha_meta': '2027-03-01',
    });
    expect(p.fechaMeta, DateTime(2027, 3, 1));
  });
}
