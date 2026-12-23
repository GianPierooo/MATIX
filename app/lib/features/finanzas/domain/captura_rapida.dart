/// Captura rápida de Finanzas SIN IA (Plan_Sin_Servidor, Fase 3 · bloque B).
///
/// Entiende frases cortas, escritas o dictadas:
/// - «gasté 15 en almuerzo con yape», «ayer 20 en taxi», «12.50 menú»;
/// - «me pagaron 500 de sueldo», «me yapearon 30»;
/// - «pasé 100 del banco a yape» (transferencia entre cuentas).
///
/// Es PURO (sin BD ni reloj): recibe el texto, el catálogo y el día de hoy, y
/// devuelve un [BorradorMovimiento] o `null`. Nunca adivina lo dudoso: dos
/// montos sueltos dejan el monto vacío; una cuenta que no existe no se
/// inventa. Las fechas son PASADAS (un gasto ya ocurrió), por eso no usa el
/// parser de tareas de `core/comandos/fechas_es.dart`, que solo mira al
/// futuro; sí reusa su normalización.
library;

import 'catalogo_finanzas.dart';
import 'movimiento.dart';

/// Lo que se entendió de la frase. [monto] es null si no se dijo (o era
/// ambiguo): quien llama lo pide antes de guardar.
class BorradorMovimiento {
  const BorradorMovimiento({
    required this.tipo,
    required this.monto,
    required this.fecha,
    this.categoriaId,
    this.cuentaId,
    this.cuentaDestinoId,
    this.nota = '',
    this.etiquetas = const [],
    this.moneda,
  });

  final TipoMovimiento tipo;
  final double? monto;

  /// La moneda que dijo la frase («20 dólares», «\$15»). null = no dijo: se
  /// usa la de la cuenta (bloque 4).
  final Moneda? moneda;

  /// Día local (sin hora).
  final DateTime fecha;
  final String? categoriaId;
  final String? cuentaId;
  final String? cuentaDestinoId;
  final String nota;
  final List<String> etiquetas;

  bool get completo =>
      monto != null &&
      monto! > 0 &&
      (!tipo.esTransferencia ||
          (cuentaId != null &&
              cuentaDestinoId != null &&
              cuentaId != cuentaDestinoId));

  BorradorMovimiento copyWith({
    TipoMovimiento? tipo,
    double? monto,
    DateTime? fecha,
    String? categoriaId,
    String? cuentaId,
    String? cuentaDestinoId,
    String? nota,
    List<String>? etiquetas,
    Moneda? moneda,
  }) => BorradorMovimiento(
    tipo: tipo ?? this.tipo,
    monto: monto ?? this.monto,
    fecha: fecha ?? this.fecha,
    categoriaId: categoriaId ?? this.categoriaId,
    cuentaId: cuentaId ?? this.cuentaId,
    cuentaDestinoId: cuentaDestinoId ?? this.cuentaDestinoId,
    nota: nota ?? this.nota,
    etiquetas: etiquetas ?? this.etiquetas,
    moneda: moneda ?? this.moneda,
  );

  @override
  String toString() =>
      'Borrador(${tipo.name}, $monto, ${fecha.toIso8601String().substring(0, 10)}, '
      'cat=$categoriaId, cta=$cuentaId→$cuentaDestinoId, "$nota", $etiquetas)';
}

// ── Palabras ─────────────────────────────────────────────────────────────────

/// Verbos de gasto en pasado (lo que se dice DESPUÉS de gastar). En el chat
/// solo cuentan estos: «pagar la luz» (futuro) sigue siendo una tarea.
const Set<String> _verbosGasto = {
  'gaste',
  'pague',
  'compre',
  'yapee',
  'plinee',
  'costo',
  'salio',
  'invite',
  'gastado',
  'pagado',
  'comprado',
};

/// Primer token que marca gasto sin verbo («gasto 15 taxi»).
const Set<String> _sustantivosGasto = {'gasto', 'pago', 'compra', 'egreso'};

/// Verbos que, precedidos de «me», son ingreso («me pagaron 500»).
const Set<String> _verbosIngresoMe = {
  'pagaron',
  'depositaron',
  'yapearon',
  'plinearon',
  'transfirieron',
  'dieron',
  'devolvieron',
  'abonaron',
  'cayo',
  'cayeron',
  'mandaron',
  'enviaron',
  'regalaron',
  // Una sola persona: «Luis me pagó 30».
  'pago',
  'yapeo',
  'deposito',
  'plineo',
  'transfirio',
  'dio',
  'devolvio',
  'mando',
  'envio',
  'regalo',
  'abono',
};
const Set<String> _verbosIngreso = {
  'cobre',
  'recibi',
  'gane',
  'vendi',
  'ingresaron',
  'entraron',
  'ingreso',
  'ingresos',
};

/// Verbos de transferencia: necesitan DOS cuentas («pasé 100 de X a Y»).
const Set<String> _verbosTransferencia = {
  'pase',
  'movi',
  'transferi',
  'transferencia',
  'traspase',
  'traspaso',
};

