import 'alimento.dart';
import 'registro.dart';

/// Comidas guardadas ("Mi desayuno de siempre") y copias de un día a otro
/// (fase N2). Tablas `nutri_guardadas` y `nutri_guardada_items` (0059).

double _num(dynamic v) => v == null ? 0 : (v as num).toDouble();

class ItemGuardado {
  const ItemGuardado({
    required this.nombre,
    required this.macros,
    this.alimentoId,
    this.porcion = '',
    this.cantidad = 1,
    this.gramos,
  });

  factory ItemGuardado.fromJson(Map<String, dynamic> j) => ItemGuardado(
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

  final String? alimentoId;
  final String nombre;
  final String porcion;
  final double cantidad;
  final double? gramos;
  final Macros macros;
}

class ComidaGuardada {
  const ComidaGuardada({
    required this.id,
    required this.nombre,
    required this.comida,
    required this.items,
    this.usos = 0,
  });

  /// Fila con los ítems embebidos (`select('*, nutri_guardada_items(*)')`).
  factory ComidaGuardada.fromJson(Map<String, dynamic> j) {
    final filas =
        ((j['nutri_guardada_items'] as List?) ?? const [])
            .cast<Map<String, dynamic>>()
            .toList()
          ..sort(
            (a, b) => ((a['orden'] as num?) ?? 0).compareTo(
              (b['orden'] as num?) ?? 0,
            ),
          );
    return ComidaGuardada(
      id: j['id'] as String,
      nombre: j['nombre'] as String,
      comida: Comida.desdeValor(j['comida'] as String),
      usos: (j['usos'] as num?)?.toInt() ?? 0,
      items: filas.map(ItemGuardado.fromJson).toList(),
    );
  }

  final String id;
  final String nombre;
  final Comida comida;
  final int usos;
  final List<ItemGuardado> items;

  Macros get total => items.fold(Macros.cero, (acc, i) => acc + i.macros);
}

/// Ítems de una comida guardada a partir de lo que registraste.
List<Map<String, dynamic>> filasItemsDesdeRegistros(
  String guardadaId,
  List<RegistroComida> registros,
) => [
  for (var i = 0; i < registros.length; i++)
    {
      'guardada_id': guardadaId,
      'alimento_id': registros[i].alimentoId,
      'nombre': registros[i].nombre,
      'porcion': registros[i].porcion,
      'cantidad': registros[i].cantidad,
      'gramos': registros[i].gramos,
      'kcal': registros[i].macros.kcal,
      'proteina': registros[i].macros.proteina,
      'carbos': registros[i].macros.carbos,
      'grasa': registros[i].macros.grasa,
      'orden': i,
    },
];

Map<String, dynamic> _filaCopia({
  required String? alimentoId,
  required String nombre,
  required String porcion,
  required double cantidad,
  required double? gramos,
  required Macros m,
  required Comida comida,
  required DateTime comidoEn,
}) => {
  'comido_en': comidoEn.toUtc().toIso8601String(),
  'comida': comida.valor,
  'alimento_id': alimentoId,
  'nombre': nombre,
  'porcion': porcion,
  'cantidad': cantidad,
  'gramos': gramos,
  'kcal': m.kcal,
  'proteina': m.proteina,
  'carbos': m.carbos,
  'grasa': m.grasa,
};

/// Filas para registrar una comida guardada en [comida] a la hora [comidoEn].
List<Map<String, dynamic>> filasRegistroDesdeGuardada(
  ComidaGuardada g, {
  required Comida comida,
  required DateTime comidoEn,
}) => [
  for (final i in g.items)
    _filaCopia(
      alimentoId: i.alimentoId,
      nombre: i.nombre,
      porcion: i.porcion,
      cantidad: i.cantidad,
      gramos: i.gramos,
      m: i.macros,
      comida: comida,
      comidoEn: comidoEn,
    ),
];

/// Filas para copiar registros de otro día ("lo mismo que ayer").
List<Map<String, dynamic>> filasCopiaDeRegistros(
  List<RegistroComida> origen, {
  required Comida comida,
  required DateTime comidoEn,
}) => [
  for (final r in origen)
    _filaCopia(
      alimentoId: r.alimentoId,
      nombre: r.nombre,
      porcion: r.porcion,
      cantidad: r.cantidad,
      gramos: r.gramos,
      m: r.macros,
      comida: comida,
      comidoEn: comidoEn,
    ),
];
