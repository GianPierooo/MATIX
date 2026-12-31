/// Qué comer ahora: combinaciones peruanas sencillas armadas con el catálogo.
///
/// Las kcal y la proteína salen SIEMPRE del catálogo (no hay cifras aquí).
/// El orden depende de lo que falta hoy, de si entrenaste, del bolsillo, de
/// lo que comiste estos días y de lo que aceptas o pasas (por conteo). Sin
/// IA, puro y en hora de pared de Lima.
library;

import 'alimento.dart';
import 'perfil.dart';
import 'registro.dart';

enum Momento {
  desayuno('Desayuno', 'tu desayuno', Comida.desayuno, 0.25),
  almuerzo('Almuerzo', 'tu almuerzo', Comida.almuerzo, 0.32),
  cena('Cena', 'tu cena', Comida.cena, 0.25),
  antes('Antes de entrenar', 'antes de entrenar', Comida.snack, 0.06),
  despues('Después de entrenar', 'después de entrenar', Comida.snack, 0.16);

  const Momento(this.etiqueta, this.para, this.comida, this.parte);
  final String etiqueta;
  final String para;
  final Comida comida;

  /// Parte de las kcal del día que suele tocarle.
  final double parte;
}

class Combo {
  const Combo(
    this.clave,
    this.titulo,
    this.momentos,
    this.partes, {
    this.economica = false,
  });

  /// No cambia nunca: con ella se guardan tus gustos.
  final String clave;
  final String titulo;
  final Set<Momento> momentos;

  /// Nombre exacto del catálogo y cuántas porciones (la primera).
  final List<(String, double)> partes;

  /// Hecha con cosas que suelen ser baratas (huevo, avena, menestras,
  /// conservas, vísceras). Es una marca, no un precio.
  final bool economica;
}

const _d = {Momento.desayuno};
const _a = {Momento.almuerzo};
const _c = {Momento.cena};
const _pre = {Momento.antes};
const _post = {Momento.despues};

