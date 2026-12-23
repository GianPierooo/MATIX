import '../../../core/comandos/fechas_es.dart';
import 'alimento.dart';
import 'busqueda.dart';
import 'registro.dart';

/// Ruta rápida de Nutrición para el chat de Matix, SIN IA (fase N2).
///
/// Entiende frases cortas, por texto o por voz:
/// - comer: "desayuné 2 panes con palta", "almorcé lomo saltado", "me comí
///   una manzana", "cené lo mismo que ayer";
/// - agua: "tomé 2 vasos de agua", "agua 500", "un vaso de agua";
/// - peso: "peso 63,5", "hoy pesé 63 y medio";
/// - consulta: "cuánto llevo hoy", "cómo voy con la comida".
/// Si no es de nutrición devuelve null y el chat sigue con lo suyo.

sealed class OrdenNutricion {
  const OrdenNutricion();
}

/// Un alimento dicho en la frase: "2 panes" → (consulta "pan", cantidad 2).
class ItemDicho {
  const ItemDicho(this.consulta, {this.cantidad = 1, this.unidad});
  final String consulta;
  final double cantidad;

  /// "plato", "taza", "vaso"... si se dijo.
  final String? unidad;

  @override
  String toString() => 'ItemDicho($consulta, $cantidad, $unidad)';
}

class OrdenComer extends OrdenNutricion {
  const OrdenComer({
    required this.items,
    this.comida,
    this.mismoQueAyer = false,
    this.texto = '',
  });

  /// null = según la hora.
  final Comida? comida;
  final List<ItemDicho> items;
  final bool mismoQueAyer;

  /// Lo que se dijo tras el verbo (para repreguntar).
  final String texto;
}

class OrdenAgua extends OrdenNutricion {
  const OrdenAgua({this.ml, this.vasos});
  final int? ml;
  final double? vasos;
}

class OrdenPeso extends OrdenNutricion {
  const OrdenPeso(this.kg);
  final double kg;
}

class OrdenConsulta extends OrdenNutricion {
  const OrdenConsulta();
}

/// Minúsculas y sin tildes. La coma decimal ("63,5") pasa a punto; las
/// demás comas separan alimentos (pasan a " y "); el resto de signos se va.
String _n(String s) {
  var t = normFecha(s);
  t = t.replaceAllMapped(RegExp(r'(\d),(\d)'), (m) => '${m[1]}.${m[2]}');
  t = t.replaceAll(',', ' y ');
  t = t.replaceAll(RegExp(r'(?<!\d)\.|\.(?!\d)'), ' ');
  t = t.replaceAll(RegExp(r'[^a-z0-9. ]'), ' ');
  return t.replaceAll(RegExp(r'\s+'), ' ').trim();
}

const Map<String, double> _numeros = {
  'un': 1,
  'una': 1,
  'uno': 1,
  'medio': 0.5,
  'media': 0.5,
  'dos': 2,
  'tres': 3,
  'cuatro': 4,
  'cinco': 5,
  'seis': 6,
  'par': 2,
};

double? _numero(String w) =>
    _numeros[w] ?? double.tryParse(w.replaceAll(',', '.'));

const Map<String, Comida> _verbos = {
  'desayune': Comida.desayuno,
  'almorce': Comida.almuerzo,
  'cene': Comida.cena,
  'merende': Comida.snack,
  'lonchee': Comida.snack,
};

final RegExp _comer = RegExp(
  r'^(?:hoy\s+|ya\s+)?(?:(desayune|almorce|cene|merende|lonchee)|(?:me\s+)?(?:comi|tome|bebi|servi|serve))\b\s*(.*)$',
);

final RegExp _comidaDicha = RegExp(
  r'\b(?:de|en el|en la|para el|al|como)\s+(desayuno|almuerzo|cena|lonche|snack|media manana|merienda)\b',
);

Comida? _comidaDe(String w) => switch (w) {
  'desayuno' => Comida.desayuno,
  'almuerzo' => Comida.almuerzo,
  'cena' => Comida.cena,
  _ => Comida.snack,
};

const _unidades = {
  'plato',
  'platos',
  'taza',
  'tazas',
  'vaso',
  'vasos',
  'unidad',
  'unidades',
  'porcion',
  'porciones',
  'tajada',
  'tajadas',
  'lata',
  'latas',
  'scoop',
  'scoops',
  'cucharada',
  'cucharadas',
  'cda',
  'cdas',
  'punado',
  'punados',
  'cuarto',
  'pote',
  'botella',
  'filete',
  'barra',
  'paquete',
};

