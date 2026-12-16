/// Rutinas de Entreno (Cuerpo > Entreno): qué ejercicios, cuántas series y
/// cuánto descanso. Puro y testeable; la tabla es `ejercicio_rutinas` (0100),
/// con los ejercicios guardados como jsonb.
library;

/// Cómo se mide un ejercicio.
enum TipoEjercicio {
  /// Series × repeticiones (flexiones, dominadas).
  reps,

  /// Series de tiempo (plancha, L-sit, colgarse).
  tiempo,

  /// Rondas (circuitos, saltar soga por rondas).
  rondas;

  static TipoEjercicio deNombre(String? n) => TipoEjercicio.values.firstWhere(
    (t) => t.name == n,
    orElse: () => TipoEjercicio.reps,
  );

  String get etiqueta => switch (this) {
    TipoEjercicio.reps => 'Repeticiones',
    TipoEjercicio.tiempo => 'Tiempo',
    TipoEjercicio.rondas => 'Rondas',
  };
}

/// En qué se enfoca la rutina.
enum Enfoque {
  empuje,
  tiron,
  piernas,
  core,
  completo,
  otro;

  static Enfoque deNombre(String? n) =>
      Enfoque.values.firstWhere((e) => e.name == n, orElse: () => Enfoque.otro);

  String get etiqueta => switch (this) {
    Enfoque.empuje => 'Empuje',
    Enfoque.tiron => 'Tirón',
    Enfoque.piernas => 'Piernas',
    Enfoque.core => 'Core',
    Enfoque.completo => 'Cuerpo completo',
    Enfoque.otro => 'Otro',
  };
}

class EjercicioRutina {
  const EjercicioRutina({
    required this.nombre,
    this.tipo = TipoEjercicio.reps,
    this.series = 3,
    this.repsMin = 8,
    this.repsMax = 12,
    this.segundos = 30,
    this.descansoSeg = 90,
    this.progresion,
    this.nivel,
    this.porLado = false,
    this.lastre = false,
    this.nota,
  });

  final String nombre;
  final TipoEjercicio tipo;
  final int series;

  /// Rango de repeticiones (tipo reps) o de rondas (tipo rondas).
  final int repsMin;
  final int repsMax;

  /// Segundos por serie (tipo tiempo).
  final int segundos;

  /// Descanso después de cada serie.
  final int descansoSeg;

  /// Clave del catálogo de progresiones (`progresiones.dart`), si la tiene.
  final String? progresion;

  /// Nivel fijo dentro de la progresión. `null`: usa el nivel actual del
  /// usuario en esa progresión.
  final int? nivel;

  /// Unilateral: las repeticiones son por lado.
  final bool porLado;

  /// Se puede hacer con lastre (se registra el peso).
  final bool lastre;

  /// Tu técnica clave o recordatorio ("codos pegados"), se ve en vivo.
  final String? nota;

  /// "4 × 6-8", "3 × 30 s", "5 rondas".
  String get prescripcion {
    final lado = porLado ? ' por lado' : '';
    return switch (tipo) {
      TipoEjercicio.reps =>
        '$series × ${repsMin == repsMax ? '$repsMin' : '$repsMin-$repsMax'}$lado',
      TipoEjercicio.tiempo => '$series × $segundos s$lado',
      TipoEjercicio.rondas => '$series rondas',
    };
  }

  /// La meta de la serie: lo que hay que alcanzar para "cumplir".
  int get meta => tipo == TipoEjercicio.tiempo ? segundos : repsMax;

  factory EjercicioRutina.fromJson(Map<String, dynamic> j) => EjercicioRutina(
    nombre: (j['nombre'] as String?)?.trim().isNotEmpty == true
        ? j['nombre'] as String
        : 'Ejercicio',
    tipo: TipoEjercicio.deNombre(j['tipo'] as String?),
    series: _int(j['series'], 3).clamp(1, 20),
    repsMin: _int(j['reps_min'], 8).clamp(0, 999),
    repsMax: _int(j['reps_max'], _int(j['reps_min'], 12)).clamp(0, 999),
    segundos: _int(j['segundos'], 30).clamp(1, 3600),
    descansoSeg: _int(j['descanso_seg'], 90).clamp(0, 900),
    progresion: j['progresion'] as String?,
    nivel: j['nivel'] == null ? null : _int(j['nivel'], 0),
    porLado: j['por_lado'] as bool? ?? false,
    lastre: j['lastre'] as bool? ?? false,
    nota: (j['nota'] as String?)?.trim().isEmpty ?? true
        ? null
        : (j['nota'] as String).trim(),
  );