const combos = <Combo>[
  Combo('avena-platano', 'Avena con leche y plátano', _d, [
    ('Avena en hojuelas', 1),
    ('Leche entera', 1),
    ('Plátano de seda', 1),
  ], economica: true),
  Combo('avena-huevos', 'Avena con leche y dos huevos', _d, [
    ('Avena en hojuelas', 1),
    ('Leche entera', 1),
    ('Huevo', 2),
  ], economica: true),
  Combo('pan-huevo', 'Dos panes con huevo y plátano', _d, [
    ('Pan francés', 2),
    ('Huevo', 2),
    ('Plátano de seda', 1),
  ], economica: true),
  Combo('pan-queso', 'Pan con queso fresco y leche', _d, [
    ('Pan francés', 2),
    ('Queso fresco', 2),
    ('Leche entera', 1),
  ]),
  Combo('pan-palta', 'Pan con palta y huevo', _d, [
    ('Pan francés', 2),
    ('Palta', 1),
    ('Huevo', 2),
  ]),
  Combo('camote-huevo', 'Camote con huevos y leche', _d, [
    ('Camote sancochado', 1),
    ('Huevo', 2),
    ('Leche entera', 1),
  ], economica: true),
  Combo('lentejas-huevo', 'Lentejas con arroz y huevo', _a, [
    ('Lentejas con arroz', 1),
    ('Huevo', 1),
    ('Ensalada mixta', 1),
  ], economica: true),
  Combo('frejoles-huevo', 'Frejoles con arroz y huevo', _a, [
    ('Frejoles con arroz', 1),
    ('Huevo', 1),
    ('Ensalada mixta', 1),
  ], economica: true),
  Combo('menu', 'Menú del día con ensalada', _a, [
    ('Menú típico (segundo con arroz)', 1),
    ('Ensalada mixta', 1),
  ], economica: true),
  Combo('estofado', 'Estofado de pollo con arroz', _a, [
    ('Estofado de pollo con arroz', 1),
    ('Ensalada mixta', 1),
  ]),
  Combo('seco', 'Seco de pollo con arroz', _a, [
    ('Seco de pollo con arroz', 1),
    ('Ensalada mixta', 1),
  ]),
  Combo('atun-arroz', 'Arroz con atún y ensalada', _a, [
    ('Atún en agua', 1),
    ('Arroz blanco cocido', 2),
    ('Ensalada mixta', 1),
  ], economica: true),
  Combo('higado-arroz', 'Hígado con arroz y ensalada', _a, [
    ('Hígado de res cocido', 1),
    ('Arroz blanco cocido', 2),
    ('Ensalada mixta', 1),
  ], economica: true),
  Combo('pescado-arroz', 'Pescado con arroz y camote', _a, [
    ('Pescado cocido', 1),
    ('Arroz blanco cocido', 1),
    ('Camote sancochado', 1),
  ], economica: true),
  Combo('tallarin', 'Tallarín saltado de pollo', _a, [
    ('Tallarín saltado de pollo', 1),
    ('Ensalada mixta', 1),
  ]),
  Combo('sopa-huevo', 'Sopa de pollo con papa y huevo', _c, [
    ('Sopa de pollo', 1),
    ('Papa sancochada', 1),
    ('Huevo', 1),
  ], economica: true),
  Combo('huevos-verduras', 'Huevos con verduras y pan', _c, [
    ('Huevo', 3),
    ('Verduras salteadas', 1),
    ('Pan francés', 2),
  ], economica: true),
  Combo('atun-papa', 'Atún con papas y ensalada', _c, [
    ('Atún en agua', 1),
    ('Papa sancochada', 2),
    ('Ensalada mixta', 1),
  ], economica: true),
  Combo('lentejas-solas', 'Lentejas con dos huevos', _c, [
    ('Lentejas cocidas', 1),
    ('Huevo', 2),
    ('Ensalada mixta', 1),
  ], economica: true),
  Combo('pollo-camote', 'Pollo con camote y ensalada', _c, [
    ('Pechuga de pollo cocida', 1),
    ('Camote sancochado', 2),
    ('Ensalada mixta', 1),
  ]),
  Combo('platano', 'Un plátano', _pre, [
    ('Plátano de seda', 1),
  ], economica: true),
  Combo('pan-mermelada', 'Un pan con mermelada', _pre, [
    ('Pan francés', 1),
    ('Mermelada', 1),
  ], economica: true),
  Combo('camote', 'Un camote sancochado', _pre, [
    ('Camote sancochado', 1),
  ], economica: true),
  Combo('mandarinas', 'Dos mandarinas', _pre, [
    ('Mandarina', 2),
  ], economica: true),
  Combo('leche-platano-huevo', 'Leche, plátano y dos huevos', _post, [
    ('Leche entera', 1),
    ('Plátano de seda', 1),
    ('Huevo', 2),
  ], economica: true),
  Combo('batido-huevo', 'Batido de avena y un huevo', _post, [
    ('Batido de avena con plátano y leche', 1),
    ('Huevo', 1),
  ], economica: true),
  Combo('pan-atun', 'Dos panes con atún', _post, [
    ('Pan francés', 2),
    ('Atún en agua', 1),
  ], economica: true),
  Combo('yogur-pan-huevo', 'Yogur y pan con dos huevos', _post, [
    ('Yogur bebible', 1),
    ('Pan francés', 1),
    ('Huevo', 2),
  ]),
];

/// Cuántas veces aceptaste o pasaste una sugerencia.
class Gusto {
  const Gusto({this.aceptadas = 0, this.descartadas = 0});
  final int aceptadas;
  final int descartadas;
}

class ParteComida {
  const ParteComida(this.alimento, this.porcion, this.cantidad);
  final Alimento alimento;
  final Porcion porcion;
  final double cantidad;

