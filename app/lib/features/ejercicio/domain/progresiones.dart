/// Progresiones de calistenia: escaleras de variantes de la más fácil a la
/// más dura. Al cumplir la meta del nivel en todas las series de una sesión,
/// Matix sugiere subir. Catálogo fijo en la app; el nivel de cada usuario se
/// guarda en `ejercicio_progresiones` (0100).
library;

import 'rutina.dart';

class NivelProgresion {
  const NivelProgresion(
    this.nombre, {
    this.meta = 12,
    this.series = 3,
    this.tipo = TipoEjercicio.reps,
  });

  final String nombre;

  /// Repeticiones (o segundos si [tipo] es tiempo) por serie para subir.
  final int meta;
  final int series;
  final TipoEjercicio tipo;

  String get metaTexto =>
      tipo == TipoEjercicio.tiempo ? '$series × $meta s' : '$series × $meta';
}

class Progresion {
  const Progresion(this.clave, this.nombre, this.niveles, {this.porLado});

  final String clave;
  final String nombre;
  final List<NivelProgresion> niveles;

  /// Niveles (índices) que son por lado.
  final Set<int>? porLado;

  int get ultimo => niveles.length - 1;

  NivelProgresion nivel(int i) => niveles[i.clamp(0, ultimo)];

  bool esPorLado(int i) => porLado?.contains(i.clamp(0, ultimo)) ?? false;
}

const _t = TipoEjercicio.tiempo;

/// El catálogo. Las claves no cambian nunca (se guardan en la base).
const progresiones = <Progresion>[
  Progresion(
    'flexion',
    'Flexiones',
    [
      NivelProgresion('Flexión en pared', meta: 20),
      NivelProgresion('Flexión inclinada', meta: 15),
      NivelProgresion('Flexión normal', meta: 15),
      NivelProgresion('Flexión diamante', meta: 12),
      NivelProgresion('Flexión arquero', meta: 8),
      NivelProgresion('Pseudo planche push-up', meta: 10),
      NivelProgresion('Flexión a una mano asistida', meta: 6),
    ],
    porLado: {4, 6},
  ),
  Progresion(
    'dominada',
    'Dominadas',
    [
      NivelProgresion('Remo australiano', meta: 15),
      NivelProgresion('Dominada negativa', meta: 6),
      NivelProgresion('Dominada', meta: 10),
      NivelProgresion('Dominada lastrada', meta: 5, series: 4),
      NivelProgresion('Dominada arquero', meta: 6),
      NivelProgresion('Dominada a una mano asistida', meta: 4),
    ],
    porLado: {4, 5},
  ),
  Progresion('fondo', 'Fondos', [
    NivelProgresion('Fondo en silla', meta: 15),
    NivelProgresion('Fondo negativo en paralelas', meta: 8),
    NivelProgresion('Fondo en paralelas', meta: 12),
    NivelProgresion('Fondo lastrado', meta: 6, series: 4),
  ]),
  Progresion('vertical', 'Empuje vertical (hacia HSPU)', [
    NivelProgresion('Pike push-up', meta: 12),
    NivelProgresion('Pike push-up elevada', meta: 10),
    NivelProgresion('Handstand push-up negativa en pared', meta: 5),
    NivelProgresion('Handstand push-up en pared', meta: 6),
    NivelProgresion('Handstand push-up libre', meta: 3),
  ]),
  Progresion('muscleup', 'Muscle-up', [
    NivelProgresion('Dominada explosiva', meta: 6),
    NivelProgresion('Chest-to-bar pull-up', meta: 5),
    NivelProgresion('Muscle-up con salto desde la silla', meta: 5),
    NivelProgresion('Muscle-up negativo', meta: 4),
    NivelProgresion('Muscle-up', meta: 3),
  ]),
  Progresion('frontlever', 'Front lever', [
    NivelProgresion('Tuck front lever', meta: 15, tipo: _t),
    NivelProgresion('Advanced tuck front lever', meta: 12, tipo: _t),
    NivelProgresion('Front lever a una pierna', meta: 10, tipo: _t),
    NivelProgresion('Straddle front lever', meta: 8, tipo: _t),
    NivelProgresion('Front lever', meta: 6, tipo: _t),
  ]),
  Progresion(
    'sentadilla',
    'Piernas',
    [
      NivelProgresion('Sentadilla', meta: 25),
      NivelProgresion('Sentadilla búlgara', meta: 12),
      NivelProgresion('Pistol asistida', meta: 8),
      NivelProgresion('Pistol squat', meta: 6),
      NivelProgresion('Shrimp squat', meta: 6),
    ],
    porLado: {1, 2, 3, 4},
  ),
  Progresion('lsit', 'L-sit', [
    NivelProgresion('Tuck sit', meta: 20, tipo: _t),
    NivelProgresion('L-sit a una pierna', meta: 15, tipo: _t),
    NivelProgresion('L-sit', meta: 20, tipo: _t),
    NivelProgresion('V-sit en progresión', meta: 8, tipo: _t),
  ]),
  Progresion('piernascolgado', 'Core colgado', [
    NivelProgresion('Rodillas al pecho colgado', meta: 15),
    NivelProgresion('Elevación de piernas colgado', meta: 12),
    NivelProgresion('Toes to bar', meta: 10),
  ]),
  Progresion('dragonflag', 'Dragon flag', [
    NivelProgresion('Dragon flag con rodillas', meta: 8),
    NivelProgresion('Dragon flag negativo', meta: 6),
    NivelProgresion('Dragon flag', meta: 6),
  ]),
  Progresion('plancha', 'Plancha', [
    NivelProgresion('Plancha', meta: 60, tipo: _t),
    NivelProgresion(
      'Plancha con brazos extendidos al frente',
      meta: 45,
      tipo: _t,
    ),
    NivelProgresion('Hollow hold', meta: 40, tipo: _t),
  ]),
];

