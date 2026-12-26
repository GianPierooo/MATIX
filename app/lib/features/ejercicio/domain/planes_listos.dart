/// Planes de calistenia listos para activar con un toque (sin armar la
/// semana a mano). Usan las plantillas que ya existen y se cambian después
/// en Plan semanal. Nada se activa solo: el usuario elige.
library;

import 'plan_semanal.dart';
import 'plantillas.dart';

class PlanListo {
  const PlanListo({
    required this.clave,
    required this.nombre,
    required this.detalle,
    required this.dias,
    this.hora = 7,
    this.minuto = 0,
  });

  final String clave;
  final String nombre;
  final String detalle;

  /// Día de la semana (1 = lunes ... 7 = domingo) → clave de plantilla.
  final Map<int, String> dias;
  final int hora;
  final int minuto;

  int get diasPorSemana => dias.length;

  /// "Lun, mié y vie · 7:00 am".
  String get cuando {
    final ds = (dias.keys.toList()..sort()).map((d) => _cortos[d - 1]).toList();
    final lista = ds.length == 1
        ? ds.first
        : '${ds.sublist(0, ds.length - 1).join(', ')} y ${ds.last}';
    final texto = '${lista[0].toUpperCase()}${lista.substring(1)}';
    return '$texto · ${formatoHora(hora, minuto)}';
  }

  /// Las plantillas en el orden de los días.
  List<Plantilla> get plantillas => [
    for (final d in dias.keys.toList()..sort()) plantillaDe(dias[d]!)!,
  ];

  /// Los 7 días del plan, con [rutinaDe] traduciendo la clave de plantilla
  /// al id de la rutina guardada. Los demás días quedan de descanso.
  List<DiaPlan> diasPlan(String? Function(String clavePlantilla) rutinaDe) => [
    for (var d = 1; d <= 7; d++)
      dias.containsKey(d)
          ? DiaPlan(
              dia: d,
              rutinaId: rutinaDe(dias[d]!),
              hora: hora,
              minuto: minuto,
            )
          : DiaPlan(dia: d, activo: false),
  ];
}

const _cortos = ['lun', 'mar', 'mié', 'jue', 'vie', 'sáb', 'dom'];

const planBloque2Completo = PlanListo(
  clave: 'b2_6',
  nombre: 'Bloque 2 completo',
  detalle: 'Tirón, empuje y pierna dos veces por semana. Domingo libre.',
  dias: {
    1: 'b2_tiron_fuerte',
    2: 'b2_empuje_fuerte',
    3: 'b2_pierna_core',
    4: 'b2_tiron_tecnico',
    5: 'b2_empuje_tecnico',
    6: 'b2_full_calidad',
  },
);

const planBloque2Corto = PlanListo(
  clave: 'b2_4',
  nombre: 'Bloque 2 en 4 días',
  detalle: 'Lo fuerte del Bloque 2 con más descanso entre días.',
  dias: {
    1: 'b2_tiron_fuerte',
    2: 'b2_empuje_fuerte',
    4: 'b2_pierna_core',
    5: 'b2_full_calidad',
  },
);

const planBase3 = PlanListo(
  clave: 'base_3',
  nombre: 'Base en 3 días',
  detalle: 'Empuje, tirón y piernas para retomar sin quemarte.',
  dias: {1: 'empuje', 3: 'tiron', 5: 'piernas'},
);

const planesListos = [planBloque2Completo, planBloque2Corto, planBase3];

/// Los planes en orden para el nivel guardado: en el Bloque 2 (o más) van
/// primero los del Bloque 2; si no, primero la base. El primero es el
/// recomendado.
List<PlanListo> planesParaNivel(int? bloque) => (bloque ?? 0) >= 2
    ? const [planBloque2Completo, planBloque2Corto, planBase3]
    : const [planBase3, planBloque2Corto, planBloque2Completo];
