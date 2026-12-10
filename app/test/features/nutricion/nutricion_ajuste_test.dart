import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/nutricion/domain/ajuste.dart';
import 'package:matix/features/nutricion/domain/perfil.dart';
import 'package:matix/features/nutricion/domain/registro.dart';

final hoy = DateTime.utc(2026, 12, 28);

/// Pesos cada 2 días durante [dias], subiendo [porSemana] kg por semana.
List<RegistroPeso> serie(
  double porSemana, {
  int dias = 21,
  double desde = 70,
}) => [
  for (var d = dias; d >= 0; d -= 2)
    RegistroPeso(
      fecha: hoy.subtract(Duration(days: d)),
      kg: desde + (dias - d) * porSemana / 7,
    ),
];

const ganar = PerfilNutricion(ajusteKcal: 300, ritmoKgSemana: 0.25);

void main() {
  test('vas al ritmo: no propone nada', () {
    expect(proponerAjuste(pesos: serie(0.25), perfil: ganar, hoy: hoy), isNull);
  });

  test('subes poco: propone +100, y +150 si casi no subes', () {
    final a = proponerAjuste(pesos: serie(0.12), perfil: ganar, hoy: hoy)!;
    expect(a.kcal, 100);
    expect(a.texto, startsWith('Vas más lento de lo previsto'));
    expect(a.texto, contains('subir tu meta 100 kcal'));
    expect(proponerAjuste(pesos: serie(0), perfil: ganar, hoy: hoy)!.kcal, 150);
  });

  test('subes muy rápido: propone −100', () {
    final a = proponerAjuste(pesos: serie(0.6), perfil: ganar, hoy: hoy)!;
    expect(a.kcal, -100);
  });

  test('bajar: el ritmo va con signo', () {
    const bajar = PerfilNutricion(
      objetivo: Objetivo.bajar,
      ajusteKcal: -400,
      ritmoKgSemana: 0.5,
    );
    // Baja solo 0,2 por semana: le falta bajar más → −100.
    expect(
      proponerAjuste(pesos: serie(-0.2), perfil: bajar, hoy: hoy)!.kcal,
      -100,
    );
    // Baja 0,8 por semana: demasiado → +150.
    expect(
      proponerAjuste(pesos: serie(-0.8), perfil: bajar, hoy: hoy)!.kcal,
      150,
    );
  });

  test('sin datos suficientes no propone', () {
    // Menos de 2 semanas.
    expect(
      proponerAjuste(pesos: serie(0, dias: 10), perfil: ganar, hoy: hoy),
      isNull,
    );
    // Pocos pesos.
    expect(
      proponerAjuste(pesos: serie(0).take(3).toList(), perfil: ganar, hoy: hoy),
      isNull,
    );
    // El último peso es de hace más de una semana.
    expect(
      proponerAjuste(
        pesos: serie(0),
        perfil: ganar,
        hoy: hoy.add(const Duration(days: 10)),
      ),
      isNull,
    );
  });

  test('revisado hace menos de 7 días no vuelve a proponer', () {
    final revisado = ganar.copyWith(
      ajusteRevisadoEn: hoy.subtract(const Duration(days: 3)),
    );
    expect(proponerAjuste(pesos: serie(0), perfil: revisado, hoy: hoy), isNull);
    final viejo = ganar.copyWith(
      ajusteRevisadoEn: hoy.subtract(const Duration(days: 7)),
    );
    expect(proponerAjuste(pesos: serie(0), perfil: viejo, hoy: hoy), isNotNull);
  });

  test('aplicar: mueve el ajuste o la meta a mano, y marca la fecha', () {
    final a = proponerAjuste(pesos: serie(0), perfil: ganar, hoy: hoy)!;
    final p = aplicarAjuste(ganar, a, hoy);
    expect(p.ajusteKcal, 450);
    expect(p.ajusteRevisadoEn, hoy);
    const manual = PerfilNutricion(metaKcalManual: 2800);
    final m = aplicarAjuste(manual, a, hoy);
    expect(m.metaKcalManual, 2950);
    expect(m.ajusteKcal, 300);
  });

  test('perfil: los campos de N4 van y vuelven por JSON', () {
    final p = PerfilNutricion.fromJson({
      'ritmo_kg_semana': 0.4,
      'ajuste_revisado_en': '2026-12-21',
      'recordatorio_comidas': true,
      'recordatorio_agua': false,
    });
    expect(p.ritmoKgSemana, 0.4);
    expect(p.ajusteRevisadoEn, DateTime.utc(2026, 12, 21));
    expect(p.recordatorioComidas, isTrue);
    final fila = p.toFila();
    expect(fila['ajuste_revisado_en'], '2026-12-21');
    expect(fila['recordatorio_comidas'], isTrue);
    expect(fila['ritmo_kg_semana'], 0.4);
    expect(const PerfilNutricion().ritmoObjetivo, 0.25);
    expect(const PerfilNutricion(objetivo: Objetivo.mantener).ritmoObjetivo, 0);
  });
}
