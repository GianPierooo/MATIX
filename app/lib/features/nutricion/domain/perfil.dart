/// Perfil y metas de Nutrición (tabla `nutri_perfil`, una sola fila).
///
/// La meta se calcula sin IA (docs/Nutricion.md):
/// - TMB (Mifflin-St Jeor) = 10·kg + 6,25·cm − 5·edad + 5 (hombre) / −161
///   (mujer).
/// - Mantenimiento = TMB × factor de actividad.
/// - Meta de kcal = mantenimiento + ajuste (por defecto +300 para ganar).
/// - Proteína = g/kg × peso; grasa = % de las kcal; carbos = el resto.
/// - Agua = 35 ml/kg.
/// Cualquier meta puesta a mano gana sobre la calculada.
library;

enum Actividad {
  sedentario('sedentario', 'Sedentario', 'Casi nada de ejercicio', 1.2),
  ligero('ligero', 'Ligero', 'Ejercicio 1 a 3 días por semana', 1.375),
  moderado('moderado', 'Moderado', 'Ejercicio 3 a 5 días por semana', 1.55),
  alto('alto', 'Alto', 'Ejercicio fuerte 6 a 7 días por semana', 1.725);

  const Actividad(this.valor, this.etiqueta, this.detalle, this.factor);
  final String valor;
  final String etiqueta;
  final String detalle;
  final double factor;

  static Actividad desdeValor(String? v) => Actividad.values.firstWhere(
    (a) => a.valor == v,
    orElse: () => Actividad.ligero,
  );
}

enum Objetivo {
  bajar('bajar', 'Bajar grasa', -400),
  mantener('mantener', 'Mantener', 0),
  ganar('ganar', 'Ganar músculo', 300);

  const Objetivo(this.valor, this.etiqueta, this.ajustePorDefecto);
  final String valor;
  final String etiqueta;
  final int ajustePorDefecto;

  static Objetivo desdeValor(String? v) => Objetivo.values.firstWhere(
    (o) => o.valor == v,
    orElse: () => Objetivo.ganar,
  );
}

class PerfilNutricion {
  const PerfilNutricion({
    this.sexo,
    this.nacimiento,
    this.tallaCm,
    this.actividad = Actividad.ligero,
    this.objetivo = Objetivo.ganar,
    this.ajusteKcal = 300,
    this.proteinaGKg = 1.8,
    this.grasaPct = 25,
    this.metaKcalManual,
    this.metaProteinaManual,
    this.metaAguaMlManual,
    this.vasoMl = 250,
    this.ritmoKgSemana = 0.25,
    this.ajusteRevisadoEn,
    this.recordatorioComidas = false,
    this.recordatorioAgua = false,
    this.pesoMetaKg,
    this.fechaMeta,
    this.metaVerduras,
  });

  factory PerfilNutricion.fromJson(Map<String, dynamic> j) => PerfilNutricion(
    sexo: j['sexo'] as String?,
    nacimiento: j['nacimiento'] == null
        ? null
        : DateTime.parse(j['nacimiento'] as String),
    tallaCm: (j['talla_cm'] as num?)?.toDouble(),
    actividad: Actividad.desdeValor(j['actividad'] as String?),
    objetivo: Objetivo.desdeValor(j['objetivo'] as String?),
    ajusteKcal: (j['ajuste_kcal'] as num?)?.toInt() ?? 300,
    proteinaGKg: (j['proteina_g_kg'] as num?)?.toDouble() ?? 1.8,
    grasaPct: (j['grasa_pct'] as num?)?.toDouble() ?? 25,
    metaKcalManual: (j['meta_kcal_manual'] as num?)?.toInt(),
    metaProteinaManual: (j['meta_proteina_manual'] as num?)?.toInt(),
    metaAguaMlManual: (j['meta_agua_ml_manual'] as num?)?.toInt(),
    vasoMl: (j['vaso_ml'] as num?)?.toInt() ?? 250,
    ritmoKgSemana: (j['ritmo_kg_semana'] as num?)?.toDouble() ?? 0.25,
    ajusteRevisadoEn: j['ajuste_revisado_en'] == null
        ? null
        : _dia(DateTime.parse(j['ajuste_revisado_en'] as String)),
    recordatorioComidas: (j['recordatorio_comidas'] as bool?) ?? false,
    recordatorioAgua: (j['recordatorio_agua'] as bool?) ?? false,
    pesoMetaKg: (j['peso_meta_kg'] as num?)?.toDouble(),
    fechaMeta: j['fecha_meta'] == null
        ? null
        : _dia(DateTime.parse(j['fecha_meta'] as String)),
    metaVerduras: (j['meta_verduras'] as num?)?.toInt(),
  );