String _singular(String w) {
  if (w.length > 4 && w.endsWith('es') && !w.endsWith('ces')) {
    return w.substring(0, w.length - 2);
  }
  if (w.length > 3 && w.endsWith('ces')) {
    return '${w.substring(0, w.length - 3)}z';
  }
  if (w.length > 3 && w.endsWith('s')) return w.substring(0, w.length - 1);
  return w;
}

/// "2 platos de lomo saltado" → ItemDicho("lomo saltado", 2, "plato").
ItemDicho? itemDeTexto(String texto) {
  var palabras = _n(texto).split(' ').where((w) => w.isNotEmpty).toList();
  var cantidad = 1.0;
  String? unidad;
  if (palabras.isNotEmpty) {
    final c = _numero(palabras.first);
    if (c != null) {
      cantidad = c;
      palabras = palabras.sublist(1);
    }
  }
  if (palabras.length >= 2 && palabras[0] == 'y' && palabras[1] == 'medio') {
    cantidad += 0.5;
    palabras = palabras.sublist(2);
  }
  if (palabras.isNotEmpty && _unidades.contains(palabras.first)) {
    unidad = _singular(palabras.first);
    if (unidad == 'cucharada') unidad = 'cda';
    palabras = palabras.sublist(1);
    // "un plato y medio de arroz"
    if (palabras.length >= 2 && palabras[0] == 'y' && palabras[1] == 'medio') {
      cantidad += 0.5;
      palabras = palabras.sublist(2);
    }
    if (palabras.isNotEmpty && palabras.first == 'de') {
      palabras = palabras.sublist(1);
    }
  }
  // "y medio" al final: "un plato y medio de lomo" ya se cubrió; aquí
  // "lomo y medio" no es común. Quitamos artículos sueltos.
  palabras = palabras
      .where(
        (w) =>
            !const {'el', 'la', 'los', 'las', 'mi', 'unos', 'unas'}.contains(w),
      )
      .map(_singularSiPlural)
      .toList();
  if (palabras.isEmpty) return null;
  return ItemDicho(palabras.join(' '), cantidad: cantidad, unidad: unidad);
}

/// Solo singulariza palabras de 4+ letras que no son conectores.
String _singularSiPlural(String w) =>
    const {'con', 'de', 'y', 'a', 'al'}.contains(w) ? w : _singular(w);

final RegExp _peso = RegExp(
  r'^(?:hoy\s+)?(?:mi\s+)?(?:peso|pese|me\s+pese|estoy\s+pesando|peso\s+de\s+hoy)\s*(?:es\s+|de\s+|:\s*)?(\d{2,3}(?:[.,]\d{1,2})?)\s*(?:kg|kilos?)?\s*(y\s+medio)?\s*(?:kg|kilos?)?$',
);

final RegExp _aguaCantidad = RegExp(
  r'^(?:(?:me\s+)?(?:tome|bebi)\s+)?(\S+)\s+(vasos?|litros?|ml|mililitros|botellas?|tazas?)(?:\s+de\s+agua)?$',
);

final RegExp _aguaSola = RegExp(
  r'^(?:(?:me\s+)?(?:tome|bebi)\s+)?agua\s*(\d{2,4})?\s*(?:ml)?$',
);

final List<RegExp> _consultas = [
  RegExp(r'^cuanto\s+(?:llevo|he\s+comido|comi)\b'),
  RegExp(r'^cuantas?\s+(?:calorias|kcal|proteinas?|agua)\b'),
  RegExp(
    r'^como\s+voy\s+(?:hoy\s+)?(?:con\s+)?(?:la\s+|las\s+|el\s+)?(?:comida|calorias|nutricion|proteina|agua|dieta)\b',
  ),
  RegExp(r'^que\s+(?:he\s+)?comi(?:do)?\s+hoy\b'),
  RegExp(r'^(?:mi\s+)?resumen\s+de\s+(?:nutricion|comida|calorias)\b'),
];