  Map<String, dynamic> toJson() => {
    'nombre': nombre,
    'tipo': tipo.name,
    'series': series,
    'reps_min': repsMin,
    'reps_max': repsMax,
    'segundos': segundos,
    'descanso_seg': descansoSeg,
    if (progresion != null) 'progresion': progresion,
    if (nivel != null) 'nivel': nivel,
    if (porLado) 'por_lado': true,
    if (lastre) 'lastre': true,
    if (nota != null && nota!.trim().isNotEmpty) 'nota': nota!.trim(),
  };

  EjercicioRutina copyWith({
    String? nombre,
    TipoEjercicio? tipo,
    int? series,
    int? repsMin,
    int? repsMax,
    int? segundos,
    int? descansoSeg,
    String? progresion,
    bool quitarProgresion = false,
    int? nivel,
    bool quitarNivel = false,
    bool? porLado,
    bool? lastre,
    String? nota,
    bool quitarNota = false,
  }) => EjercicioRutina(
    nombre: nombre ?? this.nombre,
    tipo: tipo ?? this.tipo,
    series: series ?? this.series,
    repsMin: repsMin ?? this.repsMin,
    repsMax: repsMax ?? this.repsMax,
    segundos: segundos ?? this.segundos,
    descansoSeg: descansoSeg ?? this.descansoSeg,
    progresion: quitarProgresion ? null : (progresion ?? this.progresion),
    nivel: quitarNivel ? null : (nivel ?? this.nivel),
    porLado: porLado ?? this.porLado,
    lastre: lastre ?? this.lastre,
    nota: quitarNota ? null : (nota ?? this.nota),
  );
}

class Rutina {
  const Rutina({
    this.id,
    required this.nombre,
    this.enfoque = Enfoque.otro,
    this.ejercicios = const [],
    this.plantilla,
    this.orden = 0,
    this.archivada = false,
  });

  final String? id;
  final String nombre;
  final Enfoque enfoque;
  final List<EjercicioRutina> ejercicios;
  final String? plantilla;
  final int orden;
  final bool archivada;

  int get totalSeries => ejercicios.fold(0, (s, e) => s + e.series);

  /// Minutos estimados: trabajo (unos 40 s por serie, o su tiempo) más
  /// descansos, redondeado a 5.
  int get minutosEstimados {
    var seg = 0;
    for (final e in ejercicios) {
      final trabajo = switch (e.tipo) {
        TipoEjercicio.tiempo => e.segundos * (e.porLado ? 2 : 1),
        TipoEjercicio.rondas => 180,
        TipoEjercicio.reps => e.porLado ? 70 : 40,
      };
      seg += e.series * trabajo + (e.series - 1).clamp(0, 99) * e.descansoSeg;
      seg += 60; // cambiar de ejercicio
    }
    final min = (seg / 60).ceil();
    return ((min + 4) ~/ 5) * 5;
  }

  factory Rutina.fromJson(Map<String, dynamic> j) => Rutina(
    id: j['id'] as String?,
    nombre: j['nombre'] as String? ?? 'Rutina',
    enfoque: Enfoque.deNombre(j['enfoque'] as String?),
    ejercicios: [
      for (final e in (j['ejercicios'] as List? ?? const []))
        if (e is Map) EjercicioRutina.fromJson(Map<String, dynamic>.from(e)),
    ],
    plantilla: j['plantilla'] as String?,
    orden: _int(j['orden'], 0),
    archivada: j['archivada'] as bool? ?? false,
  );

  /// La fila para insertar o actualizar (sin id ni fechas).
  Map<String, dynamic> toFila() => {
    'nombre': nombre.trim(),
    'enfoque': enfoque.name,
    'ejercicios': [for (final e in ejercicios) e.toJson()],
    'plantilla': plantilla,
    'orden': orden,
    'archivada': archivada,
  };

  Rutina copyWith({
    String? nombre,
    Enfoque? enfoque,
    List<EjercicioRutina>? ejercicios,
    int? orden,
    bool? archivada,
  }) => Rutina(
    id: id,
    nombre: nombre ?? this.nombre,
    enfoque: enfoque ?? this.enfoque,
    ejercicios: ejercicios ?? this.ejercicios,
    plantilla: plantilla,
    orden: orden ?? this.orden,
    archivada: archivada ?? this.archivada,
  );
}

int _int(Object? v, int porDefecto) => switch (v) {
  int i => i,
  num n => n.round(),
  String s => int.tryParse(s) ?? porDefecto,
  _ => porDefecto,
};