  Macros get macros => alimento.macrosPara(porcion.gramos * cantidad);
}

class Recomendacion {
  const Recomendacion({
    required this.combo,
    required this.momento,
    required this.partes,
    required this.porQue,
  });
  final Combo combo;
  final Momento momento;
  final List<ParteComida> partes;

  /// Una línea: por qué esta.
  final String porQue;

  Macros get macros => partes.fold(Macros.cero, (s, p) => s + p.macros);

  /// "1 plato de lentejas con arroz, 1 huevo y 1 plato de ensalada mixta".
  String get detalle {
    final xs = [for (final p in partes) _texto(p)];
    return xs.length < 2
        ? xs.join()
        : '${xs.sublist(0, xs.length - 1).join(', ')} y ${xs.last}';
  }

  List<Map<String, dynamic>> filas(DateTime comidoEn) => [
    for (final p in partes)
      filaRegistroDesdeAlimento(
        alimento: p.alimento,
        porcion: p.porcion,
        cantidad: p.cantidad,
        comida: momento.comida,
        comidoEn: comidoEn,
      ),
  ];
}

String _texto(ParteComida p) {
  final nombre = p.alimento.nombre.toLowerCase().split(' (').first;
  final m = RegExp(r'^1 (.+)$').firstMatch(p.porcion.nombre);
  if (m == null) {
    final v = p.cantidad == 1 ? '' : '${cantidadLegible(p.cantidad)} × ';
    return '$v${p.porcion.nombre} de $nombre';
  }
  final n = cantidadLegible(p.cantidad);
  final unidad = m.group(1)!;
  if (unidad == 'unidad') {
    if (p.cantidad == 1) return '1 $nombre';
    // "camotes sancochados", pero "plátanos de seda".
    final ps = nombre.split(' ');
    final corte = ps.contains('de') ? ps.indexOf('de') : ps.length;
    return '$n ${[...ps.take(corte).map(_plural), ...ps.skip(corte)].join(' ')}';
  }
  return '$n ${p.cantidad == 1 ? unidad : _plural(unidad)} de $nombre';
}

String _plural(String s) {
  if (s.endsWith('pan')) return '${s}es';
  if (s.endsWith('és')) return '${s.substring(0, s.length - 2)}eses';
  return RegExp(r'[aeiouáéíóú]$').hasMatch(s) ? '${s}s' : '${s}es';
}

/// El momento que toca según la hora, lo ya registrado y el entreno. `null`:
/// ya registraste todo lo de esta hora.
Momento? momentoAhora({
  required DateTime ahora,
  required Set<Comida> registradas,
  bool entreno = false,
  bool entrenara = false,
}) {
  final snack = registradas.contains(Comida.snack);
  if (entreno && !snack && ahora.hour >= 5 && ahora.hour < 22) {
    // Si justo toca una comida fuerte, esa ya repone.
    final toca = comidaPorHora(ahora);
    if (toca == Comida.snack || registradas.contains(toca)) {
      return Momento.despues;
    }
  }
  final orden = switch (ahora.hour) {
    < 4 => const <Momento>[],
    < 11 => const [Momento.desayuno, Momento.almuerzo],
    < 16 => const [Momento.almuerzo, Momento.cena],
    _ => const [Momento.cena],
  };
  if (ahora.hour >= 16 && ahora.hour < 18 && entrenara && !entreno && !snack) {
    return Momento.antes;
  }
  for (final m in orden) {
    if (!registradas.contains(m.comida)) return m;
  }
  return null;
}