/// Palabras de moneda que se comen junto al monto.
const Set<String> _moneda = {
  's/',
  's/.',
  's',
  'soles',
  'sol',
  'lucas',
  'luca',
  'pen',
  ..._dolares,
};

/// Palabras que dicen que el monto va en dólares.
const Set<String> _dolares = {
  '\$',
  'us\$',
  'usd',
  'dolar',
  'dolares',
  'dolarcitos',
};

/// Conectores que sobran en los bordes de la nota.
const Set<String> _conectores = {
  'en',
  'de',
  'del',
  'por',
  'con',
  'a',
  'al',
  'un',
  'una',
  'el',
  'la',
  'los',
  'las',
  'para',
  'y',
  'mi',
  'mis',
  'desde',
  'hacia',
  'me',
  'que',
  'se',
  'lo',
  'le',
  'les',
};

/// Palabra (sin tildes) → nombre de categoría del catálogo. Se resuelve con
/// [ArbolCategorias.buscar]; si Gian renombró la categoría, simplemente no
/// calza y queda sin categoría (nunca se inventa).
const Map<String, String> _pistasGasto = {
  // Comida
  'almuerzo': 'Almuerzo', 'almorce': 'Almuerzo', 'menu': 'Almuerzo',
  'menus': 'Almuerzo', 'cena': 'Comida', 'cene': 'Comida',
  'desayuno': 'Comida', 'desayune': 'Comida', 'comida': 'Comida',
  'comi': 'Comida', 'pollo': 'Comida', 'polleria': 'Comida',
  'chifa': 'Comida', 'ceviche': 'Comida', 'cevicheria': 'Comida',
  'hamburguesa': 'Comida', 'pizza': 'Comida', 'restaurante': 'Comida',
  'salchipapa': 'Comida', 'anticuchos': 'Comida', 'sanguche': 'Comida',
  'super': 'Supermercado', 'supermercado': 'Supermercado',
  'mercado': 'Supermercado', 'tottus': 'Supermercado',
  'wong': 'Supermercado', 'metro': 'Supermercado', 'vivanda': 'Supermercado',
  'makro': 'Supermercado', 'mass': 'Supermercado', 'bodega': 'Supermercado',
  'abarrotes': 'Supermercado', 'verduras': 'Supermercado',
  'fruta': 'Supermercado', 'frutas': 'Supermercado', 'pan': 'Supermercado',
  'panaderia': 'Supermercado', 'plazavea': 'Supermercado',
  'delivery': 'Delivery', 'rappi': 'Delivery', 'pedidosya': 'Delivery',
  'cafe': 'Snacks y café', 'cafecito': 'Snacks y café',
  'starbucks': 'Snacks y café', 'snack': 'Snacks y café',
  'snacks': 'Snacks y café', 'golosina': 'Snacks y café',
  'golosinas': 'Snacks y café', 'chocolate': 'Snacks y café',
  'galletas': 'Snacks y café', 'helado': 'Snacks y café',
  'gaseosa': 'Snacks y café', 'tambo': 'Snacks y café',
  'oxxo': 'Snacks y café', 'piqueo': 'Snacks y café',
  // Transporte
  'taxi': 'Taxi', 'uber': 'Taxi', 'cabify': 'Taxi', 'indrive': 'Taxi',
  'didi': 'Taxi', 'mototaxi': 'Taxi',
  'pasaje': 'Pasaje', 'pasajes': 'Pasaje', 'micro': 'Pasaje',
  'combi': 'Pasaje', 'bus': 'Pasaje', 'metropolitano': 'Pasaje',
  'corredor': 'Pasaje', 'tren': 'Pasaje', 'colectivo': 'Pasaje',
  'gasolina': 'Combustible', 'grifo': 'Combustible',
  'combustible': 'Combustible', 'petroleo': 'Combustible',
  // Casa y servicios
  'alquiler': 'Alquiler', 'renta': 'Alquiler', 'cuarto': 'Alquiler',
  'limpieza': 'Limpieza', 'detergente': 'Limpieza', 'lejia': 'Limpieza',
  'mueble': 'Muebles', 'muebles': 'Muebles',
  'luz': 'Luz', 'enel': 'Luz', 'sedapal': 'Agua',
  'internet': 'Internet', 'wifi': 'Internet',
  'celular': 'Celular', 'recarga': 'Celular', 'claro': 'Celular',
  'entel': 'Celular', 'bitel': 'Celular', 'movistar': 'Celular',
  // Salud
  'farmacia': 'Farmacia', 'botica': 'Farmacia', 'pastillas': 'Farmacia',
  'medicina': 'Farmacia', 'medicinas': 'Farmacia', 'remedio': 'Farmacia',
  'inkafarma': 'Farmacia', 'mifarma': 'Farmacia',
  'doctor': 'Consultas', 'medico': 'Consultas', 'consulta': 'Consultas',
  'clinica': 'Consultas', 'dentista': 'Consultas',
  'gym': 'Gimnasio', 'gimnasio': 'Gimnasio', 'smartfit': 'Gimnasio',
  // Universidad
  'pension': 'Pensión', 'matricula': 'Pensión',
  'libro': 'Materiales', 'libros': 'Materiales', 'cuaderno': 'Materiales',
  'utiles': 'Materiales', 'materiales': 'Materiales',
  'copias': 'Copias', 'impresiones': 'Copias', 'fotocopias': 'Copias',
  'impresion': 'Copias',
  // Ocio
  'salida': 'Salidas', 'salidas': 'Salidas', 'chelas': 'Salidas',
  'cerveza': 'Salidas', 'chela': 'Salidas', 'tragos': 'Salidas', 'trago': 'Salidas',
  'discoteca': 'Salidas', 'bar': 'Salidas', 'juerga': 'Salidas',
  'cine': 'Cine', 'cineplanet': 'Cine', 'cinemark': 'Cine',
  'viaje': 'Viajes', 'hotel': 'Viajes', 'hostal': 'Viajes',
  'vuelo': 'Viajes', 'avion': 'Viajes',
  // Compras
  'ropa': 'Ropa', 'polo': 'Ropa', 'zapatillas': 'Ropa', 'pantalon': 'Ropa',
  'casaca': 'Ropa', 'zapatos': 'Ropa', 'short': 'Ropa',
  'audifonos': 'Tecnología', 'cargador': 'Tecnología',
  'laptop': 'Tecnología', 'mouse': 'Tecnología', 'teclado': 'Tecnología',
  'cable': 'Tecnología',
  'regalo': 'Regalos', 'regalos': 'Regalos',
  // Suscripciones
  'netflix': 'Streaming', 'spotify': 'Streaming', 'disney': 'Streaming',
  'hbo': 'Streaming', 'prime': 'Streaming', 'youtube': 'Streaming',
  'crunchyroll': 'Streaming', 'streaming': 'Streaming',
  'chatgpt': 'Software', 'claude': 'Software', 'icloud': 'Software',
  'github': 'Software', 'adobe': 'Software', 'canva': 'Software',
  'notion': 'Software', 'suscripcion': 'Suscripciones',
  // Personal
  'corte': 'Peluquería', 'peluqueria': 'Peluquería',
  'barberia': 'Peluquería', 'barbero': 'Peluquería',
  'shampoo': 'Cuidado personal', 'jabon': 'Cuidado personal',
  'desodorante': 'Cuidado personal', 'crema': 'Cuidado personal',
};

