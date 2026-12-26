import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/ejercicio/domain/plan_semanal.dart';
import 'package:matix/features/ejercicio/domain/planes_listos.dart';
import 'package:matix/features/ejercicio/domain/plantillas.dart';

void main() {
  test('todos los planes listos usan plantillas que existen', () {
    for (final p in planesListos) {
      for (final c in p.dias.values) {
        expect(plantillaDe(c), isNotNull, reason: '${p.clave}: $c');
      }
    }
  });

  test('el orden depende del nivel guardado', () {
    expect(planesParaNivel(2).first, planBloque2Completo);
    expect(planesParaNivel(3).first, planBloque2Completo);
    expect(planesParaNivel(1).first, planBase3);
    expect(planesParaNivel(null).first, planBase3);
    expect(planesParaNivel(2).length, 3);
  });

  test('cuándo se entrena, en corto', () {
    expect(planBase3.cuando, 'Lun, mié y vie · 7:00 am');
    expect(
      planBloque2Completo.cuando,
      'Lun, mar, mié, jue, vie y sáb · 7:00 am',
    );
  });

  test('los días fuera del plan quedan de descanso', () {
    final dias = planBase3.diasPlan((c) => 'id-$c');
    expect(dias.length, 7);
    final plan = PlanSemanal(dias);
    expect(plan.diasPorSemana, 3);
    expect(plan.delDia(1)!.rutinaId, 'id-empuje');
    expect(plan.delDia(2), isNull);
    expect(plan.delDia(1)!.hora, 7);
  });

  test('sin box, los días de box son descanso y lo demás queda igual', () {
    const plan = PlanSemanal([
      DiaPlan(dia: 1, rutinaId: 'r'),
      DiaPlan(dia: 2, tipo: TipoDia.box),
    ]);
    final sin = plan.sinBox();
    expect(sin.diasPorSemana, 1);
    expect(sin.delDia(1)!.rutinaId, 'r');
    expect(sin.dias[1].tipo, TipoDia.box);
    expect(plan.diasPorSemana, 2);
  });
}