/// Detecta una orden de nutrición en [mensaje] o devuelve null.
OrdenNutricion? detectarNutricion(String mensaje) {
  final t = _n(mensaje);
  if (t.isEmpty) return null;

  if (_consultas.any((r) => r.hasMatch(t))) return const OrdenConsulta();

  final p = _peso.firstMatch(t);
  if (p != null) {
    var kg = double.parse(p.group(1)!.replaceAll(',', '.'));
    if (p.group(2) != null) kg += 0.5;
    if (kg > 20 && kg < 400) return OrdenPeso(kg);
    return null;
  }

  final a = _aguaCantidad.firstMatch(t);
  if (a != null) {
    final n = _numero(a.group(1)!);
    final u = a.group(2)!;
    if (n != null && n > 0 && n <= 5000) {
      if (u.startsWith('vaso') || u.startsWith('taza')) {
        return OrdenAgua(vasos: n);
      }
      if (u.startsWith('litro')) return OrdenAgua(ml: (n * 1000).round());
      if (u.startsWith('botella')) return OrdenAgua(ml: (n * 500).round());
      return OrdenAgua(ml: n.round());
    }
  }
  final as = _aguaSola.firstMatch(t);
  if (as != null) {
    final ml = as.group(1) == null ? null : int.parse(as.group(1)!);
    return ml == null ? const OrdenAgua(vasos: 1) : OrdenAgua(ml: ml);
  }

  final c = _comer.firstMatch(t);
  if (c == null) return null;
  var comida = c.group(1) == null ? null : _verbos[c.group(1)!];
  var resto = c.group(2)!.trim();
  final cd = _comidaDicha.firstMatch(resto);
  if (cd != null) {
    comida = _comidaDe(cd.group(1)!);
    resto = resto.replaceRange(cd.start, cd.end, ' ').trim();
  }
  resto = resto.replaceAll(RegExp(r'\b(?:hoy|ahorita|ahora)\b'), ' ').trim();
  resto = resto.replaceAll(RegExp(r'\s+'), ' ');
  if (RegExp(r'\blo\s+mismo\s+(?:de|que)\s+ayer\b').hasMatch(resto)) {
    return OrdenComer(
      items: const [],
      comida: comida,
      mismoQueAyer: true,
      texto: resto,
    );
  }
  if (resto.isEmpty) return null;
  final items = resto
      .split(RegExp(r'\s*,\s*|\s+y\s+(?!medio\b)|\s+mas\s+'))
      .map(itemDeTexto)
      .whereType<ItemDicho>()
      .toList();
  if (items.isEmpty) return null;
  return OrdenComer(items: items, comida: comida, texto: resto);
}

/// Un alimento del catálogo con la porción y cantidad elegidas.
class ItemResuelto {
  const ItemResuelto(this.alimento, this.porcion, this.cantidad);
  final Alimento alimento;
  final Porcion porcion;
  final double cantidad;
}

/// Resultado de buscar un [ItemDicho] en el catálogo.
sealed class Resolucion {
  const Resolucion();
}

class Resuelto extends Resolucion {
  const Resuelto(this.items);
  final List<ItemResuelto> items;
}

/// No hubo un claro ganador: se ofrecen opciones.
class Dudoso extends Resolucion {
  const Dudoso(this.dicho, this.opciones);
  final ItemDicho dicho;
  final List<Alimento> opciones;
}

class NoEncontrado extends Resolucion {
  const NoEncontrado(this.dicho);
  final ItemDicho dicho;
}

Porcion _porcionPara(Alimento a, String? unidad) {
  if (unidad != null) {
    for (final p in a.porciones) {
      if (_n(p.nombre).contains(unidad)) return p;
    }
  }
  return a.porcionPorDefecto;
}

/// Busca [d] en el catálogo. Primero la frase entera ("arroz con pollo",
/// "pan con chicharrón"); si no calza bien, la parte en "con"
/// ("pan con palta" → pan + palta).
Resolucion resolverItem(ItemDicho d, List<Alimento> catalogo) {
  final candidatos = buscarAlimentos(catalogo, d.consulta, limite: 5);
  if (candidatos.isNotEmpty) {
    final mejor = puntajeBusqueda(candidatos.first, d.consulta);
    final segundo = candidatos.length > 1
        ? puntajeBusqueda(candidatos[1], d.consulta)
        : 0.0;
    // Gana claro: coincide de verdad (≥2: contiene la frase) y supera al
    // segundo, o es el único candidato.
    if (esElAlimento(candidatos.first, d.consulta) &&
        (candidatos.length == 1 || (mejor >= 2 && mejor > segundo))) {
      final a = candidatos.first;
      return Resuelto([ItemResuelto(a, _porcionPara(a, d.unidad), d.cantidad)]);
    }
  }
  if (d.consulta.contains(' con ')) {
    final partes = d.consulta.split(' con ');
    final res = <ItemResuelto>[];
    for (var i = 0; i < partes.length; i++) {
      final sub = ItemDicho(
        partes[i],
        cantidad: i == 0 ? d.cantidad : 1,
        unidad: i == 0 ? d.unidad : null,
      );
      final r = resolverItem(sub, catalogo);
      if (r is! Resuelto) return candidatos.isEmpty ? r : Dudoso(d, candidatos);
      res.addAll(r.items);
    }
    return Resuelto(res);
  }
  if (candidatos.isEmpty) return NoEncontrado(d);
  return Dudoso(d, candidatos.take(3).toList());
}
