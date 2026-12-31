/// El "entrenador" de Entreno: lo mejor de las apps pro (Hevy, Strong,
/// Fitbod, Calimove, StrongLifts) hecho reglas simples y probadas, para un
/// usuario que entrena solo en casa (calistenia + box).
///
/// - Meta de hoy por serie (doble progresión): la vez pasada + 1, hasta el
///   techo del rango; al llegar al techo en todas, toca subir.
/// - Esfuerzo por serie (RIR: cuántas te sobraban) para autorregular.
/// - Estancamiento: 3 sesiones sin mejorar en un ejercicio.
/// - Semana suave (descarga): tras 6 semanas seguidas o 2+ estancados.
/// - Series por músculo a la semana (10-20 es el rango que más rinde).
/// - Listo para entrenar: con lo que dormiste (SUEÑO), versión normal o
///   ligera.
/// - Día malo: versión de 10 minutos para no romper la racha.
/// - Calentamiento según lo que toca y la técnica clave de cada ejercicio.
///
/// Todo puro y en hora de Lima (los días llegan como fechas sin zona).
library;

import '../../sueno/domain/horario_sueno.dart' show duracionTexto;
import 'plan_semanal.dart';
import 'rutina.dart';
import 'sesion.dart';

// ---------------------------------------------------------------------------
// Esfuerzo por serie (RIR)
// ---------------------------------------------------------------------------

/// Cuánto te costó la serie. Se guarda como RIR (repeticiones en reserva).
enum Esfuerzo {
  sobra(3, 'Me sobraban'),
  justo(1, 'Justo'),
  fallo(0, 'Al fallo');

  const Esfuerzo(this.rir, this.etiqueta);
  final int rir;
  final String etiqueta;

  static Esfuerzo? deRir(int? rir) {
    if (rir == null) return null;
    if (rir >= 3) return Esfuerzo.sobra;
    if (rir >= 1) return Esfuerzo.justo;
    return Esfuerzo.fallo;
  }
}

// ---------------------------------------------------------------------------
// Meta de hoy (doble progresión)
// ---------------------------------------------------------------------------

class MetaSerie {
  const MetaSerie({required this.valor, this.antes, required this.texto});

  /// Repeticiones (o segundos) a buscar hoy en esta serie.
  final int valor;

  /// Lo que hiciste en esta misma serie la vez pasada.
  final int? antes;

  /// "Hoy: 12 (la vez pasada 11)".
  final String texto;
}

int _valorSerie(SerieRegistrada s, TipoEjercicio t) =>
    (t == TipoEjercicio.tiempo ? s.segundos : s.reps) ?? 0;

/// La meta de la serie [serie] (desde 1) de [e], según [ultima] (las series
/// de la vez pasada de ese ejercicio). Regla de doble progresión: suma uno
/// (o 5 s) a lo de la vez pasada sin pasar el techo del rango; si la vez
/// pasada fue al fallo y no llegó al mínimo, repite.
MetaSerie metaDeHoy(
  EjercicioRutina e,
  List<SerieRegistrada> ultima,
  int serie,
) {
  final tiempo = e.tipo == TipoEjercicio.tiempo;
  final techo = tiempo ? e.segundos : e.repsMax;
  final piso = tiempo ? e.segundos : e.repsMin;
  final unidad = tiempo ? ' s' : '';
  if (ultima.isEmpty) {
    final v = tiempo ? e.segundos : e.repsMin;
    return MetaSerie(valor: v, texto: 'Hoy: $v$unidad (primera vez)');
  }
  final x = ultima.length >= serie ? ultima[serie - 1] : ultima.last;
  final antes = _valorSerie(x, e.tipo);
  final paso = tiempo ? 5 : 1;
  final int valor;
  if (x.rir == 0 && antes < piso) {
    valor = antes; // Al fallo y corto: consolidar antes de sumar.
  } else if (tiempo) {
    // En isométricos se busca pasar el tiempo de la vez pasada.
    valor = antes + paso;
  } else {
    valor = antes >= techo ? techo : antes + paso;
  }
  return MetaSerie(
    valor: valor,
    antes: antes,
    texto: 'Hoy: $valor$unidad (la vez pasada $antes$unidad)',
  );
}

