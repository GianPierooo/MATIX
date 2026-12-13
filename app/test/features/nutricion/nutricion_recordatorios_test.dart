import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/nutricion/application/recordatorios_nutricion.dart';
import 'package:matix/features/nutricion/domain/perfil.dart';

void main() {
  test('apagados por defecto: los 8 avisos se cancelan', () {
    final plan = planRecordatoriosNutricion(const PerfilNutricion());
    expect(plan.length, 8);
    expect(plan.where((r) => r.activo), isEmpty);
  });

  test('solo comidas: 3 activos a las 8:30, 13:30 y 20:30', () {
    final plan = planRecordatoriosNutricion(
      const PerfilNutricion(recordatorioComidas: true),
    );
    final activos = plan.where((r) => r.activo).toList();
    expect(activos.map((r) => '${r.hora}:${r.minuto}'), [
      '8:30',
      '13:30',
      '20:30',
    ]);
  });

  test('ids estables y sin choques entre comida y agua', () {
    final plan = planRecordatoriosNutricion(const PerfilNutricion());
    expect(plan.map((r) => r.id).toSet().length, 8);
    expect(plan.first.id, idRecordatorioComida(0));
    expect(plan.last.id, idRecordatorioAgua(4));
  });
}