  /// `hombre` o `mujer`.
  final String? sexo;
  final DateTime? nacimiento;
  final double? tallaCm;
  final Actividad actividad;
  final Objetivo objetivo;
  final int ajusteKcal;
  final double proteinaGKg;
  final double grasaPct;
  final int? metaKcalManual;
  final int? metaProteinaManual;
  final int? metaAguaMlManual;
  final int vasoMl;

  /// Cuánto quieres cambiar por semana (siempre positivo; el signo lo da el
  /// objetivo).
  final double ritmoKgSemana;

  /// Último día en que decidiste sobre el ajuste semanal.
  final DateTime? ajusteRevisadoEn;
  final bool recordatorioComidas;
  final bool recordatorioAgua;

  /// Meta principal: el peso al que quieres llegar (y cuándo, opcional).
  final double? pesoMetaKg;
  final DateTime? fechaMeta;

  /// Porciones de verduras al día (null = no la sigues).
  final int? metaVerduras;

  /// Ritmo con signo: + para ganar, − para bajar, 0 para mantener.
  double get ritmoObjetivo => switch (objetivo) {
    Objetivo.ganar => ritmoKgSemana,
    Objetivo.bajar => -ritmoKgSemana,
    Objetivo.mantener => 0,
  };

  PerfilNutricion copyWith({
    int? ajusteKcal,
    int? metaKcalManual,
    DateTime? ajusteRevisadoEn,
  }) => PerfilNutricion(
    sexo: sexo,
    nacimiento: nacimiento,
    tallaCm: tallaCm,
    actividad: actividad,
    objetivo: objetivo,
    ajusteKcal: ajusteKcal ?? this.ajusteKcal,
    proteinaGKg: proteinaGKg,
    grasaPct: grasaPct,
    metaKcalManual: metaKcalManual ?? this.metaKcalManual,
    metaProteinaManual: metaProteinaManual,
    metaAguaMlManual: metaAguaMlManual,
    vasoMl: vasoMl,
    ritmoKgSemana: ritmoKgSemana,
    ajusteRevisadoEn: ajusteRevisadoEn ?? this.ajusteRevisadoEn,
    recordatorioComidas: recordatorioComidas,
    recordatorioAgua: recordatorioAgua,
    pesoMetaKg: pesoMetaKg,
    fechaMeta: fechaMeta,
    metaVerduras: metaVerduras,
  );

  bool get completo => sexo != null && nacimiento != null && tallaCm != null;

  Map<String, dynamic> toFila() => {
    'sexo': sexo,
    'nacimiento': nacimiento == null
        ? null
        : '${nacimiento!.year.toString().padLeft(4, '0')}-'
              '${nacimiento!.month.toString().padLeft(2, '0')}-'
              '${nacimiento!.day.toString().padLeft(2, '0')}',
    'talla_cm': tallaCm,
    'actividad': actividad.valor,
    'objetivo': objetivo.valor,
    'ajuste_kcal': ajusteKcal,
    'proteina_g_kg': proteinaGKg,
    'grasa_pct': grasaPct,
    'meta_kcal_manual': metaKcalManual,
    'meta_proteina_manual': metaProteinaManual,
    'meta_agua_ml_manual': metaAguaMlManual,
    'vaso_ml': vasoMl,
    'ritmo_kg_semana': ritmoKgSemana,
    'ajuste_revisado_en': ajusteRevisadoEn == null
        ? null
        : _iso(ajusteRevisadoEn!),
    'recordatorio_comidas': recordatorioComidas,
    'recordatorio_agua': recordatorioAgua,
    'peso_meta_kg': pesoMetaKg,
    'fecha_meta': fechaMeta == null ? null : _iso(fechaMeta!),
    'meta_verduras': metaVerduras,
  };
}

