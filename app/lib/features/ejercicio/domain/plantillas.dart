/// Plantillas de rutinas de calistenia en casa. Se copian a
/// `ejercicio_rutinas` cuando el usuario las elige; después son suyas y las
/// puede editar. Dos familias:
/// - Básicas (empuje, tirón, piernas, core, cuerpo completo): usan el nivel
///   actual de cada progresión, así sirven a cualquier nivel.
/// - Bloque 2 · Fuerza máxima: la semana de 6 días de la biblioteca de
///   calistenia de Gian (de donde viene). Variantes fijas.
library;

import 'rutina.dart';

class Plantilla {
  const Plantilla(this.clave, this.rutina, {this.descripcion = ''});
  final String clave;
  final Rutina rutina;
  final String descripcion;

  /// La rutina lista para guardar (con la clave de la plantilla).
  Rutina paraGuardar({int orden = 0}) => Rutina(
    nombre: rutina.nombre,
    enfoque: rutina.enfoque,
    ejercicios: rutina.ejercicios,
    plantilla: clave,
    orden: orden,
  );
}

const _t = TipoEjercicio.tiempo;

const plantillasBasicas = <Plantilla>[
  Plantilla(
    'empuje',
    Rutina(
      nombre: 'Empuje',
      enfoque: Enfoque.empuje,
      ejercicios: [
        EjercicioRutina(
          nombre: 'Flexiones',
          series: 4,
          repsMin: 8,
          repsMax: 15,
          descansoSeg: 90,
          progresion: 'flexion',
        ),
        EjercicioRutina(
          nombre: 'Fondos',
          series: 3,
          repsMin: 6,
          repsMax: 12,
          descansoSeg: 120,
          progresion: 'fondo',
        ),
        EjercicioRutina(
          nombre: 'Pike push-up',
          series: 3,
          repsMin: 6,
          repsMax: 12,
          descansoSeg: 90,
          progresion: 'vertical',
        ),
        EjercicioRutina(
          nombre: 'Plancha',
          tipo: _t,
          series: 3,
          segundos: 45,
          descansoSeg: 60,
          progresion: 'plancha',
        ),
      ],
    ),
    descripcion: 'Pecho, hombros y tríceps.',
  ),
  Plantilla(
    'tiron',
    Rutina(
      nombre: 'Tirón',
      enfoque: Enfoque.tiron,
      ejercicios: [
        EjercicioRutina(
          nombre: 'Dominadas',
          series: 4,
          repsMin: 5,
          repsMax: 10,
          descansoSeg: 120,
          progresion: 'dominada',
        ),
        EjercicioRutina(
          nombre: 'Remo australiano',
          series: 3,
          repsMin: 10,
          repsMax: 15,
          descansoSeg: 90,
        ),
        EjercicioRutina(
          nombre: 'Scapular pull-ups',
          series: 3,
          repsMin: 10,
          repsMax: 12,
          descansoSeg: 60,
        ),
        EjercicioRutina(
          nombre: 'Dead hang activo',
          tipo: _t,
          series: 3,
          segundos: 30,
          descansoSeg: 60,
        ),
      ],
    ),
    descripcion: 'Espalda y bíceps.',
  ),
  Plantilla(
    'piernas',
    Rutina(
      nombre: 'Piernas',
      enfoque: Enfoque.piernas,
      ejercicios: [
        EjercicioRutina(
          nombre: 'Sentadillas',
          series: 4,
          repsMin: 8,
          repsMax: 20,
          descansoSeg: 90,
          progresion: 'sentadilla',
        ),
        EjercicioRutina(
          nombre: 'Zancadas',
          series: 3,
          repsMin: 10,
          repsMax: 12,
          descansoSeg: 75,
          porLado: true,
        ),
        EjercicioRutina(
          nombre: 'Puente de glúteo a una pierna',
          series: 3,
          repsMin: 10,
          repsMax: 15,
          descansoSeg: 60,
          porLado: true,
        ),
        EjercicioRutina(
          nombre: 'Gemelos',
          series: 4,
          repsMin: 15,
          repsMax: 20,
          descansoSeg: 45,
        ),
      ],
    ),
    descripcion: 'Cuádriceps, glúteos y gemelos.',
  ),
  Plantilla(
    'core',
    Rutina(
      nombre: 'Core',
      enfoque: Enfoque.core,
      ejercicios: [
        EjercicioRutina(
          nombre: 'Elevación de piernas',
          series: 4,
          repsMin: 8,
          repsMax: 12,
          descansoSeg: 75,
          progresion: 'piernascolgado',
        ),
        EjercicioRutina(
          nombre: 'L-sit',
          tipo: _t,
          series: 4,
          segundos: 15,
          descansoSeg: 75,
          progresion: 'lsit',
        ),
        EjercicioRutina(
          nombre: 'Plancha',
          tipo: _t,
          series: 3,
          segundos: 45,
          descansoSeg: 60,
          progresion: 'plancha',
        ),
        EjercicioRutina(
          nombre: 'Plancha lateral',
          tipo: _t,
          series: 3,
          segundos: 30,
          descansoSeg: 45,
          porLado: true,
        ),
      ],
    ),
    descripcion: 'Abdomen fuerte y estable.',
  ),
  Plantilla(
    'completo',
    Rutina(
      nombre: 'Cuerpo completo',
      enfoque: Enfoque.completo,
      ejercicios: [
        EjercicioRutina(
          nombre: 'Dominadas',
          series: 3,
          repsMin: 5,
          repsMax: 10,
          descansoSeg: 120,
          progresion: 'dominada',
        ),
        EjercicioRutina(
          nombre: 'Flexiones',
          series: 3,
          repsMin: 8,
          repsMax: 15,
          descansoSeg: 90,
          progresion: 'flexion',
        ),
        EjercicioRutina(
          nombre: 'Sentadillas',
          series: 3,
          repsMin: 8,
          repsMax: 20,
          descansoSeg: 90,
          progresion: 'sentadilla',
        ),
        EjercicioRutina(
          nombre: 'Fondos',
          series: 3,
          repsMin: 6,
          repsMax: 12,
          descansoSeg: 90,
          progresion: 'fondo',
        ),
        EjercicioRutina(
          nombre: 'Circuito: burpees + escaladores',
          tipo: TipoEjercicio.rondas,
          series: 3,
          repsMin: 1,
          repsMax: 1,
          descansoSeg: 60,
        ),
      ],
    ),
    descripcion: 'Todo en una sesión, para días con poco tiempo.',
  ),
];