/// Las opciones de [momento], de la que más conviene a la que menos.
/// [pasadas]: las que hoy ya pasaste con "Dame otra"; van al final, en el
/// orden en que las pasaste, para que la vuelta no se quede sin nada.
List<Recomendacion> recomendar({
  required Momento momento,
  required List<Alimento> catalogo,
  required MetasNutricion metas,
  required Macros comido,
  Map<String, Gusto> gustos = const {},
  List<RegistroComida> recientes = const [],
  List<String> pasadas = const [],
  bool entreno = false,
}) {
  final porNombre = {for (final a in catalogo) a.nombre: a};
  final faltaKcal = (metas.kcal - comido.kcal).clamp(0, 99999).toDouble();
  final faltaProt = (metas.proteina - comido.proteina).clamp(0, 999).toDouble();
  // Lo que suele tocarle a esta comida, sin pasarse de lo que queda hoy.
  final normal = metas.kcal * momento.parte;
  final meta = faltaKcal < normal
      ? faltaKcal.clamp(normal * 0.5, normal)
      : normal;
  final platos = {for (final r in recientes) r.nombre};

  final xs = <(double, Recomendacion)>[];
  for (final c in combos) {
    if (!c.momentos.contains(momento)) continue;
    // Si borraste algo del catálogo, esa combinación no sale.
    if (c.partes.any((p) => porNombre[p.$1] == null)) continue;
    final partes = [
      for (final (nombre, n) in c.partes)
        ParteComida(
          porNombre[nombre]!,
          porNombre[nombre]!.porcionPorDefecto,
          n,
        ),
    ];
    final m = partes.fold(Macros.cero, (s, p) => s + p.macros);
    final g = gustos[c.clave] ?? const Gusto();
    var puntos = 1 - ((m.kcal - meta).abs() / meta).clamp(0.0, 1.0);
    if (momento != Momento.antes) {
      // La proteína pesa más cuanto más te falta.
      final buscada = (metas.proteina * momento.parte).clamp(15, 40);
      final peso = faltaProt <= 0 ? 0.2 : 0.6;
      puntos += (m.proteina / buscada).clamp(0.0, 1.2) * peso;
    }
    if (c.economica) puntos += 0.35;
    puntos += (g.aceptadas * 0.12).clamp(0.0, 0.5);
    puntos -= (g.descartadas * 0.10).clamp(0.0, 0.9);
    // Que no salga lo mismo de estos días.
    if (platos.contains(c.partes.first.$1)) puntos -= 0.3;
    xs.add((
      puntos,
      Recomendacion(
        combo: c,
        momento: momento,
        partes: partes,
        porQue: _porQue(c, momento, m, g, faltaProt, entreno),
      ),
    ));
  }
  int vuelta(Recomendacion r) => pasadas.lastIndexOf(r.combo.clave);
  xs.sort((a, b) {
    final v = vuelta(a.$2).compareTo(vuelta(b.$2));
    if (v != 0) return v;
    final p = b.$1.compareTo(a.$1);
    return p != 0 ? p : a.$2.combo.clave.compareTo(b.$2.combo.clave);
  });
  return [for (final x in xs) x.$2];
}

String _porQue(
  Combo c,
  Momento momento,
  Macros m,
  Gusto g,
  double faltaProt,
  bool entreno,
) {
  final eco = c.economica ? 'Suele salir barata' : null;
  if (momento == Momento.antes) {
    return 'Ligero y con energía rápida. Déjale un rato antes de salir.';
  }
  if (g.aceptadas >= 2 && g.aceptadas > g.descartadas) {
    return 'De las que más eliges: ya van ${g.aceptadas} veces.';
  }
  if (momento == Momento.despues && entreno) {
    return 'Ya entrenaste: proteína y carbohidratos para recuperar.';
  }
  if (faltaProt >= 1) {
    final aporta =
        'cubre ${m.proteina.round()} de los ${faltaProt.round()} g '
        'de proteína que te faltan hoy';
    return eco == null
        ? '${aporta[0].toUpperCase()}${aporta.substring(1)}.'
        : '$eco y $aporta.';
  }
  return eco == null
      ? 'Ya llegaste a tu proteína: esta completa el día.'
      : '$eco y ya llegaste a tu proteína de hoy.';
}