/// Lo que conviene la próxima vez en [e], mirando sus series de hoy.
String? consejoProximaVez(EjercicioRutina e, List<SerieRegistrada> hoy) {
  if (hoy.isEmpty) return null;
  final tiempo = e.tipo == TipoEjercicio.tiempo;
  final techo = tiempo ? e.segundos : e.repsMax;
  final piso = tiempo ? e.segundos : e.repsMin;
  final valores = [for (final s in hoy) _valorSerie(s, e.tipo)];
  final todasAlTecho =
      hoy.length >= e.series && valores.every((v) => v >= techo);
  final alFallo = hoy.where((s) => s.rir == 0).length;
  final sobraba = hoy.isNotEmpty && hoy.every((s) => (s.rir ?? -1) >= 3);
  if (todasAlTecho) {
    if (e.progresion != null)
      return '${e.nombre}: listo para el siguiente nivel.';
    if (e.lastre) return '${e.nombre}: súmale 2.5 kg de lastre.';
    return '${e.nombre}: llegaste al techo; súbele dificultad o una serie.';
  }
  if (sobraba) return '${e.nombre}: te sobraban; la próxima ve por 2 más.';
  if (alFallo >= 2 && valores.any((v) => v < piso)) {
    return '${e.nombre}: muy al límite; repite la meta o baja un nivel.';
  }
  return null;
}

// ---------------------------------------------------------------------------
// Estancamiento y semana suave
// ---------------------------------------------------------------------------

/// Mejor serie de cada sesión por ejercicio (reps o segundos).
Map<String, List<(DateTime, int)>> _mejoresPorEjercicio(List<Sesion> sesiones) {
  final res = <String, List<(DateTime, int)>>{};
  final ordenadas = [...sesiones]..sort((a, b) => a.dia.compareTo(b.dia));
  for (final s in ordenadas) {
    final mejor = <String, int>{};
    for (final x in s.series.where((x) => x.conValor)) {
      final v = (x.reps ?? 0) > 0 ? x.reps! : (x.segundos ?? 0);
      final lastre = ((x.lastreKg ?? 0) * 4).round();
      final valor = v + lastre * 1000; // El lastre manda sobre las reps.
      if (valor > (mejor[x.ejercicio] ?? -1)) mejor[x.ejercicio] = valor;
    }
    for (final m in mejor.entries) {
      (res[m.key] ??= []).add((s.dia, m.value));
    }
  }
  return res;
}

/// Ejercicios estancados: sus últimas 3 sesiones no superan la mejor de las
/// anteriores (necesita al menos 4 sesiones del ejercicio).
List<String> estancados(List<Sesion> sesiones) {
  final res = <String>[];
  for (final e in _mejoresPorEjercicio(sesiones).entries) {
    final xs = e.value;
    if (xs.length < 4) continue;
    final previas = xs.sublist(0, xs.length - 3).map((x) => x.$2);
    final mejorPrevia = previas.reduce((a, b) => a > b ? a : b);
    final ultimas = xs.sublist(xs.length - 3).map((x) => x.$2);
    if (ultimas.every((v) => v <= mejorPrevia)) res.add(e.key);
  }
  res.sort();
  return res;
}

/// Semanas seguidas (hasta la pasada) con al menos 2 entrenos.
int semanasSeguidasEntrenando(Set<DateTime> dias, DateTime hoyLima) {
  var lunes = lunesDe(diaDe(hoyLima)).subtract(const Duration(days: 7));
  var n = 0;
  while (true) {
    final fin = lunes.add(const Duration(days: 7));
    final cuantos = dias
        .where((d) => !d.isBefore(lunes) && d.isBefore(fin))
        .length;
    if (cuantos < 2) break;
    n++;
    lunes = lunes.subtract(const Duration(days: 7));
  }
  return n;
}

class SugerenciaDescarga {
  const SugerenciaDescarga(this.motivo);
  final String motivo;
}

/// Si toca una semana suave: 6+ semanas seguidas fuertes, o 2+ ejercicios
/// estancados con 4+ semanas seguidas. Nunca si ya estás en una.
SugerenciaDescarga? sugerirDescarga({
  required Set<DateTime> dias,
  required List<Sesion> sesiones,
  required DateTime hoyLima,
  DateTime? semanaSuave,
}) {
  final lunes = lunesDe(diaDe(hoyLima));
  if (semanaSuave != null && !semanaSuave.isBefore(lunes)) return null;
  final seguidas = semanasSeguidasEntrenando(dias, hoyLima);
  final est = estancados(sesiones);
  if (seguidas >= 6) {
    return SugerenciaDescarga(
      'Llevas $seguidas semanas seguidas dándole. Una semana suave (mitad de '
      'series, sin ir al fallo) recarga y luego subes más.',
    );
  }
  if (seguidas >= 4 && est.length >= 2) {
    return SugerenciaDescarga(
      'Llevas 3 sesiones sin mejorar en ${est.take(2).join(' y ')}. Una '
      'semana suave suele destrabarlo.',
    );
  }
  return null;
}

