/// Lee lo que se escribe en la búsqueda global y separa los filtros dichos
/// normal ("tareas vencidas", "gastos de más de 50 en diciembre", "eventos
/// de mañana", "apuntes de inglés") de las palabras que se buscan. Puro y
/// sin IA: reglas fijas sobre el texto normalizado.
library;

import '../../../core/comandos/fechas_es.dart'
    show ahoraLima, limaAInstante, normFecha;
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

const _meses = {
  'enero': 1, 'febrero': 2, 'marzo': 3, 'abril': 4, 'mayo': 5, 'junio': 6, //
  'julio': 7, 'agosto': 8, 'septiembre': 9, 'setiembre': 9, 'octubre': 10,
  'noviembre': 11, 'diciembre': 12,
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

  // 1. El área, si es la primera palabra: "tareas ...", "gastos ...".
  final mt = RegExp(r'^\s*(?:(?:mis|los|las|ver)\s+)?([a-z]+)\b').firstMatch(s);
  final tipo = mt == null ? null : _tiposEscritos[mt[1]];
  if (mt != null && tipo != null) {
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
  final fechas = <(String, (DateTime, DateTime) Function(RegExpMatch))>[
    (r'pasado\s+manana\b', (_) => (dia(2), dia(3))),
    (r'(?:anteayer|antier|antes\s+de\s+ayer)\b', (_) => (dia(-2), dia(-1))),
    (r'(?<!la\s)manana\b', (_) => (dia(1), dia(2))),
    (r'hoy\b', (_) => (dia(0), dia(1))),
    (r'ayer\b', (_) => (dia(-1), dia(0))),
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
      '(${_meses.keys.join('|')})(?:\\s+(?:de\\s+|del\\s+)?(\\d{4}))?\\b',
      (m) {
        final mes = _meses[m[1]]!;
        final anio = m[2] != null
            ? int.parse(m[2]!)
            : _anioDelMes(mes, hoy, soloHistorial);
        return (DateTime.utc(anio, mes), DateTime.utc(anio, mes + 1));
      },
    ),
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
