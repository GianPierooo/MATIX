import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/nutricion/domain/habito.dart';

void main() {
  // Lunes 14 dic 2026.
  final lunes = DateTime.utc(2026, 12, 14);
  DateTime menos(int n) => lunes.subtract(Duration(days: n));

  test('entre semana no aplica sábado ni domingo', () {
    expect(DiasHabito.entreSemana.aplica(lunes), isTrue);
    expect(DiasHabito.entreSemana.aplica(menos(1)), isFalse); // domingo
    expect(DiasHabito.finDeSemana.aplica(menos(2)), isTrue); // sábado
  });

  test('un toque suma y al pasarse vuelve a cero', () {
    expect(siguienteVeces(0, 3), 1);
    expect(siguienteVeces(2, 3), 3);
    expect(siguienteVeces(3, 3), 0);
    expect(siguienteVeces(0, 1), 1);
    expect(siguienteVeces(1, 1), 0);
  });

  test('racha entre semana salta el fin de semana', () {
    const h = HabitoNutri(
      id: 'g',
      nombre: 'Sin gaseosa',
      dias: DiasHabito.entreSemana,
    );
    // Viernes y jueves cumplidos; sábado y domingo no aplican.
    final checks = [
      CheckHabito(habitoId: 'g', fecha: menos(3)),
      CheckHabito(habitoId: 'g', fecha: menos(4)),
    ];
    expect(rachaHabito(h, checks, lunes), 2);
    // Si hoy (lunes) ya cumpliste, suma.
    expect(
      rachaHabito(h, [
        ...checks,
        CheckHabito(habitoId: 'g', fecha: lunes),
      ], lunes),
      3,
    );
  });

  test('racha con veces: solo cuenta el día completo', () {
    const h = HabitoNutri(id: 'c', nombre: '3 comidas caseras', vecesDia: 3);
    final checks = [
      CheckHabito(habitoId: 'c', fecha: menos(1), veces: 3),
      CheckHabito(habitoId: 'c', fecha: menos(2), veces: 2),
    ];
    expect(rachaHabito(h, checks, lunes), 1);
    expect(vecesDe(h, checks, menos(2)), 2);
  });

  test('fila del hábito', () {
    final f = filaHabito(
      nombre: '  Sin gaseosa ',
      vecesDia: 20,
      dias: DiasHabito.entreSemana,
    );
    expect(f['nombre'], 'Sin gaseosa');
    expect(f['veces_dia'], 10);
    expect(f['dias'], 'entre_semana');
  });
}
