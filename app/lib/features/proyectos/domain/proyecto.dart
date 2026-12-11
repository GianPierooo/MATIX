import 'package:flutter/foundation.dart';

enum EstadoProyecto {
  activo,
  aparcado,
  terminado;

  static EstadoProyecto fromJson(String s) => switch (s) {
    'aparcado' => EstadoProyecto.aparcado,
    'terminado' => EstadoProyecto.terminado,
    _ => EstadoProyecto.activo,
  };

  String toJson() => name;

  String get label => switch (this) {
    EstadoProyecto.activo => 'Activo',
    EstadoProyecto.aparcado => 'Aparcado',
    EstadoProyecto.terminado => 'Terminado',
  };
}

@immutable
class Proyecto {
  const Proyecto({
    required this.id,
    required this.nombre,
    this.descripcion,
    required this.estado,
    this.prioridad,
    this.lineaMeta,
    this.tareaSiguienteId,
    required this.ultimaActividadEn,
    this.bloqueProtegido,
    this.color,
    this.inactivoDesde,
    required this.creadoEn,
    required this.actualizadoEn,
    this.avance,
    this.esSkill = false,
    this.fechaMeta,
  });

  final String id;
  final String nombre;
  final String? descripcion;
  final EstadoProyecto estado;
  final int? prioridad;
  final String? lineaMeta;
  final String? tareaSiguienteId;
  final DateTime ultimaActividadEn;
  final Map<String, dynamic>? bloqueProtegido;
  final String? color;
  final DateTime? inactivoDesde;
  final DateTime creadoEn;
  final DateTime actualizadoEn;

  /// % de avance (0..100) calculado desde el árbol del proyecto, o `null` si
  /// el proyecto no tiene plan todavía (no se muestra barra).
  final int? avance;

  /// Skill/hábito (no proyecto de trabajo): no consume el tope de 3 y va en su
  /// propio grupo en la pantalla de Proyectos.
  final bool esSkill;

  /// Fecha meta opcional (fecha de Lima, sin hora).
  final DateTime? fechaMeta;

  bool get esActivo => estado == EstadoProyecto.activo;

  /// Días sin actividad (0 si hubo hoy).
  int get diasQuieto => DateTime.now().difference(ultimaActividadEn).inDays;

  /// "En riesgo" (rojo) solo si está activo, lleva 14+ días sin actividad Y
  /// tiene fecha meta. Sin fecha meta, quieto es solo "Sin actividad" (gris).
  bool get enRiesgo => esActivo && fechaMeta != null && diasQuieto >= 14;

  /// Activo, 14+ días quieto y sin fecha meta: se marca en gris.
  bool get sinActividad => esActivo && !enRiesgo && diasQuieto >= 14;

  /// Etiqueta corta del estado de calor para chips.
  String get etiquetaEstado => enRiesgo
      ? '$etiquetaCalor · En riesgo'
      : sinActividad
      ? 'Sin actividad'
      : etiquetaCalor;

  /// Texto humano del calor.
  String get etiquetaCalor {
    final ahora = DateTime.now();
    final dias = ahora.difference(ultimaActividadEn).inDays;
    if (dias <= 0) return 'Hoy';
    if (dias == 1) return 'Ayer';
    if (dias < 7) return 'Hace ${dias}d';
    if (dias < 30) return 'Hace ${(dias / 7).floor()}sem';
    return 'Hace ${(dias / 30).floor()}m';
  }

  factory Proyecto.fromJson(Map<String, dynamic> json) => Proyecto(
    id: json['id'] as String,
    nombre: json['nombre'] as String,
    descripcion: json['descripcion'] as String?,
    estado: EstadoProyecto.fromJson(json['estado'] as String),
    prioridad: json['prioridad'] as int?,
    lineaMeta: json['linea_meta'] as String?,
    tareaSiguienteId: json['tarea_siguiente_id'] as String?,
    ultimaActividadEn: DateTime.parse(json['ultima_actividad_en'] as String),
    bloqueProtegido: json['bloque_protegido'] as Map<String, dynamic>?,
    color: json['color'] as String?,
    inactivoDesde: json['inactivo_desde'] == null
        ? null
        : DateTime.parse(json['inactivo_desde'] as String),
    creadoEn: DateTime.parse(json['creado_en'] as String),
    actualizadoEn: DateTime.parse(json['actualizado_en'] as String),
    avance: json['avance'] as int?,
    esSkill: json['es_skill'] as bool? ?? false,
    fechaMeta: json['fecha_meta'] == null
        ? null
        : DateTime.parse(json['fecha_meta'] as String),
  );
}

/// Un nodo de la descomposición (árbol) del proyecto: una fase (raíz) o un paso
/// (hijo). `granularidad` fino = detallado (corto plazo); grueso = por
/// desglosar (medio/largo plazo).
class NodoArbol {
  const NodoArbol({
    required this.id,
    required this.titulo,
    required this.granularidad,
    required this.estado,
    required this.orden,
    this.parentId,
    this.fase,
    this.tareaId,
    this.notas,
  });

  final String id;
  final String? parentId;
  final String titulo;
  final String? fase;
  final String granularidad; // 'fino' | 'grueso'
  final String estado; // 'pendiente' | 'en_curso' | 'hecho'
  final int orden;
  final String? tareaId;
  final String? notas;

  bool get esRaiz => parentId == null;
  bool get hecho => estado == 'hecho';
  bool get enCurso => estado == 'en_curso';
  bool get grueso => granularidad == 'grueso';

  factory NodoArbol.fromJson(Map<String, dynamic> j) => NodoArbol(
    id: j['id'] as String,
    parentId: j['parent_id'] as String?,
    titulo: (j['titulo'] as String?) ?? '',
    fase: j['fase'] as String?,
    granularidad: (j['granularidad'] as String?) ?? 'fino',
    estado: (j['estado'] as String?) ?? 'pendiente',
    orden: (j['orden'] as num?)?.toInt() ?? 0,
    tareaId: j['tarea_id'] as String?,
    notas: j['notas'] as String?,
  );
}