const Map<String, String> _pistasIngreso = {
  'sueldo': 'Sueldo',
  'quincena': 'Sueldo',
  'salario': 'Sueldo',
  'freelance': 'Trabajos extra',
  'cachuelo': 'Trabajos extra',
  'chamba': 'Trabajos extra',
  'proyecto': 'Trabajos extra',
  'trabajo': 'Trabajos extra',
  'cliente': 'Trabajos extra',
  'regalo': 'Regalos recibidos',
  'regalaron': 'Regalos recibidos',
  'propina': 'Regalos recibidos',
  'reembolso': 'Reembolsos',
  'devolucion': 'Reembolsos',
  'devolvieron': 'Reembolsos',
};

/// Frases de dos palabras que se juntan antes de buscar pistas.
const Map<String, String> _bigramas = {
  'plaza vea': 'plazavea',
  'smart fit': 'smartfit',
  'pedidos ya': 'pedidosya',
  'luz del': 'luz',
  'mi farma': 'mifarma',
  'inka farma': 'inkafarma',
};

// ── Tokens ───────────────────────────────────────────────────────────────────

class _Tok {
  _Tok(this.orig, this.norm);
  final String orig;
  final String norm;
  bool usado = false;
}

final RegExp _bordes = RegExp(r'''^[.,;:!?¿¡"'()\[\]]+|[.,;:!?¿¡"'()\[\]]+$''');

List<_Tok> _tokens(String texto) {
  final out = <_Tok>[];
  for (final crudo in texto.trim().split(RegExp(r'\s+'))) {
    if (crudo.isEmpty) continue;
    var limpio = crudo.replaceAll(_bordes, '');
    // «s/15» y «s/.15» se separan en moneda + número.
    final pegado = RegExp(r'^[sS]/\.?(\d.*)$').firstMatch(limpio);
    if (pegado != null) {
      out.add(_Tok('S/', 's/'));
      limpio = pegado.group(1)!;
    }
    // «\$15» y «US\$15» se separan en dólar + número.
    final dolar = RegExp(r'^(?:[uU][sS])?\$(\d.*)$').firstMatch(limpio);
    if (dolar != null) {
      out.add(_Tok('\$', '\$'));
      limpio = dolar.group(1)!;
    }
    if (limpio.isEmpty) continue;
    out.add(_Tok(limpio, normalizarTexto(limpio)));
  }
  return out;
}

// ── Monto ────────────────────────────────────────────────────────────────────

