/// Lee lo que se escribe en la búsqueda global y separa los filtros dichos
/// normal ("tareas vencidas", "gastos de más de 50 en diciembre", "eventos
/// de mañana", "apuntes de inglés") de las palabras que se buscan. Puro y
/// sin IA: reglas fijas sobre el texto normalizado.
library;

import '../../../core/comandos/fechas_es.dart'
    show
        ahoraLima,
        limaAInstante,
        nombresDeDia,
        nombresDeMes,
        normFecha,
        numeroDeDia,
        numeroDeMes;
import '../../asistente/nlu/difuso.dart' show palabrasClave;
import 'item_busqueda.dart';

enum EstadoFiltro { todos, vencidas, pendientes, hechas }

class ConsultaBusqueda {
  const ConsultaBusqueda({
    required this.normalizada,
    required this.palabras,
    required this.originales,
    this.tipos = const {},
    this.desde,
    this.hasta,
    this.montoMin,
    this.montoMax,
    this.soloGastos,
    this.estado = EstadoFiltro.todos,
    this.pideTotal = false,
  });

  /// La frase entera en minúsculas y sin tildes (para armar "¿Quisiste
  /// decir…?").
  final String normalizada;

  /// Las palabras que se buscan, ya en su raíz (sin plural).
  final List<String> palabras;

  /// Las mismas palabras como se escribieron (sin tildes).
  final List<String> originales;

  /// Vacío = todas las áreas.
  final Set<TipoBusqueda> tipos;

  /// Rango de fechas [desde, hasta) en instantes.
  final DateTime? desde;
  final DateTime? hasta;
  final double? montoMin;
  final double? montoMax;

  /// true = solo gastos, false = solo ingresos, null = ambos.
  final bool? soloGastos;
  final EstadoFiltro estado;

  /// "¿Cuánto gasté en taxi en diciembre?": arriba va el total de lo
  /// encontrado.
  final bool pideTotal;

  bool get tieneFiltros =>
      tipos.isNotEmpty ||
      desde != null ||
      montoMin != null ||
      montoMax != null ||
      estado != EstadoFiltro.todos;

  bool get vacia => palabras.isEmpty && !tieneFiltros;
}

/// Plural a singular en las dos puntas (consulta e índice), así "regalos"
/// encuentra "regalo" y "exámenes" encuentra "examen".
String raiz(String w) {
  final n = w.length;
  if (n > 4 && w.endsWith('ces')) return '${w.substring(0, n - 3)}z';
  if (n > 4 && w.endsWith('es') && !'aeiou'.contains(w[n - 3])) {
    return w.substring(0, n - 2);
  }
  if (n > 3 && w.endsWith('s') && !w.endsWith('ss')) {
    return w.substring(0, n - 1);
  }
  return w;
}

/// Palabras que cuentan, sin tildes, artículos ni conectores.
List<String> palabrasNormales(String texto) => palabrasClave(normFecha(texto));

/// Palabras que cuentan, en raíz: sin tildes, sin artículos ni conectores.
List<String> raices(String texto) => [
  for (final w in palabrasClave(normFecha(texto))) raiz(w),
];

const _tiposEscritos = <String, TipoBusqueda>{
  'tarea': TipoBusqueda.tarea,
  'tareas': TipoBusqueda.tarea,
  'evento': TipoBusqueda.evento,
  'eventos': TipoBusqueda.evento,
  'gasto': TipoBusqueda.movimiento,
  'gastos': TipoBusqueda.movimiento,
  'ingreso': TipoBusqueda.movimiento,
  'ingresos': TipoBusqueda.movimiento,
  'movimientos': TipoBusqueda.movimiento,
  'apunte': TipoBusqueda.apunte,
  'apuntes': TipoBusqueda.apunte,
  'notas': TipoBusqueda.apunte,
  'proyectos': TipoBusqueda.proyecto,
  'cursos': TipoBusqueda.curso,
  'metas': TipoBusqueda.meta,
  'deudas': TipoBusqueda.deuda,
  'pagos': TipoBusqueda.pago,
  'porques': TipoBusqueda.porque,
  'comidas': TipoBusqueda.comida,
  'entrenos': TipoBusqueda.entreno,
  'entrenamientos': TipoBusqueda.entreno,
};

