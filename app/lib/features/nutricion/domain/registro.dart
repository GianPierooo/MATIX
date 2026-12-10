import '../../../core/comandos/fechas_es.dart';
import 'alimento.dart';

/// Registros del día: comidas, agua y peso (tablas `nutri_registros`,
/// `nutri_agua`, `nutri_peso`). La base guarda instantes en UTC; el día se
/// corta en hora de Lima.

double _num(dynamic v) => v == null ? 0 : (v as num).toDouble();

enum Comida {
  desayuno('desayuno', 'Desayuno'),
  almuerzo('almuerzo', 'Almuerzo'),
  cena('cena', 'Cena'),
  snack('snack', 'Snacks');

  const Comida(this.valor, this.etiqueta);
  final String valor;
  final String etiqueta;

  static Comida desdeValor(String v) =>
      Comida.values.firstWhere((c) => c.valor == v, orElse: () => Comida.snack);
}

/// La comida que toca según la hora de Lima: antes de las 11 desayuno, de
/// 11 a 16 almuerzo, de 18 a 23 cena, y lo demás snack.
Comida comidaPorHora(DateTime paredLima) {
  final h = paredLima.hour;
  if (h >= 4 && h < 11) return Comida.desayuno;
  if (h >= 11 && h < 16) return Comida.almuerzo;
  if (h >= 18 && h < 23) return Comida.cena;
  return Comida.snack;
}

/// El día de Lima `dia` (se usan año, mes y día) como rango de instantes UTC
/// `[desde, hasta)`.
({DateTime desde, DateTime hasta}) rangoDiaLima(DateTime dia) {
  final desde = limaAInstante(DateTime.utc(dia.year, dia.month, dia.day));
  return (desde: desde, hasta: desde.add(const Duration(days: 1)));
}

/// Solo la fecha (sin hora) de un día de Lima.
DateTime soloDia(DateTime d) => DateTime.utc(d.year, d.month, d.day);

class RegistroComida {
  const RegistroComida({
    required this.id,
    required this.comidoEn,
    required this.comida,
    required this.nombre,
    required this.macros,
    this.alimentoId,
    this.porcion = '',
    this.cantidad = 1,
    this.gramos,
  });

  factory RegistroComida.fromJson(Map<String, dynamic> j) => RegistroComida(
        id: j['id'] as String,
        comidoEn: DateTime.parse(j['comido_en'] as String).toUtc(),
        comida: Comida.desdeValor(j['comida'] as String),
        alimentoId: j['alimento_id'] as String?,
        nombre: j['nombre'] as String,
        porcion: (j['porcion'] as String?) ?? '',
        cantidad: _num(j['cantidad']),
        gramos: j['gramos'] == null ? null : _num(j['gramos']),
        macros: Macros(
          kcal: _num(j['kcal']),
          proteina: _num(j['proteina']),
          carbos: _num(j['carbos']),
          grasa: _num(j['grasa']),
        ),
      );

  final String id;

  /// Instante en UTC.
  final DateTime comidoEn;
  final Comida comida;
  final String? alimentoId;
  final String nombre;
  final String porcion;
  final double cantidad;
  final double? gramos;
  final Macros macros;

  /// "1 plato", "1½ plato", "2 × 1 taza".
  String get descripcionPorcion {
    if (porcion.isEmpty) return '';
    if (cantidad == 1) return porcion;
    return '${cantidadLegible(cantidad)} × $porcion';
  }
}

/// ½, 1, 1½, 2 o el número con un decimal.
String cantidadLegible(double c) {
  if (c == 0.5) return '½';
  if (c == 1.5) return '1½';
  if (c == c.roundToDouble()) return c.toInt().toString();
  return c.toStringAsFixed(1);
}

/// La fila para insertar un registro desde el catálogo. Guarda COPIA de las
/// kcal y macros (editar el catálogo no cambia el historial).
Map<String, dynamic> filaRegistroDesdeAlimento({
  required Alimento alimento,
  required Porcion porcion,
  required double cantidad,
  required Comida comida,
  required DateTime comidoEn,
}) {
  final gramos = porcion.gramos * cantidad;
  final m = alimento.macrosPara(gramos);
  return {
    'comido_en': comidoEn.toUtc().toIso8601String(),
    'comida': comida.valor,
    'alimento_id': alimento.id,
    'nombre': alimento.nombre,
    'porcion': porcion.nombre,
    'cantidad': cantidad,
    'gramos': _r1(gramos),
    'kcal': _r1(m.kcal),
    'proteina': _r1(m.proteina),
    'carbos': _r1(m.carbos),
    'grasa': _r1(m.grasa),
  };
}

/// Fila de un registro rápido: solo kcal (y proteína opcional).
Map<String, dynamic> filaRegistroRapido({
  required String nombre,
  required double kcal,
  double proteina = 0,
  required Comida comida,
  required DateTime comidoEn,
}) =>
    {
      'comido_en': comidoEn.toUtc().toIso8601String(),
      'comida': comida.valor,
      'nombre': nombre.trim().isEmpty ? 'Registro rápido' : nombre.trim(),
      'kcal': _r1(kcal),
      'proteina': _r1(proteina),
    };

/// La fila de un registro existente (para "Deshacer" un borrado: se vuelve a
/// insertar igual, con su mismo id).
Map<String, dynamic> filaDeRegistro(RegistroComida r) => {
      'id': r.id,
      'comido_en': r.comidoEn.toUtc().toIso8601String(),
      'comida': r.comida.valor,
      'alimento_id': r.alimentoId,
      'nombre': r.nombre,
      'porcion': r.porcion,
      'cantidad': r.cantidad,
      'gramos': r.gramos,
      'kcal': r.macros.kcal,
      'proteina': r.macros.proteina,
      'carbos': r.macros.carbos,
      'grasa': r.macros.grasa,
    };

/// El instante en que se registra una comida en el día [dia] de Lima: si es
/// hoy, ahora; si es otro día, a una hora típica de esa comida.
DateTime instanteParaRegistro(Comida c, DateTime dia, DateTime ahoraUtc) {
  final hoy = ahoraLima(ahoraUtc);
  if (hoy.year == dia.year && hoy.month == dia.month && hoy.day == dia.day) {
    return ahoraUtc.toUtc();
  }
  final hora = switch (c) {
    Comida.desayuno => 8,
    Comida.almuerzo => 13,
    Comida.cena => 20,
    Comida.snack => 17,
  };
  return limaAInstante(DateTime.utc(dia.year, dia.month, dia.day, hora));
}

double _r1(double v) => (v * 10).roundToDouble() / 10;

class RegistroAgua {
  const RegistroAgua(
      {required this.id, required this.registradoEn, required this.ml});

  factory RegistroAgua.fromJson(Map<String, dynamic> j) => RegistroAgua(
        id: j['id'] as String,
        registradoEn: DateTime.parse(j['registrado_en'] as String).toUtc(),
        ml: (j['ml'] as num).toInt(),
      );

  final String id;
  final DateTime registradoEn;
  final int ml;
}

class RegistroPeso {
  const RegistroPeso({required this.fecha, required this.kg});

  factory RegistroPeso.fromJson(Map<String, dynamic> j) => RegistroPeso(
        fecha: DateTime.parse(j['fecha'] as String),
        kg: _num(j['kg']),
      );

  /// Fecha de Lima (sin hora).
  final DateTime fecha;
  final double kg;
}

/// `yyyy-MM-dd` de un día.
String fechaIso(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';