final RegExp _reNumero = RegExp(
  r'^(\d{1,3}(?:[.,]\d{3})+|\d+)(?:[.,](\d{1,2}))?(soles|sol|lucas)?$',
);

/// «15», «15.50», «15,5», «1,200», «1.200,50», «20soles» → double. null si no
/// es un monto.
double? montoDeTexto(String t) {
  final s = normalizarTexto(t).replaceAll(_bordes, '');
  final m = _reNumero.firstMatch(s);
  if (m == null) return null;
  final entero = m.group(1)!.replaceAll(RegExp(r'[.,]'), '');
  final dec = m.group(2);
  final v = double.tryParse(dec == null ? entero : '$entero.$dec');
  if (v == null || v <= 0 || v > 9999999) return null;
  return v;
}

/// Lo que escribes en un campo de monto («15,5», «1,200», «S/ 30») →
/// soles redondeados a céntimos. null si no es un monto mayor que 0. Es EL
/// lector de montos de todos los formularios de Finanzas: así «1,200» es
/// mil doscientos en todas partes (antes el editor lo guardaba como 1.20).
double? montoDeCampo(String t) {
  final s = t
      .replaceAll(RegExp(r'\s+'), '')
      .replaceFirst(RegExp(r'^[sS]/\.?'), '');
  final v = montoDeTexto(s);
  return v == null ? null : (v * 100).roundToDouble() / 100;
}

/// Como [montoDeCampo] pero para un saldo: vacío o cero valen 0 y se acepta
/// negativo («-150», una tarjeta de crédito). null si no se entiende.
double? saldoDeCampo(String t) {
  var s = t.replaceAll(RegExp(r'\s+'), '');
  final negativo = s.startsWith('-');
  if (negativo) s = s.substring(1);
  s = s.replaceFirst(RegExp(r'^[sS]/\.?'), '');
  if (s.isEmpty || RegExp(r'^0+([.,]0*)?$').hasMatch(s)) return 0;
  final v = montoDeCampo(s);
  if (v == null) return null;
  return negativo ? -v : v;
}

// ── Fecha (pasada) ───────────────────────────────────────────────────────────

const Map<String, int> _diasSemana = {
  'lunes': 1,
  'martes': 2,
  'miercoles': 3,
  'jueves': 4,
  'viernes': 5,
  'sabado': 6,
  'domingo': 7,
};
const Map<String, int> _meses = {
  'enero': 1,
  'febrero': 2,
  'marzo': 3,
  'abril': 4,
  'mayo': 5,
  'junio': 6,
  'julio': 7,
  'agosto': 8,
  'septiembre': 9,
  'setiembre': 9,
  'octubre': 10,
  'noviembre': 11,
  'diciembre': 12,
};

DateTime _dia(DateTime d) => DateTime(d.year, d.month, d.day);

DateTime? _fechaValida(int anio, int mes, int dia) {
  final f = DateTime(anio, mes, dia);
  return (f.month == mes && f.day == dia) ? f : null;
}

/// Busca la fecha (siempre hoy o antes) y marca sus tokens como usados.
DateTime _fechaPasada(List<_Tok> toks, DateTime hoy) {
  for (var i = 0; i < toks.length; i++) {
    final t = toks[i];
    if (t.usado) continue;
    final n = t.norm;
    if (n == 'hoy') {
      t.usado = true;
      return hoy;
    }
    if (n == 'ayer') {
      t.usado = true;
      return DateTime(hoy.year, hoy.month, hoy.day - 1);
    }
    if (n == 'anteayer' || n == 'antier') {
      t.usado = true;
      return DateTime(hoy.year, hoy.month, hoy.day - 2);
    }
    if (n == 'antes' &&
        i + 2 < toks.length &&
        toks[i + 1].norm == 'de' &&
        toks[i + 2].norm == 'ayer') {
      t.usado = toks[i + 1].usado = toks[i + 2].usado = true;
      return DateTime(hoy.year, hoy.month, hoy.day - 2);
    }
    final ds = _diasSemana[n];
    if (ds != null) {
      t.usado = true;
      if (i > 0 && toks[i - 1].norm == 'el') toks[i - 1].usado = true;
      if (i + 1 < toks.length && toks[i + 1].norm == 'pasado') {
        toks[i + 1].usado = true;
      }
      var delta = (hoy.weekday - ds) % 7;
      if (delta == 0) delta = 7;
      return DateTime(hoy.year, hoy.month, hoy.day - delta);
    }
    // «5 de mayo», «el 5 de mayo»
    final dia = int.tryParse(n);
    if (dia != null &&
        i + 2 < toks.length &&
        toks[i + 1].norm == 'de' &&
        _meses.containsKey(toks[i + 2].norm)) {
      final mes = _meses[toks[i + 2].norm]!;
      var f = _fechaValida(hoy.year, mes, dia);
      if (f != null && f.isAfter(hoy)) f = _fechaValida(hoy.year - 1, mes, dia);
      if (f == null) continue;
      t.usado = toks[i + 1].usado = toks[i + 2].usado = true;
      if (i > 0 && toks[i - 1].norm == 'el') toks[i - 1].usado = true;
      return f;
    }
    // «el 5» (solo con «el», para no confundirlo con el monto)
    final conMes =
        i + 3 < toks.length &&
        toks[i + 2].norm == 'de' &&
        _meses.containsKey(toks[i + 3].norm);
    if (n == 'el' && i + 1 < toks.length && !conMes) {
      final d = int.tryParse(toks[i + 1].norm);
      if (d != null && d >= 1 && d <= 31) {
        // Si ese día aún no llega este mes, es el del mes pasado.
        final base = d <= hoy.day ? hoy : DateTime(hoy.year, hoy.month - 1);
        final f = _fechaValida(base.year, base.month, d);
        if (f == null) continue;
        t.usado = toks[i + 1].usado = true;
        return f;
      }
    }
  }
  return hoy;
}

