import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/finanzas/domain/movimiento.dart';
import 'package:matix/features/proyectos/domain/proyecto.dart';
import 'package:matix/features/semana/domain/resumen_semana.dart';
import 'package:matix/features/sueno/domain/registro_sueno.dart';
import 'package:matix/features/tareas/domain/tarea.dart';

Tarea _t(String id, DateTime? hecha) => Tarea(
  id: id,
  titulo: id,
  completada: hecha != null,
  completadaEn: hecha,
  creadaEn: DateTime.utc(2026),
  actualizadaEn: DateTime.utc(2026),
);

Movimiento _g(double monto, String cat, DateTime fecha) => Movimiento(
  id: '$cat$monto',
  tipo: TipoMovimiento.gasto,
  monto: monto,
  categoria: cat,
  fecha: fecha,
  nota: '',
  creadoEn: DateTime.utc(2026),
  actualizadoEn: DateTime.utc(2026),
);

Proyecto _p(String n, DateTime ultima) => Proyecto(
  id: n,
  nombre: n,
  estado: EstadoProyecto.activo,
  ultimaActividadEn: ultima,
  creadoEn: DateTime.utc(2026),
  actualizadoEn: DateTime.utc(2026),
);

void main() {
  // Domingo 13 dic 2026, 20:00 en Lima. La semana va del lunes 7 al 13.
  final ahora = DateTime.utc(2026, 12, 14, 1);

  test('cuenta por día de Lima, compara y sugiere el foco', () {
    final r = armarSemana(
      tareas: [
        _t('lun', DateTime.utc(2026, 12, 7, 15)),
        _t('mie1', DateTime.utc(2026, 12, 9, 15)),
        _t('mie2', DateTime.utc(2026, 12, 9, 18)),
        // 13 dic 22:00 en Lima = 14 dic 03:00 UTC: cuenta el domingo.
        _t('dom', DateTime.utc(2026, 12, 14, 3)),
        _t('antes', DateTime.utc(2026, 12, 3, 15)),
        _t('pendiente', null),
      ],
      movimientos: [
        _g(100, 'Comida', DateTime.utc(2026, 12, 8)),
        _g(50, 'Comida', DateTime.utc(2026, 12, 10)),
        _g(80, 'Transporte', DateTime.utc(2026, 12, 11)),
        _g(999, 'Viaje', DateTime.utc(2026, 12, 2)),
      ],
      proyectos: [
        _p('Logimatix', DateTime.utc(2026, 12, 10, 15)),
        _p('OneXotic', DateTime.utc(2026, 11, 20, 15)),
        _p('Web', DateTime.utc(2026, 12, 1, 15)),
      ],
      ahora: ahora,
    );
    expect(r.lunes, DateTime.utc(2026, 12, 7));
    expect(r.hechasPorDia, [1, 0, 2, 0, 0, 0, 1]);
    expect(r.hechas, 4);
    expect(r.comparacion, '3 más que la anterior');
    expect(r.gastado, 230);
    expect(r.categoriaTop, 'Comida');
    expect(r.montoTop, 150);
    expect(r.activos, 3);
    expect(r.avanzaron, 1);
    expect(r.atrasado!.nombre, 'OneXotic');
    expect(
      r.sugerencia,
      'Tu mejor día fue el miércoles. Lo que más se atrasó: OneXotic. '
      '¿Lo dejamos como foco de la próxima semana?',
    );
  });

  test('semana vacía', () {
    final r = armarSemana(
      tareas: const [],
      movimientos: const [],
      proyectos: const [],
      ahora: ahora,
    );
    expect(r.mejorDia, isNull);
    expect(r.atrasado, isNull);
    expect(
      r.sugerencia,
      'Esta semana no cerraste tareas. La próxima arrancamos suave.',
    );
  });

  test('Tu semana: el sueño promedia las noches que despiertan en la semana',
      () {
    final lunes = DateTime.utc(2026, 12, 21);
    NocheSueno n(int dia, int horas) => NocheSueno(
      noche: DateTime.utc(2026, 12, dia),
      acostado: DateTime.utc(2026, 12, dia, 4),
      despertado: DateTime.utc(2026, 12, dia, 4 + horas),
    );
    final r = suenoDeLaSemana([
      n(20, 7), // domingo a lunes: cuenta
      n(21, 8),
      n(26, 6), // sábado a domingo: cuenta
      n(27, 9), // domingo a lunes siguiente: no
      n(13, 5), // otra semana: no
      NocheSueno(noche: DateTime.utc(2026, 12, 22)), // incompleta: no
    ], lunes);
    expect(r.noches, 3);
    expect(r.promedio, const Duration(hours: 7));
    expect(suenoDeLaSemana(const [], lunes).promedio, isNull);
  });
}
