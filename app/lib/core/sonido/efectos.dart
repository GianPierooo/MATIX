/// La familia de efectos de Matix (docs/Sonidos.md). Puro: solo dice qué
/// sonidos hay, cuánto ocupan al oído y cuál manda si dos coinciden.
library;

/// Grupo de volumen y de reglas.
enum GrupoEfecto {
  /// Cortos (110 a 290 ms que se oyen): guardar, completar, borrar...
  frecuente,

  /// Hasta ~1.2 s: meta cumplida y fin del descanso.
  especial,
}

enum EfectoMatix {
  aparicion('aparicion', GrupoEfecto.frecuente, 300, 1),
  guardado('guardado', GrupoEfecto.frecuente, 230, 3),
  completado('completado', GrupoEfecto.frecuente, 260, 3),
  meta('meta', GrupoEfecto.especial, 1200, 1),
  error('error', GrupoEfecto.frecuente, 300, 1),
  borrar('borrar', GrupoEfecto.frecuente, 200, 1),
  dictadoInicio('dictado_inicio', GrupoEfecto.frecuente, 220, 1),
  dictadoFin('dictado_fin', GrupoEfecto.frecuente, 240, 1),
  conteo('conteo', GrupoEfecto.frecuente, 150, 1),
  finDescanso('fin_descanso', GrupoEfecto.especial, 700, 1);

  const EfectoMatix(this.clave, this.grupo, this.ocupaMs, this.variantes);

  /// Nombre del archivo (sin variante ni extensión).
  final String clave;
  final GrupoEfecto grupo;

  /// Lo que se oye de verdad (medido en tools/sonido): mientras dura, otro
  /// sonido no se le encima.
  final int ocupaMs;

  /// Cuántas versiones hay (se turnan para que no canse).
  final int variantes;

  Duration get ocupa => Duration(milliseconds: ocupaMs);

  /// Más alto, manda: la meta gana a todo; el fin del descanso, a los
  /// frecuentes.
  int get prioridad => switch (this) {
    EfectoMatix.meta => 3,
    EfectoMatix.finDescanso => 2,
    EfectoMatix.error => 1,
    _ => 0,
  };

  /// Los que salen de una acción repetida (marcar varias tareas seguidas):
  /// tienen tope de frecuencia. El conteo, el dictado y el error no, porque
  /// los marca el sistema y avisan de algo.
  bool get conTope => switch (this) {
    EfectoMatix.guardado ||
    EfectoMatix.completado ||
    EfectoMatix.borrar ||
    EfectoMatix.aparicion => true,
    _ => false,
  };
}

/// Los estilos de Ajustes > Sonidos (docs/Sonidos.md).
enum EstiloSonido {
  /// Por defecto: Cálido para el día a día y Cristal (nivelado) para
  /// "aparece Matix" y la meta cumplida.
  mixto('Mixto', 'Cálido para el día a día, cristal para lo especial'),
  calido('Cálido', 'Madera suave, redondo y cercano'),
  cristal('Cristal', 'Vidrio claro y brillante');

  const EstiloSonido(this.titulo, this.detalle);
  final String titulo;
  final String detalle;

  static EstiloSonido desde(String? nombre) => EstiloSonido.values.firstWhere(
    (e) => e.name == nombre,
    orElse: () => EstiloSonido.mixto,
  );

  /// Carpeta de assets de [e] en este estilo.
  String carpeta(EfectoMatix e) => switch (this) {
    EstiloSonido.calido => 'calido',
    EstiloSonido.cristal => 'cristal',
    EstiloSonido.mixto =>
      e == EfectoMatix.aparicion || e == EfectoMatix.meta ? 'mixto' : 'calido',
  };
}

/// Ruta del asset: `assets/sonido/calido/completado_2.wav`.
String rutaEfecto(EstiloSonido estilo, EfectoMatix e, int variante) {
  final n = e.variantes == 1 ? '' : '_${variante + 1}';
  return 'assets/sonido/${estilo.carpeta(e)}/${e.clave}$n.wav';
}
