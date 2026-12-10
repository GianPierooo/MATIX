import 'alimento.dart';
import 'busqueda.dart';
import 'guardada.dart';
import 'perfil.dart';
import 'registro.dart';

/// Plan de comidas semanal (docs/Nutricion.md, fase N3), armado por REGLAS
/// desde el catálogo, sin IA:
/// - reparte las kcal del día: desayuno 25 %, almuerzo 35 %, cena 25 %,
///   snack 15 %;
/// - cada comida sigue la guía del plato (proteína en todas, verduras en
///   almuerzo y cena, fruta en desayuno y snack);
/// - elige primero lo que más sueles comer y va rotando;
/// - no repite el mismo almuerzo dos días seguidos y pone como mucho un
///   plato frito por semana; nada ultraprocesado.
/// La cantidad del alimento base (el plato o el carbo) se ajusta en pasos de
/// media porción para acercarse a la meta de esa comida.

/// Para qué está cada alimento en la comida: sirve para "Cambiar por otro".
enum RolPlan {
  base('base'),
  proteina('proteina'),
  carbo('carbo'),
  plato('plato'),
  verdura('verdura'),
  fruta('fruta'),
  extra('extra');

  const RolPlan(this.valor);
  final String valor;

  static RolPlan desdeValor(String v) =>
      values.firstWhere((r) => r.valor == v, orElse: () => RolPlan.extra);
}

const repartoKcal = {
  Comida.desayuno: 0.25,
  Comida.almuerzo: 0.35,
  Comida.cena: 0.25,
  Comida.snack: 0.15,
};

class ItemPlan {
  const ItemPlan({
    required this.id,
    required this.fecha,
    required this.comida,
    required this.rol,
    required this.nombre,
    required this.macros,
    this.alimentoId,
    this.porcion = '',
    this.cantidad = 1,
    this.gramos,
    this.orden = 0,
    this.hecho = false,
    this.registroId,
  });

  factory ItemPlan.fromJson(Map<String, dynamic> j) {
    double n(Object? v) => v == null ? 0 : (v as num).toDouble();
    return ItemPlan(
      id: j['id'] as String,
      fecha: soloDia(DateTime.parse(j['fecha'] as String)),
      comida: Comida.desdeValor(j['comida'] as String),
      rol: RolPlan.desdeValor((j['rol'] as String?) ?? ''),
      alimentoId: j['alimento_id'] as String?,
      nombre: j['nombre'] as String,
      porcion: (j['porcion'] as String?) ?? '',
      cantidad: n(j['cantidad']),
      gramos: j['gramos'] == null ? null : n(j['gramos']),
      macros: Macros(
        kcal: n(j['kcal']),
        proteina: n(j['proteina']),
        carbos: n(j['carbos']),
        grasa: n(j['grasa']),
      ),
      orden: (j['orden'] as num?)?.toInt() ?? 0,
      hecho: (j['hecho'] as bool?) ?? false,
      registroId: j['registro_id'] as String?,
    );
  }

  final String id;

  /// Día de Lima (sin hora).
  final DateTime fecha;
  final Comida comida;
  final RolPlan rol;
  final String? alimentoId;
  final String nombre;
  final String porcion;
  final double cantidad;
  final double? gramos;
  final Macros macros;
  final int orden;
  final bool hecho;
  final String? registroId;

  /// "2 x 1 unidad", "1 plato".
  String get descripcionPorcion => porcion.isEmpty
      ? ''
      : cantidad == 1
      ? porcion
      : '${cantidadLegible(cantidad)} x $porcion';
}

/// Una fila lista para insertar en nutri_plan.
Map<String, dynamic> filaPlan({
  required DateTime fecha,
  required Comida comida,
  required RolPlan rol,
  required Alimento alimento,
  required Porcion porcion,
  required double cantidad,
  int orden = 0,
}) {
  final gramos = porcion.gramos * cantidad;
  final m = alimento.macrosPara(gramos);
  double r2(double v) => (v * 100).round() / 100;
  return {
    'fecha': fechaIso(fecha),
    'comida': comida.valor,
    'rol': rol.valor,
    'alimento_id': alimento.id,
    'nombre': alimento.nombre,
    'porcion': porcion.nombre,
    'cantidad': cantidad,
    'gramos': r2(gramos),
    'kcal': r2(m.kcal),
    'proteina': r2(m.proteina),
    'carbos': r2(m.carbos),
    'grasa': r2(m.grasa),
    'orden': orden,
  };
}

/// Filas de registro para lo que el plan tiene en una comida (copia de
/// macros, como las comidas guardadas).
List<Map<String, dynamic>> filasRegistroDesdePlan(
  List<ItemPlan> items, {
  required DateTime comidoEn,
}) => [
  for (final i in items)
    filaCopia(
      alimentoId: i.alimentoId,
      nombre: i.nombre,
      porcion: i.porcion,
      cantidad: i.cantidad,
      gramos: i.gramos,
      m: i.macros,
      comida: i.comida,
      comidoEn: comidoEn,
    ),
];

