import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/ejercicio/domain/alternativas.dart';
import 'package:matix/features/ejercicio/domain/entreno_vivo.dart';
import 'package:matix/features/ejercicio/domain/plantillas.dart';
import 'package:matix/features/ejercicio/domain/progresiones.dart';
import 'package:matix/features/ejercicio/domain/rutina.dart';

void main() {
  test(
    'cada ejercicio de las plantillas tiene alternativas, salvo movilidad',
    () {
      for (final p in todasLasPlantillas) {
        for (final e in p.rutina.ejercicios) {
          final alts = alternativasDe(e);
          if (e.nombre.startsWith('Movilidad')) {
            expect(alts, isEmpty);
          } else {
            expect(alts, isNotEmpty, reason: e.nombre);
          }
        }
      }
    },
  );

  test('solo usa barra, paralelas, silla y piso, ordenado por dificultad', () {
    const e = EjercicioRutina(nombre: 'Fondos', progresion: 'fondo');
    final alts = alternativasDe(e);
    expect(alts.first.dificultad, Dificultad.masFacil);
    expect(alts.last.dificultad, Dificultad.masDuro);
    expect(alts.map((a) => a.nombre), contains('Fondo en silla'));
    for (final a in alts) {
      expect(equipoDeCasa, containsAll(a.equipo));
    }
  });

  test('no se ofrece a sí mismo y respeta acentos', () {
    final alts = alternativasDe(
      const EjercicioRutina(nombre: 'Flexión diamante'),
    );
    expect(alts.map((a) => a.nombre), isNot(contains('Flexión diamante')));
    expect(alts.map((a) => a.nombre), contains('Flexión con pies en la silla'));
  });

  test('los circuitos no se confunden con sus ejercicios', () {
    final alts = alternativasDe(
      const EjercicioRutina(
        nombre: 'Circuito: burpees + escaladores',
        tipo: TipoEjercicio.rondas,
      ),
    );
    expect(alts.every((a) => a.nombre.startsWith('Circuito')), isTrue);
  });

  test('cambiar conserva series y descanso, quita progresión y lastre', () {
    const e = EjercicioRutina(
      nombre: 'Dominada lastrada',
      series: 6,
      repsMin: 3,
      repsMax: 5,
      descansoSeg: 180,
      progresion: 'dominada',
      nivel: 3,
      lastre: true,
    );
    final a = alternativasDe(
      e,
    ).firstWhere((a) => a.nombre == 'Dominada arquero');
    final n = cambiarPor(e, a);
    expect(n.nombre, 'Dominada arquero');
    expect((n.series, n.repsMin, n.repsMax, n.descansoSeg), (6, 3, 5, 180));
    expect(n.progresion, isNull);
    expect(n.nivel, isNull);
    expect(n.lastre, isFalse);
    expect(n.porLado, isTrue);
    expect(n.nota, a.tecnica);
  });

  test('en vivo cambia solo el ejercicio en curso', () {
    var v = EntrenoVivo.empezar('Empuje', const [
      EjercicioRutina(nombre: 'Fondos', series: 2),
      EjercicioRutina(nombre: 'Plancha', tipo: TipoEjercicio.tiempo),
    ], DateTime.utc(2026, 12, 16, 7));
    v = v.registrar(DateTime.utc(2026, 12, 16, 7, 1), reps: 10);
    final alt = alternativasDe(v.actual!).first;
    v = v.cambiarActual(cambiarPor(v.actual!, alt));
    expect(v.actual!.nombre, alt.nombre);
    expect(v.serie, 2);
    expect(v.registros.single.ejercicio, 'Fondos');
    expect(v.siguiente!.nombre, 'Plancha');
  });

  test('las progresiones ya no piden banda ni banco', () {
    final nombres = progresiones.expand((p) => p.niveles).map((n) => n.nombre);
    expect(nombres.any((n) => n.contains('banda')), isFalse);
    expect(nombres.any((n) => n.contains('banco')), isFalse);
  });
}
