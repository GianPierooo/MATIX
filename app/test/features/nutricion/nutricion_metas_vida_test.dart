import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/metas/domain/resumen_meta.dart';
import 'package:matix/features/nutricion/application/metas_nutricion_vida.dart';
import 'package:matix/features/nutricion/domain/alimento.dart';
import 'package:matix/features/nutricion/domain/habito.dart';
import 'package:matix/features/nutricion/domain/perfil.dart';
import 'package:matix/features/nutricion/domain/registro.dart';
import 'package:matix/features/nutricion/domain/resumen_dia.dart';

void main() {
  final hoy = DateTime.utc(2026, 12, 14); // lunes
  List<RegistroPeso> bajando(double desde, double porSemana, int semanas) => [
    for (var i = 0; i <= semanas * 7; i++)
      RegistroPeso(
        fecha: hoy.subtract(Duration(days: semanas * 7 - i)),
        kg: desde - porSemana * i / 7,
      ),
  ];

  group('meta de peso', () {
    test('sin peso meta: no aparece', () {
      expect(
        resumenMetaPeso(
          perfil: const PerfilNutricion(),
          pesos: bajando(80, 0.5, 4),
          hoy: hoy,
        ),
        isNull,
      );
    });

    test('a buen ritmo y con fecha holgada: al día', () {
      final m = resumenMetaPeso(
        perfil: PerfilNutricion(
          pesoMetaKg: 74,
          fechaMeta: hoy.add(const Duration(days: 120)),
        ),
        pesos: bajando(80, 0.5, 4),
        hoy: hoy,
      )!;
      expect(m.area, AreaMeta.nutricion);
      expect(m.estado, EstadoAvanceMeta.enCamino);
      expect(m.progreso, greaterThan(0));
      expect(m.detalle, contains('A tu ritmo llegas'));
      expect(m.siguientePaso, isNull); // ya se pesó hoy
    });

    test('fecha muy cerca para el ritmo: en riesgo', () {
      final m = resumenMetaPeso(
        perfil: PerfilNutricion(
          pesoMetaKg: 70,
          fechaMeta: hoy.add(const Duration(days: 21)),
        ),
        pesos: bajando(80, 0.5, 4),
        hoy: hoy,
      )!;
      expect(m.estado, EstadoAvanceMeta.enRiesgo);
    });

    test('llegaste: cumplida', () {
      final m = resumenMetaPeso(
        perfil: const PerfilNutricion(pesoMetaKg: 78),
        pesos: bajando(80, 0.5, 4),
        hoy: hoy,
      )!;
      expect(m.estado, EstadoAvanceMeta.cumplida);
      expect(m.progreso, 1);
    });
  });

  test('metas de hoy: progreso y siguiente paso', () {
    const metas = MetasNutricion(
      kcal: 2000,
      proteina: 100,
      carbos: 250,
      grasa: 60,
      aguaMl: 2000,
    );
    final dia = ResumenDia(
      dia: hoy,
      registros: [
        RegistroComida(
          id: 'r',
          comidoEn: hoy,
          comida: Comida.almuerzo,
          nombre: 'x',
          macros: const Macros(kcal: 1000, proteina: 40),
        ),
      ],
      agua: const [],
    );
    final m = resumenMetasDelDia(
      dia: dia,
      metas: metas,
      catalogo: const {},
      metaVerduras: null,
      ahoraLimaPared: DateTime(2026, 12, 14, 13),
      racha: 3,
    );
    expect(m.estado, EstadoAvanceMeta.enCamino);
    expect(m.progreso, closeTo((0.5 + 0.4 + 0) / 3, 0.001));
    expect(m.siguientePaso, 'Te faltan 60 g de proteína.');
    expect(m.detalle, contains('3 días seguidos'));
  });

  test('hábito: hoy 1 de 3, y no toca el fin de semana', () {
    const h = HabitoNutri(id: 'c', nombre: '3 comidas caseras', vecesDia: 3);
    final m = resumenHabito(
      h: h,
      checks: [CheckHabito(habitoId: 'c', fecha: hoy)],
      hoy: hoy,
      ahoraLimaPared: DateTime(2026, 12, 14, 13),
    );
    expect(m.id, 'habito:c');
    expect(m.detalle, 'Hoy 1 de 3.');
    expect(m.estado, EstadoAvanceMeta.enCamino);
    const g = HabitoNutri(
      id: 'g',
      nombre: 'Sin gaseosa',
      dias: DiasHabito.entreSemana,
    );
    final domingo = hoy.subtract(const Duration(days: 1));
    expect(
      resumenHabito(
        h: g,
        checks: const [],
        hoy: domingo,
        ahoraLimaPared: DateTime(2026, 12, 13, 13),
      ).estado,
      EstadoAvanceMeta.sinRitmo,
    );
  });
}