/// Lunes de la semana de [dia] (día de Lima sin hora).
DateTime lunesDe(DateTime dia) =>
    soloDia(dia).subtract(Duration(days: dia.weekday - 1));

// ── Candidatos por rol ─────────────────────────────────────────────────────

const _desayunoBase = ['Pan francés', 'Pan integral', 'Avena en hojuelas'];
const _desayunoProteina = ['Huevo', 'Queso fresco', 'Yogur griego natural'];
const _cenaProteina = [
  'Pechuga de pollo cocida',
  'Pescado cocido',
  'Carne de res cocida',
  'Atún en agua',
];
const _carbos = [
  'Arroz blanco cocido',
  'Papa sancochada',
  'Camote sancochado',
  'Quinua cocida',
  'Fideos cocidos',
  'Arroz integral cocido',
];
const _snackProteina = ['Yogur griego natural', 'Maní tostado'];

/// Cuánto se ha registrado cada alimento (para preferir lo que comes).
Map<String, int> frecuencias(List<RegistroComida> historial) {
  final f = <String, int>{};
  for (final r in historial) {
    final id = r.alimentoId;
    if (id != null) f[id] = (f[id] ?? 0) + 1;
  }
  return f;
}

/// Los candidatos que existen en el catálogo, los más comidos primero (y
/// luego en el orden de la lista para que sea estable).
List<Alimento> _porNombre(
  List<String> nombres,
  Map<String, Alimento> porNombre,
  Map<String, int> frec,
) {
  final out = [for (final n in nombres) ?porNombre[normalizar(n)]];
  return _ordenar(out, frec);
}

List<Alimento> _ordenar(List<Alimento> l, Map<String, int> frec) {
  final idx = {for (var i = 0; i < l.length; i++) l[i].id: i};
  return [...l]..sort((a, b) {
    final c = (frec[b.id] ?? 0).compareTo(frec[a.id] ?? 0);
    return c != 0 ? c : idx[a.id]!.compareTo(idx[b.id]!);
  });
}

/// Todos los candidatos de un rol en una comida (los platos y la verdura
/// salen por etiqueta, así entran los que agregues al catálogo).
List<Alimento> candidatosPara(
  Comida comida,
  RolPlan rol,
  List<Alimento> catalogo,
  Map<String, int> frec,
) {
  final porNombre = {for (final a in catalogo) normalizar(a.nombre): a};
  bool tiene(Alimento a, String e) => a.etiquetas.contains(e);
  return switch ((comida, rol)) {
    (Comida.desayuno, RolPlan.base) => _porNombre(
      _desayunoBase,
      porNombre,
      frec,
    ),
    (Comida.desayuno, RolPlan.proteina) => _porNombre(
      _desayunoProteina,
      porNombre,
      frec,
    ),
    (Comida.snack, RolPlan.proteina) => _porNombre(
      _snackProteina,
      porNombre,
      frec,
    ),
    (_, RolPlan.proteina) => _porNombre(_cenaProteina, porNombre, frec),
    (_, RolPlan.carbo) => _porNombre(_carbos, porNombre, frec),
    (_, RolPlan.fruta) => _ordenar(
      catalogo.where((a) => tiene(a, 'fruta')).toList(),
      frec,
    ),
    (_, RolPlan.verdura) => _ordenar(
      catalogo.where((a) => tiene(a, 'verduras')).toList(),
      frec,
    ),
    (_, RolPlan.plato) => _ordenar(
      catalogo
          .where(
            (a) =>
                tiene(a, 'plato') &&
                !tiene(a, 'ultraprocesado') &&
                a.macrosPara(a.porcionPorDefecto.gramos).kcal >= 350,
          )
          .toList(),
      frec,
    ),
    _ => const [],
  };
}

/// Qué roles lleva cada comida, en orden. El primero es el que se ajusta.
List<RolPlan> rolesDe(Comida c) => switch (c) {
  Comida.desayuno => const [RolPlan.base, RolPlan.proteina, RolPlan.fruta],
  Comida.almuerzo => const [RolPlan.plato, RolPlan.verdura],
  Comida.cena => const [RolPlan.carbo, RolPlan.proteina, RolPlan.verdura],
  Comida.snack => const [RolPlan.proteina, RolPlan.fruta],
};

/// Cantidad fija de los roles que no se ajustan (porción por defecto).
double _cantidadFija(Comida c, RolPlan r, Alimento a) => switch ((c, r)) {
  (Comida.desayuno, RolPlan.proteina) when a.nombre == 'Huevo' => 2,
  _ => 1,
};

/// Media porción más cercana para llegar a [kcalObjetivo] con [a].
double cantidadPara(Alimento a, double kcalObjetivo) {
  final kcalPorcion = a.macrosPara(a.porcionPorDefecto.gramos).kcal;
  if (kcalPorcion <= 0) return 1;
  final c = (kcalObjetivo / kcalPorcion * 2).round() / 2;
  return c.clamp(0.5, 3).toDouble();
}