// ── Cuentas ──────────────────────────────────────────────────────────────────

class _CuentaHallada {
  _CuentaHallada(this.cuenta, this.pos);
  final Cuenta cuenta;
  final int pos;
}

/// Alias por tipo de cuenta, solo si hay UNA cuenta activa de ese tipo.
const Map<TipoCuenta, Set<String>> _aliasTipo = {
  TipoCuenta.efectivo: {'efectivo', 'cash', 'sencillo', 'billete'},
  TipoCuenta.tarjeta: {'tarjeta', 'credito', 'visa', 'mastercard'},
  TipoCuenta.banco: {'banco', 'cuenta', 'debito'},
};

List<_CuentaHallada> _cuentas(List<_Tok> toks, List<Cuenta> cuentas) {
  final activas = cuentas.where((c) => !c.archivada).toList();
  final out = <_CuentaHallada>[];
  for (var i = 0; i < toks.length; i++) {
    if (toks[i].usado) continue;
    Cuenta? hallada;
    var largo = 1;
    // Por nombre (puede tener varias palabras: «BCP sueldo»).
    for (final c in activas) {
      final partes = normalizarTexto(c.nombre).split(RegExp(r'\s+'));
      if (i + partes.length > toks.length) continue;
      var ok = true;
      for (var k = 0; k < partes.length; k++) {
        if (toks[i + k].norm != partes[k]) ok = false;
      }
      if (ok && (hallada == null || partes.length > largo)) {
        hallada = c;
        largo = partes.length;
      }
    }
    // Por tipo («en efectivo», «con tarjeta»).
    if (hallada == null) {
      for (final e in _aliasTipo.entries) {
        if (!e.value.contains(toks[i].norm)) continue;
        final delTipo = activas.where((c) => c.tipo == e.key).toList();
        if (delTipo.length == 1) hallada = delTipo.single;
      }
    }
    if (hallada == null) continue;
    for (var k = 0; k < largo; k++) {
      toks[i + k].usado = true;
    }
    // El conector de antes («con yape», «del banco», «de mi tarjeta»).
    var j = i - 1;
    if (j >= 0 && (toks[j].norm == 'mi' || toks[j].norm == 'mis')) {
      toks[j].usado = true;
      j--;
    }
    if (j >= 0 &&
        const {
          'con',
          'por',
          'en',
          'de',
          'del',
          'desde',
          'a',
          'al',
          'hacia',
          'x',
        }.contains(toks[j].norm)) {
      toks[j].usado = true;
    }
    out.add(_CuentaHallada(hallada, i));
    i += largo - 1;
  }
  return out;
}

/// La cuenta que nombra un verbo de billetera («yapeé», «me plinearon»).
Cuenta? _cuentaPorVerbo(String verbo, List<Cuenta> cuentas) {
  final nombre = verbo.startsWith('yape')
      ? 'yape'
      : verbo.startsWith('plin')
      ? 'plin'
      : null;
  if (nombre == null) return null;
  for (final c in cuentas) {
    if (!c.archivada && normalizarTexto(c.nombre) == nombre) return c;
  }
  return null;
}

// ── Categoría ────────────────────────────────────────────────────────────────

/// Busca la categoría en las palabras libres: primero el nombre exacto de una
/// categoría del catálogo (también de 2-3 palabras), luego las pistas.
/// Devuelve la categoría y los índices de los tokens que la nombraron.
(CategoriaFin, List<int>)? _categoria(
  List<_Tok> toks,
  ArbolCategorias arbol,
  TipoMovimiento tipo,
) {
  final libres = [
    for (var i = 0; i < toks.length; i++)
      if (!toks[i].usado) i,
  ];
  // Nombre exacto, de lo más largo a lo más corto.
  for (var n = 3; n >= 1; n--) {
    for (var a = 0; a + n <= libres.length; a++) {
      final idx = libres.sublist(a, a + n);
      if (idx.last - idx.first != n - 1) continue; // no contiguos
      final frase = idx.map((i) => toks[i].norm).join(' ');
      final c = arbol.buscar(frase, tipo);
      if (c != null) return (c, idx);
    }
  }
  final pistas = tipo.esIngreso ? _pistasIngreso : _pistasGasto;
  // Bigramas conocidos («plaza vea»).
  for (var a = 0; a + 1 < libres.length; a++) {
    final i = libres[a], j = libres[a + 1];
    if (j != i + 1) continue;
    final junto = _bigramas['${toks[i].norm} ${toks[j].norm}'];
    if (junto == null) continue;
    final nombre = pistas[junto];
    final c = nombre == null ? null : arbol.buscar(nombre, tipo);
    if (c != null) return (c, [i, j]);
  }
  for (final i in libres) {
    final nombre = pistas[toks[i].norm];
    if (nombre == null) continue;
    final c = arbol.buscar(nombre, tipo);
    if (c != null) return (c, [i]);
  }
  return null;
}

