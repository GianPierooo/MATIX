/// "¿Hoy toca entreno?": lo que usan Hoy, Nutrición (ajuste de kcal) y la
/// Agenda, más los avisos de Hoy y el resumen para Mis metas. Puro.
library;

import 'plan_semanal.dart';
import 'rutina.dart';
import 'sesion.dart';

enum TipoEntreno { calistenia, box }

class EntrenoDeHoy {
  const EntrenoDeHoy({
    this.toca = false,
    this.hecho = false,
    this.titulo,
    this.tipo,
    this.hora,
    this.minuto = 0,
    this.minutosEstimados = 0,
    this.rutinaId,
    this.sinPlan = false,
  });

  static const nada = EntrenoDeHoy();

  /// El plan dice que hoy se entrena.
  final bool toca;

  /// Ya registró una sesión hoy (día de Lima).
  final bool hecho;

  /// "Empuje", "Box"; o el título de lo que hizo.
  final String? titulo;
  final TipoEntreno? tipo;
  final int? hora;
  final int minuto;
  final int minutosEstimados;
  final String? rutinaId;

  /// El plan semanal no tiene ningún día de entreno: no es "descanso",
  /// falta elegir el plan (igual que dice Cuerpo > Entreno).
  final bool sinPlan;

  /// Día con entreno (planificado o hecho): para el ajuste de Nutrición.
  bool get entrena => toca || hecho;

  /// Pendiente: toca y aún no lo hizo.
  bool get pendiente => toca && !hecho;

  String? get horaTexto => hora == null ? null : formatoHora(hora!, minuto);

  /// Texto corto para cajitas: "Hecho", "Hoy toca Empuje · 7:00 am",
  /// "Descanso", "Elige tu plan".
  String get textoCorto {
    if (hecho) return titulo == null ? 'Hecho' : 'Hecho: $titulo';
    if (toca) {
      final h = horaTexto == null ? '' : ' · $horaTexto';
      return 'Hoy toca ${titulo ?? 'entreno'}$h';
    }
    return sinPlan ? 'Elige tu plan' : 'Descanso';
  }
}

/// Arma el entreno de hoy con el plan, las rutinas y las sesiones de hoy.
EntrenoDeHoy entrenoDeHoy({
  required PlanSemanal plan,
  required List<Rutina> rutinas,
  required List<Sesion> sesionesDeHoy,
  required DateTime ahoraLima,
}) {
  final p = plan.queToca(ahoraLima);
  Rutina? rutina;
  if (p != null && p.tipo == TipoDia.rutina) {
    for (final r in rutinas) {
      if (r.id == p.rutinaId) rutina = r;
    }
  }
  final hecho = sesionesDeHoy.isNotEmpty;
  final tipoPlan = p == null
      ? null
      : (p.tipo == TipoDia.box ? TipoEntreno.box : TipoEntreno.calistenia);
  final tituloPlan = p == null
      ? null
      : (p.tipo == TipoDia.box ? 'Box' : (rutina?.nombre ?? 'Entreno'));
  final hechoTitulo = hecho ? sesionesDeHoy.first.titulo : null;
  return EntrenoDeHoy(
    toca: p != null,
    hecho: hecho,
    titulo: hechoTitulo ?? tituloPlan,
    tipo: hecho
        ? (sesionesDeHoy.first.tipo == TipoSesion.box
              ? TipoEntreno.box
              : TipoEntreno.calistenia)
        : tipoPlan,
    hora: p?.hora,
    minuto: p?.minuto ?? 0,
    minutosEstimados: hecho
        ? (sesionesDeHoy.first.duracionMin ?? 0)
        : (p?.tipo == TipoDia.box ? 30 : (rutina?.minutosEstimados ?? 45)),
    rutinaId: rutina?.id,
    sinPlan: plan.vacioDeEntrenos,
  );
}

/// Un aviso de Ejercicio para "Lo importante hoy". Mismos campos que
/// `AvisoHoy` de Hoy (REDISEÑO); el provider lo traduce.
class AvisoEjercicio {
  const AvisoEjercicio({
    required this.id,
    required this.prioridad,
    required this.titulo,
    required this.detalle,
    required this.accion,
    this.ruta = 'ejercicio',
    this.descartable = true,
  });

  final String id;

  /// Más alto, más arriba (0-100).
  final int prioridad;
  final String titulo;
  final String detalle;
  final String accion;
  final String ruta;
  final bool descartable;
}

/// "Hoy toca entreno": aparece si toca y no lo hizo. Sube de prioridad
/// cuando ya pasó la hora del plan.
List<AvisoEjercicio> avisosEjercicio(EntrenoDeHoy hoy, DateTime ahoraLima) {
  if (!hoy.pendiente) return const [];
  final pasoLaHora =
      hoy.hora != null &&
      (ahoraLima.hour * 60 + ahoraLima.minute) >= hoy.hora! * 60 + hoy.minuto;
  // De noche ya no insiste.
  if (ahoraLima.hour >= 22) return const [];
  final titulo = 'Hoy toca ${hoy.titulo ?? 'entreno'}';
  final detalle = pasoLaHora
      ? 'Era a las ${hoy.horaTexto}. Aún estás a tiempo, unos '
            '${hoy.minutosEstimados} min.'
      : hoy.horaTexto == null
      ? 'Unos ${hoy.minutosEstimados} min.'
      : 'A las ${hoy.horaTexto}, unos ${hoy.minutosEstimados} min.';
  return [
    AvisoEjercicio(
      id: 'ejercicio:hoy:${ahoraLima.year}-${ahoraLima.month}-${ahoraLima.day}',
      prioridad: pasoLaHora ? 55 : 40,
      titulo: titulo,
      detalle: detalle,
      accion: 'Empezar',
    ),
  ];
}
