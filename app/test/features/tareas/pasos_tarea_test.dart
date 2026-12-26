import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/tareas/domain/pasos_tarea.dart';

void main() {
  test('una mudanza trae su plantilla', () {
    final p = plantillaDePasos('Mudanza al nuevo depa');
    expect(p, isNotNull);
    expect(p, isNotEmpty);
  });

  test('la nota también cuenta para elegir plantilla', () {
    expect(
      plantillaDePasos('Lo del sábado', nota: 'organizar la fiesta'),
      isNotNull,
    );
  });

  test('sin plantilla no inventa pasos', () {
    expect(plantillaDePasos('Pagar la luz'), isNull);
    expect(plantillaDePasos('Llamar al dentista'), isNull);
  });

  test('agregar uno o varios pasos', () {
    expect(agregarALosPasos([], 'comprar cajas'), ['Comprar cajas']);
    expect(agregarALosPasos(['Uno'], 'dos; tres\ncuatro'), [
      'Uno',
      'Dos',
      'Tres',
      'Cuatro',
    ]);
    expect(agregarALosPasos(['Uno'], '   '), ['Uno']);
  });

  test('cambios escritos: quitar y cambiar', () {
    expect(agregarALosPasos(['A', 'B', 'C'], 'quita el segundo'), ['A', 'C']);
    expect(agregarALosPasos(['A', 'B'], 'cambia el 1 por llamar al banco'), [
      'Llamar al banco',
      'B',
    ]);
  });
}
