import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:matix/features/cursos/domain/curso.dart';
import 'package:matix/features/cursos/domain/sesion_clase.dart';
import 'package:matix/features/evaluaciones/domain/evaluacion.dart';
import 'package:matix/features/universidad/presentation/horario_semanal_screen.dart';
import 'package:matix/features/universidad/presentation/universidad_screen.dart';
import 'package:matix/features/universidad/providers/universidad_providers.dart';

final _ahora = DateTime.now();

Evaluacion _ev(String titulo, DateTime fecha, {double? nota, double? peso}) =>
    Evaluacion(
      id: titulo,
      cursoId: 'c1',
      titulo: titulo,
      tipo: TipoEvaluacion.examen,
      fecha: fecha,
      peso: peso,
      notaObtenida: nota,
      creadaEn: _ahora,
      actualizadaEn: _ahora,
    );

SesionClase _ses(String id, int dia, String ini, String fin) => SesionClase(
  id: id,
  cursoId: 'c1',
  diaSemana: dia,
  horaInicio: ini,
  horaFin: fin,
);

void main() {
  setUpAll(() => initializeDateFormatting('es'));

  test('horarioPorDia agrupa, ordena y salta días sin clase', () {
    final r = horarioPorDia([
      _ses('a', 2, '10:00:00', '12:00:00'),
      _ses('b', 0, '14:00:00', '16:00:00'),
      _ses('c', 0, '08:00:00', '10:00:00'),
    ]);
    expect(r.map((e) => e.$1), [0, 2]);
    expect(r.first.$2.map((s) => s.id), ['c', 'b']);
  });

  testWidgets('panel diario: hoy, se viene, por calificar y cursos', (
    tester,
  ) async {
    final hoy = _ahora.weekday - 1;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          cursosListProvider.overrideWith(
            (ref) async => [
              Curso(
                id: 'c1',
                nombre: 'Cálculo',
                creadoEn: _ahora,
                actualizadoEn: _ahora,
              ),
            ],
          ),
          sesionesClaseProvider.overrideWith(
            (ref) async => [_ses('s', hoy, '00:00:00', '00:01:00')],
          ),
          evaluacionesListProvider.overrideWith(
            (ref) async => [
              _ev('Parcial', _ahora.add(const Duration(days: 1))),
              _ev('Práctica 1', _ahora.subtract(const Duration(days: 3))),
              _ev('Tarea', _ahora.subtract(const Duration(days: 10)), nota: 16),
            ],
          ),
        ],
        child: const MaterialApp(home: UniversidadScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('HOY'), findsOneWidget);
    expect(find.text('Cálculo'), findsWidgets);
    expect(find.text('Mañana'), findsOneWidget);
    expect(find.text('Parcial'), findsOneWidget);
    expect(find.text('¿CÓMO TE FUE? PON LA NOTA'), findsOneWidget);
    expect(find.text('Práctica 1'), findsOneWidget);
    expect(find.textContaining('Promedio 16.0'), findsOneWidget);
  });
}