/// La semana del Bloque 2 (Fuerza máxima) de la biblioteca de calistenia.
const plantillasBloque2 = <Plantilla>[
  Plantilla(
    'b2_tiron_fuerte',
    Rutina(
      nombre: 'Tirón fuerte',
      enfoque: Enfoque.tiron,
      ejercicios: [
        EjercicioRutina(
          nombre: 'Dominada lastrada',
          series: 6,
          repsMin: 3,
          repsMax: 5,
          descansoSeg: 180,
          progresion: 'dominada',
          nivel: 3,
          lastre: true,
        ),
        EjercicioRutina(
          nombre: 'Dominada arquero',
          series: 4,
          repsMin: 4,
          repsMax: 6,
          descansoSeg: 120,
          progresion: 'dominada',
          nivel: 4,
          porLado: true,
        ),
        EjercicioRutina(
          nombre: 'Remo australiano explosivo',
          series: 4,
          repsMin: 8,
          repsMax: 10,
          descansoSeg: 90,
        ),
        EjercicioRutina(
          nombre: 'Toes to bar',
          series: 4,
          repsMin: 8,
          repsMax: 12,
          descansoSeg: 90,
          progresion: 'piernascolgado',
          nivel: 2,
        ),
        EjercicioRutina(
          nombre: 'Dead hang activo',
          tipo: _t,
          series: 3,
          segundos: 35,
          descansoSeg: 60,
        ),
      ],
    ),
    descripcion: 'Bloque 2 · Día 1.',
  ),
  Plantilla(
    'b2_empuje_fuerte',
    Rutina(
      nombre: 'Empuje fuerte',
      enfoque: Enfoque.empuje,
      ejercicios: [
        EjercicioRutina(
          nombre: 'Fondo lastrado',
          series: 6,
          repsMin: 4,
          repsMax: 6,
          descansoSeg: 180,
          progresion: 'fondo',
          nivel: 3,
          lastre: true,
        ),
        EjercicioRutina(
          nombre: 'Pseudo planche push-up',
          series: 5,
          repsMin: 6,
          repsMax: 8,
          descansoSeg: 120,
          progresion: 'flexion',
          nivel: 5,
        ),
        EjercicioRutina(
          nombre: 'Pike push-up elevada',
          series: 4,
          repsMin: 6,
          repsMax: 10,
          descansoSeg: 120,
          progresion: 'vertical',
          nivel: 1,
        ),
        EjercicioRutina(
          nombre: 'L-sit',
          tipo: _t,
          series: 5,
          segundos: 25,
          descansoSeg: 75,
          progresion: 'lsit',
          nivel: 2,
        ),
        EjercicioRutina(
          nombre: 'Flexión lenta controlada',
          series: 3,
          repsMin: 8,
          repsMax: 10,
          descansoSeg: 90,
        ),
      ],
    ),
    descripcion: 'Bloque 2 · Día 2.',
  ),
  Plantilla(
    'b2_pierna_core',
    Rutina(
      nombre: 'Pierna y core',
      enfoque: Enfoque.piernas,
      ejercicios: [
        EjercicioRutina(
          nombre: 'Pistol squat',
          series: 5,
          repsMin: 4,
          repsMax: 6,
          descansoSeg: 120,
          progresion: 'sentadilla',
          nivel: 3,
          porLado: true,
        ),
        EjercicioRutina(
          nombre: 'Sentadilla búlgara',
          series: 4,
          repsMin: 8,
          repsMax: 10,
          descansoSeg: 90,
          porLado: true,
        ),
        EjercicioRutina(
          nombre: 'Nordic curl asistido',
          series: 4,
          repsMin: 5,
          repsMax: 8,
          descansoSeg: 120,
        ),
        EjercicioRutina(
          nombre: 'Gemelos',
          series: 4,
          repsMin: 15,
          repsMax: 20,
          descansoSeg: 45,
        ),
        EjercicioRutina(
          nombre: 'Dragon flag',
          series: 4,
          repsMin: 4,
          repsMax: 8,
          descansoSeg: 90,
          progresion: 'dragonflag',
        ),
        EjercicioRutina(
          nombre: 'Plancha lateral dura',
          tipo: _t,
          series: 3,
          segundos: 40,
          descansoSeg: 45,
          porLado: true,
        ),
      ],
    ),
    descripcion: 'Bloque 2 · Día 3.',
  ),
  Plantilla(
    'b2_tiron_tecnico',
    Rutina(
      nombre: 'Tirón técnico',
      enfoque: Enfoque.tiron,
      ejercicios: [
        EjercicioRutina(
          nombre: 'Chin-ups estrictas',
          series: 5,
          repsMin: 6,
          repsMax: 8,
          descansoSeg: 120,
        ),
        EjercicioRutina(
          nombre: 'Dominada con tempo 3-1-1',
          series: 4,
          repsMin: 4,
          repsMax: 6,
          descansoSeg: 120,
        ),
        EjercicioRutina(
          nombre: 'Remo australiano amplio',
          series: 4,
          repsMin: 10,
          repsMax: 15,
          descansoSeg: 75,
        ),
        EjercicioRutina(
          nombre: 'Scapular pull-ups',
          series: 3,
          repsMin: 12,
          repsMax: 12,
          descansoSeg: 60,
        ),
        EjercicioRutina(
          nombre: 'Hollow hold',
          tipo: _t,
          series: 4,
          segundos: 40,
          descansoSeg: 60,
          progresion: 'plancha',
          nivel: 2,
        ),
      ],
    ),
    descripcion: 'Bloque 2 · Día 4.',
  ),
  Plantilla(
    'b2_empuje_tecnico',
    Rutina(
      nombre: 'Empuje técnico',
      enfoque: Enfoque.empuje,
      ejercicios: [
        EjercicioRutina(
          nombre: 'Fondos estrictos',
          series: 5,
          repsMin: 6,
          repsMax: 10,
          descansoSeg: 120,
        ),
        EjercicioRutina(
          nombre: 'Pike push-up',
          series: 4,
          repsMin: 8,
          repsMax: 12,
          descansoSeg: 90,
        ),
        EjercicioRutina(
          nombre: 'Flexiones profundas',
          series: 4,
          repsMin: 10,
          repsMax: 15,
          descansoSeg: 90,
        ),
        EjercicioRutina(
          nombre: 'Flexión arquero',
          series: 3,
          repsMin: 5,
          repsMax: 8,
          descansoSeg: 90,
          progresion: 'flexion',
          nivel: 4,
          porLado: true,
        ),
        EjercicioRutina(
          nombre: 'Scapular push-ups',
          series: 3,
          repsMin: 15,
          repsMax: 15,
          descansoSeg: 45,
        ),
      ],
    ),
    descripcion: 'Bloque 2 · Día 5.',
  ),
  Plantilla(
    'b2_full_calidad',
    Rutina(
      nombre: 'Full body y calidad',
      enfoque: Enfoque.completo,
      ejercicios: [
        EjercicioRutina(
          nombre: 'Chest-to-bar pull-up',
          series: 5,
          repsMin: 3,
          repsMax: 5,
          descansoSeg: 150,
          progresion: 'muscleup',
          nivel: 1,
        ),
        EjercicioRutina(
          nombre: 'Fondos rápidos con control',
          series: 4,
          repsMin: 5,
          repsMax: 8,
          descansoSeg: 90,
        ),
        EjercicioRutina(
          nombre: 'Pistol squat técnica',
          series: 3,
          repsMin: 5,
          repsMax: 5,
          descansoSeg: 90,
          porLado: true,
        ),
        EjercicioRutina(
          nombre: 'Elevación de piernas colgado',
          series: 4,
          repsMin: 8,
          repsMax: 12,
          descansoSeg: 75,
        ),
        EjercicioRutina(
          nombre: 'Movilidad de hombro, muñeca y cadera',
          tipo: _t,
          series: 1,
          segundos: 720,
          descansoSeg: 0,
        ),
      ],
    ),
    descripcion: 'Bloque 2 · Día 6.',
  ),
];

const todasLasPlantillas = [...plantillasBasicas, ...plantillasBloque2];

Plantilla? plantillaDe(String clave) {
  for (final p in todasLasPlantillas) {
    if (p.clave == clave) return p;
  }
  return null;
}
