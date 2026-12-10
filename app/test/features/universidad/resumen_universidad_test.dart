import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/evaluaciones/domain/evaluacion.dart';
import 'package:matix/features/universidad/domain/resumen_universidad.dart';

final _ahora = DateTime(2026, 12, 10, 9);

Evaluacion _ev(
  String id,
  DateTime fecha, {
  double? nota,
  double? peso,
  double? max,
}) => Evaluacion(
  id: id,
  cursoId: 'c',
  titulo: id,
  tipo: TipoEvaluacion.examen,
  fecha: fecha,
  peso: peso,
  notaObtenida: nota,
  notaMaxima: max,
  creadaEn: _ahora,
  actualizadaEn: _ahora,
);

void main() {
  test('cuándo, por día calendario', () {
    expect(cuandoLegible(DateTime(2026, 12, 10, 23), _ahora), 'Hoy');
    expect(cuandoLegible(DateTime(2026, 12, 11, 0, 5), _ahora), 'Mañana');
    expect(cuandoLegible(DateTime(2026, 12, 14), _ahora), 'En 4 días');
    expect(cuandoLegible(DateTime(2026, 12, 9), _ahora), 'Ayer');
    expect(cuandoLegible(DateTime(2026, 12, 6), _ahora), 'Hace 4 días');
  });

  test('próximas: sin nota, desde hoy, dentro de la ventana y ordenadas', () {
    final evs = [
      _ev('lejos', DateTime(2027, 2, 1)),
      _ev('pasado', DateTime(2026, 12, 9)),
      _ev('hoy-temprano', DateTime(2026, 12, 10, 7)),
      _ev('calificada', DateTime(2026, 12, 12), nota: 15),
      _ev('viernes', DateTime(2026, 12, 12)),
    ];
    expect(proximasEvaluaciones(evs, _ahora).map((e) => e.id), [
      'hoy-temprano',
      'viernes',
    ]);
  });

  test('pendientes de nota: pasadas sin nota, la más reciente primero', () {
    final evs = [
      _ev('vieja', DateTime(2026, 12, 1)),
      _ev('ayer', DateTime(2026, 12, 9)),
      _ev('con nota', DateTime(2026, 12, 8), nota: 12),
      _ev('muy vieja', DateTime(2026, 6, 1)),
    ];
    expect(pendientesDeNota(evs, _ahora).map((e) => e.id), ['ayer', 'vieja']);
  });

  test('promedio ponderado y normalizado a 20', () {
    expect(
      promedioSobre20([
        _ev('a', _ahora, nota: 16, peso: 30),
        _ev('b', _ahora, nota: 10, peso: 10),
      ]),
      closeTo(14.5, 1e-9),
    );
    // Una nota sobre 100 cuenta como sobre 20.
    expect(promedioSobre20([_ev('a', _ahora, nota: 80, max: 100)]), 16);
    expect(promedioSobre20([_ev('a', _ahora)]), isNull);
  });

  test('nota necesaria para aprobar', () {
    final n = notaNecesaria([
      _ev('parcial', _ahora, nota: 8, peso: 40),
      _ev('final', _ahora, peso: 60),
    ])!;
    expect(n.pesoRestante, 60);
    expect(n.acumulado, closeTo(3.2, 1e-9));
    expect(n.necesaria, closeTo((10.5 - 3.2) / 0.6, 1e-9));
    expect(n.frase(), contains('en el 60% que falta'));
  });

  test('nota necesaria: ya aprobado, imposible y sin datos', () {
    expect(
      notaNecesaria([
        _ev('a', _ahora, nota: 20, peso: 60),
        _ev('b', _ahora, peso: 40),
      ])!.yaAprobado,
      isTrue,
    );
    expect(
      notaNecesaria([
        _ev('a', _ahora, nota: 0, peso: 80),
        _ev('b', _ahora, peso: 20),
      ])!.imposible,
      isTrue,
    );
    // Sin pesos no adivina.
    expect(notaNecesaria([_ev('a', _ahora, nota: 12)]), isNull);
    // Todo calificado: no queda nada por calcular.
    expect(notaNecesaria([_ev('a', _ahora, nota: 12, peso: 100)]), isNull);
  });

  test('parsear nota', () {
    expect(parsearNota('15,5'), 15.5);
    expect(parsearNota(' 18 '), 18);
    expect(parsearNota('21'), isNull);
    expect(parsearNota('-1'), isNull);
    expect(parsearNota('abc'), isNull);
    expect(parsearNota('85', maxima: 100), 85);
  });
}