const _pre = r'(?:\b(?:de|del|en|para|desde)\s+(?:la\s+|el\s+)?)?';
const _num = r'(?:s/\.?\s*)?(\d+(?:[.,]\d+)?)(?:\s*soles)?';

/// [texto] tal cual se escribió; [ahora] es el instante actual.
ConsultaBusqueda leerConsulta(String texto, DateTime ahora) {
  final normalizada = normFecha(texto.trim())
      .replaceAll(RegExp(r'[¿?¡!,;:()"]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  var s = ' $normalizada ';
  final tipos = <TipoBusqueda>{};
  bool? soloGastos;
  var estado = EstadoFiltro.todos;
  double? montoMin, montoMax;
  DateTime? desde, hasta;

  String quitar(RegExpMatch m) =>
      '${s.substring(0, m.start)} ${s.substring(m.end)}';

  // 0. La pregunta por el total: "¿cuánto gasté en taxi?", "cuánta plata he
  // gastado en comida", "total de gastos en ropa".
  var pideTotal = false;
  final mq = RegExp(
    r'^\s*(?:y\s+)?(?:cuant[oa]s?\s+(?:plata\s+|dinero\s+|soles\s+)?'
    r'(?:(?:he|me|hemos|llevo|llevamos|van)\s+)?'
    r'(?:gaste|gastado|gastamos|gastando|gasto|gastos|gastaste)'
    r'|(?:el\s+)?total\s+(?:de\s+)?(?:gastos?|gastado|gaste))\b',
  ).firstMatch(s);
  if (mq != null) {
    pideTotal = true;
    soloGastos = true;
    tipos.add(TipoBusqueda.movimiento);
    s = quitar(mq);
  }

  // 1. El área, si es la primera palabra: "tareas ...", "gastos ...".
  final mt = RegExp(r'^\s*(?:(?:mis|los|las|ver)\s+)?([a-z]+)\b').firstMatch(s);
  final tipo = mt == null ? null : _tiposEscritos[mt[1]];
  if (!pideTotal && mt != null && tipo != null) {
    tipos.add(tipo);
    if (mt[1]!.startsWith('gasto')) soloGastos = true;
    if (mt[1]!.startsWith('ingreso')) soloGastos = false;
    s = quitar(mt);
  }

  // 2. Estado de la tarea.
  for (final (re, e) in [
    (r'\b(?:vencid|atrasad)[oa]s?\b', EstadoFiltro.vencidas),
    (r'\bpendientes?\b', EstadoFiltro.pendientes),
    (r'\b(?:hech|completad|terminad)[oa]s\b', EstadoFiltro.hechas),
  ]) {
    final m = RegExp(re).firstMatch(s);
    if (m != null) {
      estado = e;
      s = quitar(m);
      if (tipos.isEmpty) tipos.add(TipoBusqueda.tarea);
      break;
    }
  }

  // 3. Montos.
  double n(String v) => double.parse(v.replaceAll(',', '.'));
  var m = RegExp('\\b(?:de\\s+)?entre\\s+$_num\\s+y\\s+$_num').firstMatch(s);
  if (m != null) {
    montoMin = n(m[1]!);
    montoMax = n(m[2]!);
    s = quitar(m);
  }
  m = RegExp(
    '\\b(?:de\\s+)?(?:mas|mayor(?:es)?|arriba)\\s+(?:de|a|que)\\s+$_num',
  ).firstMatch(s);
  if (m != null) {
    montoMin = n(m[1]!);
    s = quitar(m);
  }
  m = RegExp(
    '\\b(?:de\\s+)?(?:menos|menor(?:es)?|debajo)\\s+(?:de|a|que)\\s+$_num',
  ).firstMatch(s);
  if (m != null) {
    montoMax = n(m[1]!);
    s = quitar(m);
  }

  // 4. Fechas (días de Lima).
  final l = ahoraLima(ahora);
  final hoy = DateTime.utc(l.year, l.month, l.day);
  DateTime dia(int d) => DateTime.utc(hoy.year, hoy.month, hoy.day + d);
  final lunes = dia(-(hoy.weekday - 1));
  DateTime lunesMas(int semanas) =>
      DateTime.utc(lunes.year, lunes.month, lunes.day + 7 * semanas);
  final soloHistorial =
      soloGastos != null ||
      (tipos.isNotEmpty &&
          tipos.every(
            (t) =>
                t == TipoBusqueda.movimiento ||
                t == TipoBusqueda.comida ||
                t == TipoBusqueda.entreno,
          ));
  final meses = nombresDeMes.join('|');
  final dias = nombresDeDia.join('|');
  final lejosAtras = DateTime.utc(1900);
  final lejosAdelante = DateTime.utc(3000);

  // Un día del mes escrito (o del actual); con mes escrito, el año que toca.
  DateTime diaDe(int d, String? mesEscrito) {
    if (mesEscrito == null) return DateTime.utc(hoy.year, hoy.month, d);
    return _diaMasCercano(numeroDeMes(mesEscrito)!, d, hoy, soloHistorial);
  }

  DateTime siguiente(DateTime d) => DateTime.utc(d.year, d.month, d.day + 1);
  (DateTime, DateTime) unDia(DateTime d) => (d, siguiente(d));

  // Días de la semana: [hacia] -1 = el último antes de hoy, 1 = el próximo
  // después de hoy, 0 = el que toca (historial: hoy o atrás; lo demás: hoy
  // o adelante).
  DateTime diaSemana(String nombre, int hacia) {
    final obj = numeroDeDia(nombre)!;
    final atras = (hoy.weekday - obj) % 7;
    final adelante = (obj - hoy.weekday) % 7;
    return switch (hacia) {
      -1 => dia(-(atras == 0 ? 7 : atras)),
      1 => dia(adelante == 0 ? 7 : adelante),
      _ => soloHistorial ? dia(-atras) : dia(adelante),
    };
  }

  final fechas = <(String, (DateTime, DateTime) Function(RegExpMatch))>[
    (r'pasado\s+manana\b', (_) => (dia(2), dia(3))),
    (r'(?:anteayer|antier|antes\s+de\s+ayer)\b', (_) => (dia(-2), dia(-1))),
    (r'(?<!la\s)manana\b', (_) => (dia(1), dia(2))),
    (r'hoy\b', (_) => (dia(0), dia(1))),
    (r'ayer\b', (_) => (dia(-1), dia(0))),
    // "últimos 7 días", "la última semana", "el último mes": hasta hoy.
    (
      r'(?:los\s+)?ultim[oa]s?\s+(\d{1,3})\s+dias?\b',
      (m) => (dia(-(int.parse(m[1]!) - 1)), dia(1)),
    ),
    (r'(?:la\s+)?ultima\s+semana\b', (_) => (dia(-6), dia(1))),
    (r'(?:el\s+)?ultimo\s+mes\b', (_) => (dia(-29), dia(1))),
    // "del 5 al 10 (de diciembre)".
    (
      '(?:del?|desde\\s+el)\\s+(\\d{1,2})\\s+(?:al|hasta\\s+el)\\s+(\\d{1,2})'
          '(?:\\s+de\\s+($meses))?\\b',
      (m) => (
        diaDe(int.parse(m[1]!), m[3]),
        siguiente(diaDe(int.parse(m[2]!), m[3])),
      ),
    ),
    (
      'desde\\s+(?:el\\s+)?(\\d{1,2})(?:\\s+de\\s+($meses))?\\b',
      (m) => (diaDe(int.parse(m[1]!), m[2]), lejosAdelante),
    ),
    (
      'hasta\\s+(?:el\\s+)?(\\d{1,2})(?:\\s+de\\s+($meses))?\\b',
      (m) => (lejosAtras, siguiente(diaDe(int.parse(m[1]!), m[2]))),
    ),
    (
      '(\\d{1,2})\\s+de\\s+($meses)(?:\\s+(?:de|del)\\s+(\\d{4}))?\\b',
      (m) => unDia(
        m[3] != null
            ? DateTime.utc(
                int.parse(m[3]!),
                numeroDeMes(m[2]!)!,
                int.parse(m[1]!),
              )
            : diaDe(int.parse(m[1]!), m[2]),
      ),
    ),
    (
      '(?:el\\s+)?($dias)\\s+(?:pasado|anterior)\\b',
      (m) => unDia(diaSemana(m[1]!, -1)),
    ),
    (
      '(?:el\\s+)?(?:proximo|siguiente)\\s+($dias)\\b',
      (m) => unDia(diaSemana(m[1]!, 1)),
    ),
    (
      '(?:el\\s+)?($dias)\\s+que\\s+viene\\b',
      (m) => unDia(diaSemana(m[1]!, 1)),
    ),
    ('(?:este\\s+|el\\s+)?($dias)\\b', (m) => unDia(diaSemana(m[1]!, 0))),
    (r'semana\s+pasada\b', (_) => (lunesMas(-1), lunesMas(0))),
    (
      r'(?:proxima\s+semana|semana\s+que\s+viene|siguiente\s+semana)\b',
      (_) => (lunesMas(1), lunesMas(2)),
    ),
    (r'(?:esta\s+)?semana\b', (_) => (lunesMas(0), lunesMas(1))),
    (
      r'mes\s+pasado\b',
      (_) => (
        DateTime.utc(hoy.year, hoy.month - 1),
        DateTime.utc(hoy.year, hoy.month),
      ),
    ),
    (
      r'(?:proximo\s+mes|mes\s+que\s+viene)\b',
      (_) => (
        DateTime.utc(hoy.year, hoy.month + 1),
        DateTime.utc(hoy.year, hoy.month + 2),
      ),
    ),
    (
      r'(?:este\s+)?mes\b',
      (_) => (
        DateTime.utc(hoy.year, hoy.month),
        DateTime.utc(hoy.year, hoy.month + 1),
      ),
    ),
    (
      r'(?:este\s+)?ano\b',
      (_) => (DateTime.utc(hoy.year), DateTime.utc(hoy.year + 1)),
    ),
    (
      '($meses)(?:\\s+(?:de\\s+|del\\s+)?(\\d{4}))?\\b',
      (m) {
        final mes = numeroDeMes(m[1]!)!;
        final anio = m[2] != null
            ? int.parse(m[2]!)
            : _anioDelMes(mes, hoy, soloHistorial);
        return (DateTime.utc(anio, mes), DateTime.utc(anio, mes + 1));
      },
    ),
    // "el 5": ese día de este mes.
    (r'el\s+(\d{1,2})\b', (m) => unDia(diaDe(int.parse(m[1]!), null))),
  ];
  for (final (re, rango) in fechas) {
    final mf = RegExp('$_pre\\b$re').firstMatch(s);
    if (mf != null) {
      final (d, h) = rango(mf);
      desde = limaAInstante(d);
      hasta = limaAInstante(h);
      s = quitar(mf);
      break;
    }
  }

  final originales = palabrasClave(s);
  return ConsultaBusqueda(
    normalizada: normalizada,
    palabras: [for (final w in originales) raiz(w)],
    originales: originales,
    tipos: tipos,
    desde: desde,
    hasta: hasta,
    montoMin: montoMin,
    montoMax: montoMax,
    soloGastos: soloGastos,
    estado: estado,
    pideTotal: pideTotal,
  );
}

/// Un mes sin año: el historial (gastos, comidas) mira hacia atrás; lo demás
/// toma la vez más cercana de ese mes ("eventos de enero" en diciembre es el
/// enero que viene).
int _anioDelMes(int mes, DateTime hoy, bool soloHistorial) {
  if (soloHistorial) return mes > hoy.month ? hoy.year - 1 : hoy.year;
  final ahora = hoy.year * 12 + hoy.month;
  var mejor = hoy.year;
  var dist = 1 << 30;
  for (final a in [hoy.year - 1, hoy.year, hoy.year + 1]) {
    final d = a * 12 + mes - ahora;
    if (d.abs() < dist || (d.abs() == dist && d >= 0)) {
      dist = d.abs();
      mejor = a;
    }
  }
  return mejor;
}

/// "24 de diciembre" sin año: el historial toma el último que ya pasó (u
/// hoy); lo demás, la vez más cercana (con empate, la que viene).
DateTime _diaMasCercano(int mes, int d, DateTime hoy, bool soloHistorial) {
  final opciones = [
    for (final a in [hoy.year - 1, hoy.year, hoy.year + 1])
      DateTime.utc(a, mes, d),
  ];
  if (soloHistorial) {
    return opciones.lastWhere(
      (f) => !f.isAfter(hoy),
      orElse: () => opciones[1],
    );
  }
  var mejor = opciones[1];
  var dist = 1 << 30;
  for (final f in opciones) {
    final dd = f.difference(hoy).inDays;
    if (dd.abs() < dist || (dd.abs() == dist && dd >= 0)) {
      dist = dd.abs();
      mejor = f;
    }
  }
  return mejor;
}