/// Si esta semana es suave (lunes guardado = lunes de hoy).
bool enSemanaSuave(DateTime? semanaSuave, DateTime hoyLima) =>
    semanaSuave != null && semanaSuave == lunesDe(diaDe(hoyLima));

/// La rutina en versión suave: la mitad de las series (mínimo 1).
List<EjercicioRutina> versionSuave(List<EjercicioRutina> xs) => [
  for (final e in xs) e.copyWith(series: (e.series / 2).ceil().clamp(1, 20)),
];

/// Versión de día malo (unos 10 min): los 3 primeros ejercicios, 2 series,
/// descanso corto. Mejor poco que nada: la racha se mantiene.
List<EjercicioRutina> versionCorta(List<EjercicioRutina> xs) => [
  for (final e in xs.take(3))
    e.copyWith(
      series: e.series < 2 ? e.series : 2,
      descansoSeg: e.descansoSeg > 60 ? 60 : e.descansoSeg,
    ),
];

// ---------------------------------------------------------------------------
// Listo para entrenar (con el sueño)
// ---------------------------------------------------------------------------

enum Disposicion { aTope, normal, ligera }

class ListoParaEntrenar {
  const ListoParaEntrenar(this.disposicion, this.texto);
  final Disposicion disposicion;
  final String texto;
}

/// Con las horas que dormiste anoche: menos de 6 h, ligera (menos series,
/// sin buscar récords); 7 h o más, a tope.
ListoParaEntrenar? listoParaEntrenar(Duration? dormido) {
  if (dormido == null) return null;
  final h = dormido.inMinutes / 60;
  final txt = duracionTexto(dormido);
  if (h < 6) {
    return ListoParaEntrenar(
      Disposicion.ligera,
      'Dormiste $txt. Hoy mejor versión ligera: mitad de series y sin '
      'buscar récords.',
    );
  }
  if (h < 7) {
    return ListoParaEntrenar(
      Disposicion.normal,
      'Dormiste $txt. Entrena normal, sin ir al fallo.',
    );
  }
  return ListoParaEntrenar(
    Disposicion.aTope,
    'Dormiste $txt. Buen día para buscar un récord.',
  );
}

// ---------------------------------------------------------------------------
// Series por músculo a la semana
// ---------------------------------------------------------------------------

enum Musculo {
  pecho('Pecho'),
  espalda('Espalda'),
  hombros('Hombros'),
  brazos('Brazos'),
  piernas('Piernas'),
  core('Core');

  const Musculo(this.etiqueta);
  final String etiqueta;
}

/// Rango semanal de series que más rinde (por grupo).
const rangoSeriesSemana = (min: 10, max: 20);

const _musculosProgresion = <String, List<Musculo>>{
  'flexion': [Musculo.pecho, Musculo.brazos, Musculo.hombros],
  'dominada': [Musculo.espalda, Musculo.brazos],
  'fondo': [Musculo.pecho, Musculo.brazos],
  'vertical': [Musculo.hombros, Musculo.brazos],
  'muscleup': [Musculo.espalda, Musculo.pecho, Musculo.brazos],
  'frontlever': [Musculo.espalda, Musculo.core],
  'sentadilla': [Musculo.piernas],
  'lsit': [Musculo.core],
  'piernascolgado': [Musculo.core],
  'dragonflag': [Musculo.core],
  'plancha': [Musculo.core],
};

const _musculosPalabra = <(String, List<Musculo>)>[
  ('muscle', [Musculo.espalda, Musculo.pecho, Musculo.brazos]),
  ('dominada', [Musculo.espalda, Musculo.brazos]),
  ('remo', [Musculo.espalda, Musculo.brazos]),
  ('jal', [Musculo.espalda, Musculo.brazos]),
  ('lever', [Musculo.espalda, Musculo.core]),
  ('pike', [Musculo.hombros, Musculo.brazos]),
  ('vertical', [Musculo.hombros, Musculo.brazos]),
  ('hspu', [Musculo.hombros, Musculo.brazos]),
  ('flexi', [Musculo.pecho, Musculo.brazos, Musculo.hombros]),
  ('fondo', [Musculo.pecho, Musculo.brazos]),
  ('press', [Musculo.pecho, Musculo.brazos]),
  ('sentadilla', [Musculo.piernas]),
  ('pistol', [Musculo.piernas]),
  ('zancada', [Musculo.piernas]),
  ('búlgara', [Musculo.piernas]),
  ('bulgara', [Musculo.piernas]),
  ('puente', [Musculo.piernas]),
  ('gemelo', [Musculo.piernas]),
  ('plancha', [Musculo.core]),
  ('l-sit', [Musculo.core]),
  ('hollow', [Musculo.core]),
  ('abdominal', [Musculo.core]),
  ('elevaci', [Musculo.core]),
  ('dragon', [Musculo.core]),
  ('curl', [Musculo.brazos]),
];