/// La categoría que sugiere un texto suelto (nombre de comercio, glosa de
/// un recibo): mismo criterio que la captura rápida. null si nada calza.
CategoriaFin? categoriaDeTexto(
  String texto,
  ArbolCategorias arbol,
  TipoMovimiento tipo,
) => _categoria(_tokens(texto), arbol, tipo)?.$1;

/// Si nada calzó: la categoría que Gian ya usó con esa misma nota
/// («pensión de Lucía» → la que eligió la vez pasada).
String? _categoriaPorHistorial(
  String nota,
  TipoMovimiento tipo,
  Iterable<Movimiento> historial,
) {
  final n = normalizarTexto(nota);
  if (n.isEmpty) return null;
  for (final m in historial) {
    if (m.tipo != tipo || m.categoriaId == null) continue;
    if (normalizarTexto(m.nota) == n) return m.categoriaId;
  }
  return null;
}

// ── Nota ─────────────────────────────────────────────────────────────────────

const _diasDeNota = {'hoy', 'ayer', 'anoche', 'anteayer', 'ahorita'};

String _nota(List<_Tok> toks) {
  final libres = [
    for (final (i, t) in toks.indexed)
      if (!t.usado &&
          !_diasDeNota.contains(t.norm) &&
          // "audífonos a [45] en Polvos Azules": la "a" era del monto.
          !(i + 1 < toks.length &&
              toks[i + 1].usado &&
              const {'a', 'en', 'por', 'como', 'unos'}.contains(t.norm)))
        t,
  ];
  const sobran = {
    'como', 'unos', 'unas', 'puse', 'eche', 'deje', 'llego', 'entro', 'cayo', //
    'llegaron', 'ya', 'me',
  };
  while (libres.length > 1 && sobran.contains(libres.first.norm)) {
    libres.removeAt(0);
  }
  // "llegó el sueldo": el verbo solo no dice nada. El sueldo sí, aunque se
  // haya usado para elegir la cuenta o la categoría.
  if (libres.every((t) => sobran.contains(t.norm) || _conectores.contains(t.norm) || t.norm == 'mi')) {
    for (final t in toks) {
      if (const {'sueldo', 'quincena', 'gratificacion', 'cts'}.contains(t.norm)) {
        return t.orig[0].toUpperCase() + t.orig.substring(1);
      }
    }
  }
  if (libres.length == 1 && sobran.contains(libres.first.norm)) return '';
  while (libres.isNotEmpty && _conectores.contains(libres.first.norm)) {
    libres.removeAt(0);
  }
  while (libres.isNotEmpty && _conectores.contains(libres.last.norm)) {
    libres.removeLast();
  }
  if (libres.isEmpty) return '';
  final s = libres.map((t) => t.orig).join(' ');
  return s[0].toUpperCase() + s.substring(1);
}

// ── API ──────────────────────────────────────────────────────────────────────

/// True si la frase empieza o lleva un verbo de plata en pasado («gasté»,
/// «me pagaron», «pasé ... de X a Y»). El chat solo toma estas.
bool tieneVerboDePlata(String texto) {
  final toks = _tokens(texto);
  for (var i = 0; i < toks.length; i++) {
    final n = toks[i].norm;
    if (_verbosGasto.contains(n) || _verbosIngreso.contains(n)) return true;
    if (_verbosTransferencia.contains(n)) return true;
    if (i == 0 && _sustantivosGasto.contains(n)) return true;
    if (n == 'me' && i + 1 < toks.length) {
      final v = toks[i + 1].norm;
      if (_verbosIngresoMe.contains(v) || v == 'costo' || v == 'salio') {
        return true;
      }
    }
  }
  return false;
}

