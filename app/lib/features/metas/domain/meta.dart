// ignore_for_file: use_null_aware_elements

/// Metas generales (tablas `metas`, `metas_avances`, `metas_pasos` de
/// `supabase/migrations/0090_metas.sql`).
///
/// Las fechas de día (inicio, límite, fecha de un avance) son días de Lima
/// guardados como `DateTime.utc(y, m, d)` (contenedor sin zona, igual que
/// `core/comandos/fechas_es.dart`), para que la aritmética de días no
/// dependa de la zona del teléfono.
library;

enum TipoMeta {
  /// "Leer 12 libros": objetivo + unidad; los avances suman.
  numerica,

  /// "Gimnasio 3 veces por semana": frecuencia semanal con racha.
  habito,

  /// "Terminar el curso X": sí/no, con pasos.
  hito;

  String get etiqueta => switch (this) {
    TipoMeta.numerica => 'Con número',
    TipoMeta.habito => 'Hábito',
    TipoMeta.hito => 'Hito',
  };

  String get ejemplo => switch (this) {
    TipoMeta.numerica => 'Leer 12 libros este año',
    TipoMeta.habito => 'Gimnasio 3 veces por semana',
    TipoMeta.hito => 'Terminar el curso de inglés',
  };

  static TipoMeta desde(String? s) => switch (s) {
    'habito' => TipoMeta.habito,
    'hito' => TipoMeta.hito,
    _ => TipoMeta.numerica,
  };
}

enum EstadoGuardado {
  activa,
  pausada,
  cumplida,
  archivada;

  static EstadoGuardado desde(String? s) => switch (s) {
    'pausada' => EstadoGuardado.pausada,
    'cumplida' => EstadoGuardado.cumplida,
    'archivada' => EstadoGuardado.archivada,
    _ => EstadoGuardado.activa,
  };
}

/// Día de Lima (`yyyy-mm-dd`) → contenedor UTC sin hora.
DateTime? diaDesdeIso(Object? v) {
  if (v is! String || v.length < 10) return null;
  final p = v.substring(0, 10).split('-');
  if (p.length != 3) return null;
  final a = int.tryParse(p[0]), m = int.tryParse(p[1]), d = int.tryParse(p[2]);
  if (a == null || m == null || d == null) return null;
  return DateTime.utc(a, m, d);
}

/// Contenedor de día → `yyyy-mm-dd`.
String diaIso(DateTime d) {
  String d2(int n) => n.toString().padLeft(2, '0');
  return '${d.year.toString().padLeft(4, '0')}-${d2(d.month)}-${d2(d.day)}';
}

/// '07:30:00' (columna `time`) → 450.
int? minutoDesdeHora(Object? v) {
  if (v is! String) return null;
  final p = v.split(':');
  if (p.length < 2) return null;
  final h = int.tryParse(p[0]), m = int.tryParse(p[1]);
  if (h == null || m == null || h < 0 || h > 23 || m < 0 || m > 59) return null;
  return h * 60 + m;
}

/// 450 → '07:30'.
String? horaDesdeMinuto(int? m) => m == null
    ? null
    : '${(m ~/ 60).toString().padLeft(2, '0')}:'
          '${(m % 60).toString().padLeft(2, '0')}';

/// Solo el día (sin hora) del contenedor de pared.
DateTime soloDiaMeta(DateTime d) => DateTime.utc(d.year, d.month, d.day);

double? _num(Object? v) => switch (v) {
  num n => n.toDouble(),
  String s => double.tryParse(s),
  _ => null,
};

class Meta {
  const Meta({
    required this.id,
    required this.titulo,
    required this.tipo,
    required this.inicio,
    this.estado = EstadoGuardado.activa,
    this.porque,
    this.siguientePaso,
    this.fechaLimite,
    this.objetivo,
    this.unidad,
    this.vecesSemana,
    this.diasSemana = const [],
    this.orden = 0,
    this.clave,
    this.proyectoId,
    this.despuesDe,
    this.versionMinima,
    this.avisoMinuto,
  });

  final String id;
  final String titulo;
  final TipoMeta tipo;

  /// Hábito (0125): a qué va pegado ("desayunar"), lo mínimo que cuenta en un
  /// día pesado ("solo 5 frases") y a qué hora avisa (minutos desde las 0:00
  /// de Lima; null = la de siempre).
  final String? despuesDe;
  final String? versionMinima;
  final int? avisoMinuto;

  /// Identificador fijo para otras áreas (p. ej. 'box' para EJERCICIO).
  final String? clave;

  /// Proyecto o habilidad de la que salió (0091).
  final String? proyectoId;
  final EstadoGuardado estado;
  final String? porque;
  final String? siguientePaso;
  final DateTime inicio;
  final DateTime? fechaLimite;
  final double? objetivo;
  final String? unidad;
  final int? vecesSemana;

