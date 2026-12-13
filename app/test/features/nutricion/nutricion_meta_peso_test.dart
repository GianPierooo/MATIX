import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/nutricion/domain/meta_peso.dart';
import 'package:matix/features/nutricion/domain/perfil.dart';
import 'package:matix/features/nutricion/domain/registro.dart';

void main() {
  final hoy = DateTime.utc(2026, 12, 14);

  test('bajar con fecha razonable: ritmo pedido, kcal bajo mantenimiento', () {
    // 80 → 76 kg en 10 semanas = 0,4 kg/sem (máx. 0,8).
    final p = planMetaPeso(
      pesoActual: 80,
      pesoMeta: 76,
      fechaMeta: hoy.add(const Duration(days: 70)),
      hoy: hoy,
      mantenimiento: 2600,
      sexo: 'hombre',
    );
    expect(p.objetivo, Objetivo.bajar);
    expect(p.ritmoKgSemana, 0.4);
    expect(p.ajusteKcal, -440);
    expect(p.proteinaGKg, 2.0);
    expect(p.frenado, isFalse);
    expect(p.texto, contains('Es un ritmo sano'));
  });

  test('fecha demasiado cercana: frena al 1 % y corre la fecha', () {
    final p = planMetaPeso(
      pesoActual: 70,
      pesoMeta: 60,
      fechaMeta: hoy.add(const Duration(days: 28)),
      hoy: hoy,
    );
    expect(p.frenado, isTrue);
    expect(p.ritmoKgSemana, 0.7);
    expect(p.llegada!.isAfter(hoy.add(const Duration(days: 28))), isTrue);
    expect(p.texto, contains('demasiado rápido'));
  });

  test('el piso de kcal frena el ritmo', () {
    // Mantenimiento 1700, mujer: piso 1200, así que máx. 500 kcal de déficit.
    final p = planMetaPeso(
      pesoActual: 90,
      pesoMeta: 70,
      fechaMeta: hoy.add(const Duration(days: 60)),
      hoy: hoy,
      mantenimiento: 1700,
      sexo: 'mujer',
    );
    expect(p.ajusteKcal, -500);
    expect(p.ritmoKgSemana, lessThanOrEqualTo(0.45));
    expect(p.frenado, isTrue);
  });

  test('subir sin fecha: 0,25 kg/sem y +280 kcal', () {
    final p = planMetaPeso(pesoActual: 60, pesoMeta: 65, hoy: hoy);
    expect(p.objetivo, Objetivo.ganar);
    expect(p.ritmoKgSemana, 0.25);
    expect(p.ajusteKcal, 280);
    expect(p.texto, startsWith('Sin fecha'));
    expect(p.texto, contains('entrena fuerza'));
  });

  test('ya en la meta: mantener', () {
    final p = planMetaPeso(pesoActual: 70.2, pesoMeta: 70, hoy: hoy);
    expect(p.objetivo, Objetivo.mantener);
    expect(p.ajusteKcal, 0);
    expect(p.llegada, isNull);
  });

  test('textos sin extremos ni markdown', () {
    final p = planMetaPeso(pesoActual: 80, pesoMeta: 75, hoy: hoy);
    expect(p.texto, isNot(contains('*')));
    expect(p.texto, isNot(contains('vos')));
  });

  group('llegada al ritmo actual', () {
    test('va hacia la meta', () {
      final f = llegadaAlRitmoActual(
        pesoActual: 80,
        pesoMeta: 78,
        ritmoKgSemana: -0.5,
        hoy: hoy,
      );
      expect(f, soloDia(hoy).add(const Duration(days: 28)));
    });
    test('va al revés o casi quieto: null', () {
      expect(
        llegadaAlRitmoActual(
          pesoActual: 80,
          pesoMeta: 78,
          ritmoKgSemana: 0.3,
          hoy: hoy,
        ),
        isNull,
      );
      expect(
        llegadaAlRitmoActual(
          pesoActual: 80,
          pesoMeta: 78,
          ritmoKgSemana: 0.01,
          hoy: hoy,
        ),
        isNull,
      );
    });
  });

  test('perfil guarda y lee peso meta, fecha y verduras', () {
    final p = PerfilNutricion.fromJson({
      'peso_meta_kg': 72.5,
      'fecha_meta': '2027-03-01',
      'meta_verduras': 3,
    });
    expect(p.pesoMetaKg, 72.5);
    expect(p.fechaMeta, DateTime.utc(2027, 3, 1));
    final f = p.toFila();
    expect(f['fecha_meta'], '2027-03-01');
    expect(f['meta_verduras'], 3);
  });
}