/// Entiende una frase de plata. [hoy] es el día local (Lima). Con
/// [exigirVerbo] (el chat) devuelve null si no hay un verbo de plata; sin él
/// (la barra de Finanzas) «15 almuerzo» ya es un gasto. [historial] sirve
/// para recordar la categoría de una nota repetida.
BorradorMovimiento? parsearMovimiento(
  String texto, {
  required ArbolCategorias arbol,
  required List<Cuenta> cuentas,
  required DateTime hoy,
  bool exigirVerbo = false,
  Iterable<Movimiento> historial = const [],
}) {
  final toks = _tokens(texto);
  if (toks.isEmpty) return null;
  final dia = _dia(hoy);

  // 1. Etiquetas (#viaje).
  final etiquetas = <String>[];
  for (final t in toks) {
    if (t.orig.startsWith('#') && t.orig.length > 1) {
      t.usado = true;
      etiquetas.addAll(normalizarEtiquetas(t.orig));
    }
  }

  // 2. Tipo, por el verbo.
  TipoMovimiento? tipo;
  Cuenta? cuentaVerbo;
  var hayVerbo = false;
  for (var i = 0; i < toks.length; i++) {
    final t = toks[i];
    final n = t.norm;
    if (n == 'me' && i + 1 < toks.length) {
      final v = toks[i + 1].norm;
      if (_verbosIngresoMe.contains(v)) {
        tipo ??= TipoMovimiento.ingreso;
        cuentaVerbo ??= _cuentaPorVerbo(v, cuentas);
        t.usado = toks[i + 1].usado = hayVerbo = true;
        continue;
      }
      if (v == 'costo' || v == 'salio') {
        tipo ??= TipoMovimiento.gasto;
        t.usado = toks[i + 1].usado = hayVerbo = true;
        continue;
      }
    }
    if (_verbosTransferencia.contains(n)) {
      tipo ??= TipoMovimiento.transferencia;
      t.usado = hayVerbo = true;
    } else if (_verbosIngreso.contains(n)) {
      tipo ??= TipoMovimiento.ingreso;
      t.usado = hayVerbo = true;
    } else if (_verbosGasto.contains(n)) {
      tipo ??= TipoMovimiento.gasto;
      cuentaVerbo ??= _cuentaPorVerbo(n, cuentas);
      t.usado = hayVerbo = true;
    } else if (i == 0 && _sustantivosGasto.contains(n)) {
      tipo ??= TipoMovimiento.gasto;
      t.usado = hayVerbo = true;
    }
  }
  if (exigirVerbo && !hayVerbo) return null;

  // 3. Fecha (pasada), antes del monto: «el 5» no es un monto.
  final fecha = _fechaPasada(toks, dia);

  // 4. Monto: un solo número libre (o el que va pegado a la moneda).
  final candidatos = <int>[];
  for (var i = 0; i < toks.length; i++) {
    if (!toks[i].usado && montoDeTexto(toks[i].norm) != null) {
      candidatos.add(i);
    }
  }
  int? elegido;
  if (candidatos.length == 1) {
    elegido = candidatos.single;
  } else if (candidatos.length > 1) {
    final conMoneda = candidatos.where((i) {
      final antes = i > 0 && _moneda.contains(toks[i - 1].norm);
      final despues = i + 1 < toks.length && _moneda.contains(toks[i + 1].norm);
      return antes || despues || RegExp(r'[a-z]$').hasMatch(toks[i].norm);
    }).toList();
    if (conMoneda.length == 1) elegido = conMoneda.single;
  }
  double? monto;
  Moneda? moneda;
  if (elegido != null) {
    final antes = elegido > 0 ? toks[elegido - 1].norm : '';
    final despues = elegido + 1 < toks.length ? toks[elegido + 1].norm : '';
    if (_dolares.contains(antes) || _dolares.contains(despues)) {
      moneda = Moneda.usd;
    }
    monto = montoDeTexto(toks[elegido].norm);
    toks[elegido].usado = true;
    if (elegido > 0 && _moneda.contains(toks[elegido - 1].norm)) {
      toks[elegido - 1].usado = true;
    }
    if (elegido + 1 < toks.length && _moneda.contains(toks[elegido + 1].norm)) {
      toks[elegido + 1].usado = true;
    }
  }
  for (final t in toks) {
    if (t.norm == 's/' || t.norm == 's/.') t.usado = true;
  }
  if (monto == null && !hayVerbo) return null;

  // 5. Cuentas.
  final halladas = _cuentas(toks, cuentas);
  tipo ??= TipoMovimiento.gasto;
  String? cuentaId;
  String? destinoId;
  // «Le pasé 20 a Juan» no es entre cuentas: es un gasto (envío).
  var envio = false;
  if (tipo.esTransferencia && halladas.length < 2) {
    tipo = TipoMovimiento.gasto;
    envio = true;
  }
  if (tipo.esTransferencia) {
    cuentaId = halladas[0].cuenta.id;
    destinoId = halladas[1].cuenta.id;
  } else {
    cuentaId =
        cuentaVerbo?.id ??
        (halladas.isNotEmpty ? halladas.first.cuenta.id : null);
  }

  // 6. Categoría (no para transferencias).
  String? categoriaId;
  if (!tipo.esTransferencia) {
    final antes = _nota(toks);
    final r = _categoria(toks, arbol, tipo);
    if (r != null) {
      categoriaId = r.$1.id;
      // Si la frase era solo la categoría («almuerzo»), no hace falta nota.
      for (final i in r.$2) {
        toks[i].usado = true;
      }
      // "27 en el chifa" es Comida, pero el chifa se queda en la nota.
      final dicho = r.$2.map((i) => toks[i].norm).join(' ');
      if (_nota(toks).isNotEmpty ||
          dicho != normalizarTexto(r.$1.nombre)) {
        for (final i in r.$2) {
          toks[i].usado = false;
        }
      }
    } else {
      categoriaId =
          _categoriaPorHistorial(antes, tipo, historial) ??
          (envio ? arbol.buscar('Envíos a personas', tipo)?.id : null);
    }
  }

  return BorradorMovimiento(
    tipo: tipo,
    monto: monto,
    fecha: fecha,
    categoriaId: categoriaId,
    cuentaId: cuentaId,
    cuentaDestinoId: destinoId,
    nota: _nota(toks),
    etiquetas: etiquetas,
    moneda: moneda,
  );
}