  /// Días que "toca" (1 = lunes … 7 = domingo). Vacío: cualquier día.
  final List<int> diasSemana;
  final int orden;

  bool get activa => estado == EstadoGuardado.activa;

  factory Meta.fromJson(Map<String, dynamic> j) => Meta(
    id: j['id'] as String,
    titulo: (j['titulo'] as String?) ?? '',
    tipo: TipoMeta.desde(j['tipo'] as String?),
    estado: EstadoGuardado.desde(j['estado'] as String?),
    porque: j['porque'] as String?,
    siguientePaso: j['siguiente_paso'] as String?,
    inicio: diaDesdeIso(j['inicio']) ?? DateTime.utc(2026),
    fechaLimite: diaDesdeIso(j['fecha_limite']),
    objetivo: _num(j['objetivo']),
    unidad: j['unidad'] as String?,
    vecesSemana: (j['veces_semana'] as num?)?.toInt(),
    diasSemana: ((j['dias_semana'] as List?) ?? const [])
        .whereType<num>()
        .map((e) => e.toInt())
        .where((e) => e >= 1 && e <= 7)
        .toList(),
    orden: (j['orden'] as num?)?.toInt() ?? 0,
    clave: j['clave'] as String?,
    proyectoId: j['proyecto_id'] as String?,
    despuesDe: j['despues_de'] as String?,
    versionMinima: j['version_minima'] as String?,
    avisoMinuto: minutoDesdeHora(j['aviso_hora']),
  );

  /// Fila para insertar o actualizar. Pura (testeable).
  static Map<String, dynamic> fila({
    required String titulo,
    required TipoMeta tipo,
    String? porque,
    String? siguientePaso,
    DateTime? inicio,
    DateTime? fechaLimite,
    double? objetivo,
    String? unidad,
    int? vecesSemana,
    List<int> diasSemana = const [],
    String? despuesDe,
    String? versionMinima,
    int? avisoMinuto,
  }) {
    final habito = tipo == TipoMeta.habito;
    String? limpio(String? s) =>
        (s == null || s.trim().isEmpty) ? null : s.trim();
    return {
      'titulo': titulo.trim(),
      'tipo': tipo.name,
      'porque': limpio(porque),
      'siguiente_paso': limpio(siguientePaso),
      if (inicio != null) 'inicio': diaIso(inicio),
      'fecha_limite': fechaLimite == null ? null : diaIso(fechaLimite),
      'objetivo': tipo == TipoMeta.numerica ? objetivo : null,
      'unidad': tipo == TipoMeta.numerica ? limpio(unidad) : null,
      'veces_semana': tipo == TipoMeta.habito ? vecesSemana : null,
      'dias_semana': tipo == TipoMeta.habito && diasSemana.isNotEmpty
          ? (diasSemana.toSet().toList()..sort())
          : null,
      'despues_de': habito ? limpio(despuesDe) : null,
      'version_minima': habito ? limpio(versionMinima) : null,
      'aviso_hora': habito ? horaDesdeMinuto(avisoMinuto) : null,
    };
  }
}

class AvanceMeta {
  const AvanceMeta({
    required this.id,
    required this.metaId,
    required this.fecha,
    this.cantidad = 1,
    this.nota,
  });

  final String id;
  final String metaId;

  /// Día de Lima.
  final DateTime fecha;
  final double cantidad;
  final String? nota;

  factory AvanceMeta.fromJson(Map<String, dynamic> j) => AvanceMeta(
    id: j['id'] as String,
    metaId: j['meta_id'] as String,
    fecha: diaDesdeIso(j['fecha']) ?? DateTime.utc(2026),
    cantidad: _num(j['cantidad']) ?? 1,
    nota: j['nota'] as String?,
  );
}

class PasoMeta {
  const PasoMeta({
    required this.id,
    required this.metaId,
    required this.titulo,
    this.hecho = false,
    this.orden = 0,
    this.tareaId,
  });

  final String id;
  final String metaId;
  final String titulo;
  final bool hecho;
  final int orden;

  /// Tarea creada desde este paso ("pasar a Tareas").
  final String? tareaId;

  factory PasoMeta.fromJson(Map<String, dynamic> j) => PasoMeta(
    id: j['id'] as String,
    metaId: j['meta_id'] as String,
    titulo: (j['titulo'] as String?) ?? '',
    hecho: (j['hecho'] as bool?) ?? false,
    orden: (j['orden'] as num?)?.toInt() ?? 0,
    tareaId: j['tarea_id'] as String?,
  );
}

/// Una meta con todo lo que se necesita para calcular su ritmo.
class MetaCompleta {
  const MetaCompleta(this.meta, this.avances, this.pasos);
  final Meta meta;
  final List<AvanceMeta> avances;
  final List<PasoMeta> pasos;
}
