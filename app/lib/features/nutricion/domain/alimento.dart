/// Catálogo de Nutrición: alimentos y platos con sus valores POR 100 g y
/// porciones con nombre ("1 plato", "1 taza"). Tablas `nutri_alimentos` y
/// `nutri_porciones` (migración 0058).
library;

double _num(dynamic v) => v == null ? 0 : (v as num).toDouble();

List<String> _lista(dynamic v) =>
    v == null ? const [] : (v as List).map((e) => e.toString()).toList();

/// Calorías y macros de una cantidad concreta.
class Macros {
  const Macros({
    required this.kcal,
    this.proteina = 0,
    this.carbos = 0,
    this.grasa = 0,
  });

  static const cero = Macros(kcal: 0);

  final double kcal;
  final double proteina;
  final double carbos;
  final double grasa;

  Macros operator +(Macros o) => Macros(
        kcal: kcal + o.kcal,
        proteina: proteina + o.proteina,
        carbos: carbos + o.carbos,
        grasa: grasa + o.grasa,
      );
}

class Porcion {
  const Porcion({
    required this.id,
    required this.nombre,
    required this.gramos,
    this.orden = 0,
  });

  factory Porcion.fromJson(Map<String, dynamic> j) => Porcion(
        id: j['id'] as String,
        nombre: j['nombre'] as String,
        gramos: _num(j['gramos']),
        orden: (j['orden'] as num?)?.toInt() ?? 0,
      );

  final String id;
  final String nombre;
  final double gramos;
  final int orden;
}

class Alimento {
  const Alimento({
    required this.id,
    required this.nombre,
    required this.kcal,
    this.proteina = 0,
    this.carbos = 0,
    this.grasa = 0,
    this.fibra = 0,
    this.sinonimos = const [],
    this.etiquetas = const [],
    this.fuente = 'propio',
    this.favorito = false,
    this.porciones = const [],
  });

  /// Acepta la fila con las porciones embebidas
  /// (`select('*, nutri_porciones(*)')`).
  factory Alimento.fromJson(Map<String, dynamic> j) {
    final porciones = ((j['nutri_porciones'] as List?) ?? const [])
        .cast<Map<String, dynamic>>()
        .map(Porcion.fromJson)
        .toList()
      ..sort((a, b) => a.orden.compareTo(b.orden));
    return Alimento(
      id: j['id'] as String,
      nombre: j['nombre'] as String,
      kcal: _num(j['kcal']),
      proteina: _num(j['proteina']),
      carbos: _num(j['carbos']),
      grasa: _num(j['grasa']),
      fibra: _num(j['fibra']),
      sinonimos: _lista(j['sinonimos']),
      etiquetas: _lista(j['etiquetas']),
      fuente: (j['fuente'] as String?) ?? 'propio',
      favorito: (j['favorito'] as bool?) ?? false,
      porciones: porciones,
    );
  }

  final String id;
  final String nombre;

  /// Valores por 100 g.
  final double kcal;
  final double proteina;
  final double carbos;
  final double grasa;
  final double fibra;
  final List<String> sinonimos;
  final List<String> etiquetas;

  /// `INS`, `estimado`, `propio` o `etiqueta`.
  final String fuente;
  final bool favorito;
  final List<Porcion> porciones;

  /// La porción por defecto: la primera con nombre, o 100 g si no tiene.
  Porcion get porcionPorDefecto => porciones.isNotEmpty
      ? porciones.first
      : const Porcion(id: '', nombre: '100 g', gramos: 100);

  Macros macrosPara(double gramos) {
    final f = gramos / 100;
    return Macros(
      kcal: kcal * f,
      proteina: proteina * f,
      carbos: carbos * f,
      grasa: grasa * f,
    );
  }

  Alimento copyWith({bool? favorito}) => Alimento(
        id: id,
        nombre: nombre,
        kcal: kcal,
        proteina: proteina,
        carbos: carbos,
        grasa: grasa,
        fibra: fibra,
        sinonimos: sinonimos,
        etiquetas: etiquetas,
        fuente: fuente,
        favorito: favorito ?? this.favorito,
        porciones: porciones,
      );
}

/// Texto corto de una etiqueta para la UI ("proteina_alta" → "Proteína alta").
String etiquetaLegible(String e) => switch (e) {
      'proteina_alta' => 'Proteína alta',
      'frito' => 'Frito',
      'verduras' => 'Verduras',
      'ultraprocesado' => 'Ultraprocesado',
      'integral' => 'Integral',
      'grasa_buena' => 'Grasa buena',
      'fruta' => 'Fruta',
      'bebida' => 'Bebida',
      'plato' => 'Plato',
      _ => e,
    };