/// Edad cumplida en `hoy`.
int edadEn(DateTime nacimiento, DateTime hoy) {
  var e = hoy.year - nacimiento.year;
  if (hoy.month < nacimiento.month ||
      (hoy.month == nacimiento.month && hoy.day < nacimiento.day)) {
    e--;
  }
  return e;
}

/// Tasa metabólica basal (Mifflin-St Jeor).
double tmbMifflin({
  required double kg,
  required double cm,
  required int edad,
  required bool hombre,
}) => 10 * kg + 6.25 * cm - 5 * edad + (hombre ? 5 : -161);

class MetasNutricion {
  const MetasNutricion({
    required this.kcal,
    required this.proteina,
    required this.carbos,
    required this.grasa,
    required this.aguaMl,
    this.mantenimiento,
    this.calculada = true,
  });

  /// Metas de respaldo mientras el perfil está incompleto.
  static const porDefecto = MetasNutricion(
    kcal: 2400,
    proteina: 110,
    carbos: 320,
    grasa: 67,
    aguaMl: 2200,
    calculada: false,
  );

  final int kcal;
  final int proteina;
  final int carbos;
  final int grasa;
  final int aguaMl;

  /// Kcal de mantenimiento (null si faltan datos del perfil).
  final int? mantenimiento;

  /// `false` si son las de respaldo porque falta completar el perfil.
  final bool calculada;
}

/// Calcula las metas con el perfil y el último peso. Si falta algún dato
/// usa [MetasNutricion.porDefecto], pero respeta las metas puestas a mano.
MetasNutricion calcularMetas(
  PerfilNutricion p, {
  required double? pesoKg,
  required DateTime hoy,
}) {
  final completo = p.completo && pesoKg != null;
  if (!completo) {
    final d = MetasNutricion.porDefecto;
    return MetasNutricion(
      kcal: p.metaKcalManual ?? d.kcal,
      proteina: p.metaProteinaManual ?? d.proteina,
      carbos: d.carbos,
      grasa: d.grasa,
      aguaMl: p.metaAguaMlManual ?? d.aguaMl,
      calculada: false,
    );
  }
  final tmb = tmbMifflin(
    kg: pesoKg,
    cm: p.tallaCm!,
    edad: edadEn(p.nacimiento!, hoy),
    hombre: p.sexo == 'hombre',
  );
  final mant = (tmb * p.actividad.factor).round();
  final kcal = p.metaKcalManual ?? (mant + p.ajusteKcal);
  final proteina = p.metaProteinaManual ?? (p.proteinaGKg * pesoKg).round();
  final grasa = (kcal * p.grasaPct / 100 / 9).round();
  final restoKcal = kcal - proteina * 4 - grasa * 9;
  final carbos = restoKcal > 0 ? (restoKcal / 4).round() : 0;
  final agua = p.metaAguaMlManual ?? ((35 * pesoKg) / 50).round() * 50;
  return MetasNutricion(
    kcal: kcal,
    proteina: proteina,
    carbos: carbos,
    grasa: grasa,
    aguaMl: agua,
    mantenimiento: mant,
  );
}

/// Estado de las kcal del día frente a la meta, con el rango ±10 % de Fitia.
enum EstadoKcal { faltaMucho, enRango, pasado }

EstadoKcal estadoKcal(double consumidas, int meta) {
  if (consumidas < meta * 0.9) return EstadoKcal.faltaMucho;
  if (consumidas > meta * 1.1) return EstadoKcal.pasado;
  return EstadoKcal.enRango;
}

DateTime _dia(DateTime d) => DateTime.utc(d.year, d.month, d.day);

String _iso(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';
