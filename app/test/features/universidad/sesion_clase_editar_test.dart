// Editar una clase del horario (antes solo se podía borrar y volver a crear).

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/cursos/data/cursos_repository.dart';
import 'package:matix/features/cursos/domain/sesion_clase.dart';
import 'package:matix/features/universidad/presentation/sesion_clase_dialog.dart';
import 'package:matix/features/universidad/providers/universidad_providers.dart';

class _FakeCursos implements CursosRepository {
  final ediciones = <Map<String, dynamic>>[];
  int creadas = 0;

  @override
  Future<SesionClase> editarSesion(
    String id, {
    required int diaSemana,
    required String horaInicio,
    required String horaFin,
    String? ubicacion,
  }) async {
    ediciones.add({
      'id': id,
      ...CursosRepository.cambiosSesion(
        diaSemana: diaSemana,
        horaInicio: horaInicio,
        horaFin: horaFin,
        ubicacion: ubicacion,
      ),
    });
    return _sesion;
  }

  @override
  Future<SesionClase> crearSesion({
    required String cursoId,
    required int diaSemana,
    required String horaInicio,
    required String horaFin,
    String? ubicacion,
  }) async {
    creadas++;
    return _sesion;
  }

  @override
  Future<List<SesionClase>> listarSesiones() async => [_sesion];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _sesion = SesionClase(
  id: 's1',
  cursoId: 'c1',
  diaSemana: 2, // miércoles
  horaInicio: '08:00:00',
  horaFin: '10:00:00',
  ubicacion: 'Aula 204',
);

void main() {
  test('cambiosSesion: ubicación vacía la borra', () {
    expect(
      CursosRepository.cambiosSesion(
        diaSemana: 1,
        horaInicio: '08:00:00',
        horaFin: '10:00:00',
        ubicacion: '  ',
      ),
      {
        'dia_semana': 1,
        'hora_inicio': '08:00:00',
        'hora_fin': '10:00:00',
        'ubicacion': null,
      },
    );
  });

  testWidgets('el diálogo precarga la clase y guarda con editarSesion',
      (tester) async {
    final repo = _FakeCursos();
    await tester.pumpWidget(ProviderScope(
      overrides: [cursosRepoProvider.overrideWithValue(repo)],
      child: const MaterialApp(
        home: Scaffold(
          body: SesionClaseDialog(cursoId: 'c1', sesion: _sesion),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Editar sesión'), findsOneWidget);
    expect(find.text('Aula 204'), findsOneWidget);

    // Cambia al viernes y borra el aula.
    await tester.tap(find.text('Vie'));
    await tester.enterText(find.byType(TextField), '');
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();

    expect(repo.creadas, 0);
    expect(repo.ediciones.single, {
      'id': 's1',
      'dia_semana': 4,
      'hora_inicio': '08:00:00',
      'hora_fin': '10:00:00',
      'ubicacion': null,
    });
  });
}