/// Músculos de una serie: primero el principal.
List<Musculo> musculosDe(String ejercicio, String? progresion) {
  final p = _musculosProgresion[progresion];
  if (p != null) return p;
  final n = ejercicio.toLowerCase();
  for (final (palabra, ms) in _musculosPalabra) {
    if (n.contains(palabra)) return ms;
  }
  return const [];
}

/// Series de la semana de [hoyLima] por músculo: el principal cuenta 1 y
/// los secundarios media (como Hevy).
Map<Musculo, double> seriesPorMusculo(List<Sesion> sesiones, DateTime hoyLima) {
  final lunes = lunesDe(diaDe(hoyLima));
  final fin = lunes.add(const Duration(days: 7));
  final res = {for (final m in Musculo.values) m: 0.0};
  for (final s in sesiones) {
    if (s.dia.isBefore(lunes) || !s.dia.isBefore(fin)) continue;
    for (final x in s.series) {
      final ms = musculosDe(x.ejercicio, x.progresion);
      for (final (i, m) in ms.indexed) {
        res[m] = res[m]! + (i == 0 ? 1 : 0.5);
      }
    }
  }
  return res;
}

// ---------------------------------------------------------------------------
// Calentamiento y técnica
// ---------------------------------------------------------------------------

/// Calentamiento de 5 minutos según lo que toca (calistenia en casa: las
/// muñecas y los hombros primero, que es donde más se lesiona).
List<String> calentamientoPara(Enfoque enfoque) {
  const base = [
    'Círculos de muñecas y apoyo en palmas: 30 s',
    'Rotaciones de hombros y brazos: 30 s',
  ];
  return switch (enfoque) {
    Enfoque.empuje => [
      ...base,
      'Flexiones escapulares: 10',
      'Flexiones fáciles (inclinadas): 8',
      'Pike suave en el sitio: 30 s',
    ],
    Enfoque.tiron => [
      ...base,
      'Colgado activo (escápulas abajo): 20 s',
      'Dominadas escapulares: 8',
      'Remo australiano fácil: 8',
    ],
    Enfoque.piernas => [
      'Movilidad de tobillos y caderas: 45 s',
      'Sentadillas lentas sin peso: 12',
      'Zancadas alternas: 8 por lado',
      'Puente de glúteo: 12',
    ],
    Enfoque.core => [
      ...base,
      'Gato-camello: 8',
      'Hollow fácil (rodillas recogidas): 20 s',
    ],
    Enfoque.completo || Enfoque.otro => [
      ...base,
      'Sentadillas lentas: 10',
      'Flexiones escapulares: 10',
      'Colgado activo: 20 s',
    ],
  };
}

/// La técnica clave de cada progresión (una frase, para leer entre series).
String? tecnicaDe(String? progresion) => switch (progresion) {
  'flexion' => 'Cuerpo en tabla, codos a 45°, pecho al piso.',
  'dominada' => 'Escápulas abajo primero; pecho a la barra, baja controlado.',
  'fondo' => 'Hombros lejos de las orejas, baja hasta 90°.',
  'vertical' => 'Manos al ancho de hombros, cabeza en triángulo con las manos.',
  'muscleup' => 'Tirón explosivo a la cadera, pasa las muñecas rápido.',
  'frontlever' => 'Brazos rectos, escápulas abajo, glúteos apretados.',
  'sentadilla' => 'Rodillas siguen la punta del pie, talones al piso.',
  'lsit' => 'Empuja el piso, hombros abajo, piernas bloqueadas.',
  'piernascolgado' => 'Sin balanceo: sube con el abdomen, baja lento.',
  'dragonflag' => 'Cuerpo rígido como tabla; baja en 3 segundos.',
  'plancha' => 'Pelvis en retroversión, glúteos y abdomen apretados.',
  _ => null,
};

/// Cuántas horas dormiste la última noche completa de [noches] (de SUEÑO),
/// si fue anoche o antenoche. Fechas sin zona, en hora de Lima.
Duration? suenoDeAnoche(
  List<({DateTime noche, Duration? dormido})> noches,
  DateTime hoyLima,
) {
  final hoy = diaDe(hoyLima);
  ({DateTime noche, Duration? dormido})? mejor;
  for (final n in noches) {
    if (n.dormido == null) continue;
    final dias = hoy.difference(diaDe(n.noche)).inDays;
    if (dias < 0 || dias > 1) continue;
    if (mejor == null || n.noche.isAfter(mejor.noche)) mejor = n;
  }
  return mejor?.dormido;
}