/// Arma la semana que empieza en [lunes]. Devuelve filas para nutri_plan.
/// [desde] permite armar solo de ese día en adelante (los días pasados de la
/// semana no se tocan).
List<Map<String, dynamic>> generarPlan({
  required DateTime lunes,
  required List<Alimento> catalogo,
  required MetasNutricion metas,
  List<RegistroComida> historial = const [],
  DateTime? desde,
}) {
  final frec = frecuencias(historial);
  final filas = <Map<String, dynamic>>[];
  String? almuerzoAyer;
  var fritos = 0;
  for (var d = 0; d < 7; d++) {
    final fecha = soloDia(lunes).add(Duration(days: d));
    final saltar = desde != null && fecha.isBefore(soloDia(desde));
    for (final comida in Comida.values) {
      final objetivo = metas.kcal * repartoKcal[comida]!;
      final elegidos = <(RolPlan, Alimento, double)>[];
      final roles = rolesDe(comida);
      for (final rol in roles) {
        final cands = candidatosPara(
          comida,
          rol,
          catalogo,
          frec,
        ).where((a) => !elegidos.any((e) => e.$2.id == a.id)).toList();
        if (cands.isEmpty) continue;
        // Rota entre los 4 que más comes (o los que haya).
        final top = cands.take(4).toList();
        var a = top[(d + comida.index) % top.length];
        if (rol == RolPlan.plato) {
          final validos = top
              .where(
                (p) =>
                    p.id != almuerzoAyer &&
                    (!p.etiquetas.contains('frito') || fritos == 0),
              )
              .toList();
          if (validos.isNotEmpty) a = validos[d % validos.length];
          if (a.etiquetas.contains('frito')) fritos++;
          almuerzoAyer = a.id;
        }
        elegidos.add((rol, a, _cantidadFija(comida, rol, a)));
      }
      if (elegidos.isEmpty || saltar) continue;
      // Ajusta el primero (plato o carbo) a lo que falta para la meta.
      final fijas = elegidos
          .skip(1)
          .fold<double>(
            0,
            (acc, e) =>
                acc +
                e.$2.macrosPara(e.$2.porcionPorDefecto.gramos * e.$3).kcal,
          );
      final base = elegidos.first;
      final cant = cantidadPara(base.$2, objetivo - fijas);
      elegidos[0] = (base.$1, base.$2, cant);
      for (var i = 0; i < elegidos.length; i++) {
        final (rol, a, c) = elegidos[i];
        filas.add(
          filaPlan(
            fecha: fecha,
            comida: comida,
            rol: rol,
            alimento: a,
            porcion: a.porcionPorDefecto,
            cantidad: c,
            orden: i,
          ),
        );
      }
    }
  }
  return filas;
}

/// El reemplazo de [item] al tocar "Cambiar por otro": el siguiente candidato
/// de su rol que no esté ya en esa comida, con la cantidad que más se acerca
/// a las mismas kcal. null si no hay otro.
Map<String, dynamic>? reemplazoDe(
  ItemPlan item,
  List<ItemPlan> mismaComida,
  List<Alimento> catalogo,
  List<RegistroComida> historial,
) {
  final cands = candidatosPara(
    item.comida,
    item.rol,
    catalogo,
    frecuencias(historial),
  );
  if (cands.isEmpty) return null;
  final usados = {for (final i in mismaComida) i.alimentoId};
  final actual = cands.indexWhere((a) => a.id == item.alimentoId);
  for (var k = 1; k <= cands.length; k++) {
    final a = cands[(actual + k) % cands.length];
    if (a.id == item.alimentoId || usados.contains(a.id)) continue;
    final ajusta =
        item.rol == RolPlan.plato ||
        item.rol == RolPlan.carbo ||
        item.rol == RolPlan.base;
    return filaPlan(
      fecha: item.fecha,
      comida: item.comida,
      rol: item.rol,
      alimento: a,
      porcion: a.porcionPorDefecto,
      cantidad: ajusta
          ? cantidadPara(a, item.macros.kcal)
          : _cantidadFija(item.comida, item.rol, a),
      orden: item.orden,
    );
  }
  return null;
}

/// La próxima comida del plan de hoy que aún no registras (para Inicio).
({Comida comida, List<ItemPlan> items})? proximaDelPlan(
  List<ItemPlan> deHoy,
  DateTime ahoraLimaHora,
) {
  final actual = comidaPorHora(ahoraLimaHora);
  const orden = [Comida.desayuno, Comida.almuerzo, Comida.snack, Comida.cena];
  final desdeIdx = orden.indexOf(actual);
  for (final c in orden.skip(desdeIdx < 0 ? 0 : desdeIdx)) {
    final items = deHoy.where((i) => i.comida == c && !i.hecho).toList();
    if (items.isNotEmpty) return (comida: c, items: items);
  }
  return null;
}