// ── Frecuentes (plantillas automáticas) ─────────────────────────────────────

/// Un gasto o ingreso que se repite: se registra de un toque.
class Frecuente {
  const Frecuente({
    required this.tipo,
    required this.monto,
    required this.categoriaId,
    required this.cuentaId,
    required this.nota,
    required this.veces,
  });

  final TipoMovimiento tipo;
  final double monto;
  final String? categoriaId;
  final String? cuentaId;
  final String nota;
  final int veces;

  BorradorMovimiento borrador(DateTime hoy) => BorradorMovimiento(
    tipo: tipo,
    monto: monto,
    fecha: _dia(hoy),
    categoriaId: categoriaId,
    cuentaId: cuentaId,
    nota: nota,
  );
}

/// Los movimientos que Gian repite (misma categoría, cuenta y monto) en los
/// últimos [dias] días, al menos 2 veces; los más repetidos primero. Son las
/// «plantillas» sin tener que crearlas.
List<Frecuente> frecuentes(
  Iterable<Movimiento> movimientos, {
  required DateTime hoy,
  int dias = 60,
  int limite = 6,
}) {
  final desde = DateTime(hoy.year, hoy.month, hoy.day - dias);
  final grupos = <String, List<Movimiento>>{};
  for (final m in movimientos) {
    if (m.tipo.esTransferencia || m.categoriaId == null) continue;
    if (m.fecha.isBefore(desde)) continue;
    final clave =
        '${m.tipo.name}|${m.categoriaId}|${m.cuentaId}|'
        '${m.monto.toStringAsFixed(2)}';
    (grupos[clave] ??= []).add(m);
  }
  final out = <Frecuente>[];
  final ultimo = <Frecuente, DateTime>{};
  for (final g in grupos.values) {
    if (g.length < 2) continue;
    g.sort((a, b) => b.fecha.compareTo(a.fecha));
    final m = g.first;
    final f = Frecuente(
      tipo: m.tipo,
      monto: m.monto,
      categoriaId: m.categoriaId,
      cuentaId: m.cuentaId,
      nota: m.nota,
      veces: g.length,
    );
    out.add(f);
    ultimo[f] = m.fecha;
  }
  out.sort((a, b) {
    final c = b.veces.compareTo(a.veces);
    return c != 0 ? c : ultimo[b]!.compareTo(ultimo[a]!);
  });
  return out.take(limite).toList();
}

// ── Gasto en dos toques (monto + categoría sugerida) ────────────────────────

/// Categorías de gasto para ofrecer después de escribir el monto, la más
/// probable primero:
/// 1. las que ya usaste con ese [comercio] (si escribiste uno);
/// 2. las que usaste con un monto parecido (±15 %, mín. S/ 1);
/// 3. las demás por la última vez que las usaste;
/// 4. si faltan, las principales del catálogo.
/// Solo ids de categorías vigentes (no archivadas).
List<String> categoriasSugeridas(
  Iterable<Movimiento> movimientos,
  ArbolCategorias arbol, {
  String comercio = '',
  double? monto,
  int limite = 6,
}) {
  final gastos = [
    for (final m in movimientos)
      if (m.tipo.esGasto &&
          m.categoriaId != null &&
          !(arbol.porId(m.categoriaId)?.archivada ?? true))
        m,
  ]..sort((a, b) => b.fecha.compareTo(a.fecha));
  final out = <String>[];
  void sumar(String id) {
    if (out.length < limite && !out.contains(id)) out.add(id);
  }

  final c = normalizarTexto(comercio);
  if (c.length >= 3) {
    for (final m in gastos) {
      final n = normalizarTexto('${m.nota} ${m.categoria}');
      if (n.contains(c)) sumar(m.categoriaId!);
    }
  }
  if (monto != null && monto > 0) {
    final margen = monto * 0.15 < 1 ? 1.0 : monto * 0.15;
    for (final m in gastos) {
      if ((m.monto - monto).abs() <= margen) sumar(m.categoriaId!);
    }
  }
  for (final m in gastos) {
    sumar(m.categoriaId!);
  }
  for (final p in arbol.principales(TipoMovimiento.gasto)) {
    sumar(p.id);
  }
  return out;
}