Progresion? progresionDe(String? clave) {
  if (clave == null) return null;
  for (final p in progresiones) {
    if (p.clave == clave) return p;
  }
  return null;
}

/// Lo que se hizo de UN ejercicio en una sesión (para decidir si subir).
class SerieHecha {
  const SerieHecha({this.reps, this.segundos});
  final int? reps;
  final int? segundos;

  int valor(TipoEjercicio tipo) =>
      (tipo == TipoEjercicio.tiempo ? segundos : reps) ?? 0;
}

/// Si con estas series cumplió la meta del nivel: al menos tantas series como
/// pide el nivel, y TODAS las que cuentan llegan a la meta.
bool cumpleNivel(NivelProgresion nivel, List<SerieHecha> series) {
  if (series.length < nivel.series) return false;
  final mejores = [...series.map((s) => s.valor(nivel.tipo))]
    ..sort((a, b) => b.compareTo(a));
  return mejores.take(nivel.series).every((v) => v >= nivel.meta);
}

class SugerenciaNivel {
  const SugerenciaNivel({
    required this.progresion,
    required this.desde,
    required this.hacia,
  });
  final Progresion progresion;
  final int desde;
  final int hacia;

  String get texto =>
      'Cumpliste ${progresion.nivel(desde).metaTexto} en '
      '${progresion.nivel(desde).nombre}. Ya puedes pasar a '
      '${progresion.nivel(hacia).nombre}.';
}

/// El nivel que sigue sin proponer peso extra: salta las variantes
/// lastradas (quien quiera lastre las elige a mano). `null` si no hay más.
int? siguienteNivel(Progresion p, int nivel) {
  for (var i = nivel + 1; i <= p.ultimo; i++) {
    if (!esLastrado(p, i)) return i;
  }
  return null;
}

bool esLastrado(Progresion p, int nivel) =>
    p.nivel(nivel).nombre.contains('lastrad');

/// La sugerencia de subir de nivel, o `null` si todavía no toca (o ya está
/// en el último).
SugerenciaNivel? sugerirSubida(
  String clave,
  int nivelActual,
  List<SerieHecha> series,
) {
  final p = progresionDe(clave);
  if (p == null) return null;
  final hacia = siguienteNivel(p, nivelActual);
  if (hacia == null) return null;
  if (!cumpleNivel(p.nivel(nivelActual), series)) return null;
  return SugerenciaNivel(progresion: p, desde: nivelActual, hacia: hacia);
}

/// El ejercicio concreto que toca: si tiene progresión, el nombre y la meta
/// salen del nivel (fijo de la rutina o el actual del usuario).
EjercicioRutina resolverEjercicio(EjercicioRutina e, Map<String, int> niveles) {
  final p = progresionDe(e.progresion);
  if (p == null) return e;
  final fijo = e.nivel != null;
  final i = (e.nivel ?? niveles[p.clave] ?? 0).clamp(0, p.ultimo);
  final n = p.nivel(i);
  // Nivel fijo (plantilla con variante elegida): manda la prescripción de la
  // rutina. Nivel del usuario: la meta sale del nivel.
  if (fijo) {
    return e.copyWith(nombre: n.nombre, tipo: n.tipo, nivel: i);
  }
  return e.copyWith(
    nombre: n.nombre,
    tipo: n.tipo,
    nivel: i,
    porLado: p.esPorLado(i),
    repsMax: n.tipo == TipoEjercicio.reps ? n.meta : e.repsMax,
    repsMin: n.tipo == TipoEjercicio.reps && e.repsMin > n.meta
        ? n.meta
        : e.repsMin,
    segundos: n.tipo == TipoEjercicio.tiempo ? n.meta : e.segundos,
  );
}
