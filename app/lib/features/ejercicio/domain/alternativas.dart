/// Alternativas de cada ejercicio, solo con el equipo de casa: barra,
/// paralelas, silla y piso (la pared cuenta como piso). Sirven para cambiar
/// un ejercicio en pleno entreno (te molesta algo, quieres variar o te
/// queda muy fácil o muy difícil) y en el editor de rutinas. Puro.
library;

import 'rutina.dart';

enum Equipo {
  barra('Barra'),
  paralelas('Paralelas'),
  silla('Silla'),
  piso('Piso');

  const Equipo(this.etiqueta);
  final String etiqueta;
}

/// Todo lo que hay en casa.
const equipoDeCasa = Equipo.values;

enum Dificultad {
  masFacil('Más fácil'),
  parecido('Parecido'),
  masDuro('Más duro');

  const Dificultad(this.etiqueta);
  final String etiqueta;
}

class Alternativa {
  const Alternativa(
    this.nombre,
    this.equipo,
    this.dificultad,
    this.tecnica, {
    this.porLado = false,
  });

  final String nombre;
  final List<Equipo> equipo;
  final Dificultad dificultad;

  /// La clave para hacerla bien; pasa a ser la nota del ejercicio.
  final String tecnica;
  final bool porLado;

  String get equipoTexto => equipo.map((e) => e.etiqueta).join(' y ');
}

/// Un grupo: ejercicios intercambiables entre sí (mismo músculo y patrón),
/// todos medidos igual.
class _Grupo {
  const _Grupo(this.palabras, this.tipo, this.opciones, {this.progresiones});
  final List<String> palabras;
  final TipoEjercicio tipo;
  final List<Alternativa> opciones;
  final Set<String>? progresiones;
}

const _b = [Equipo.barra];
const _p = [Equipo.paralelas];
const _s = [Equipo.silla];
const _f = [Equipo.piso];
const _ps = [Equipo.paralelas, Equipo.silla];
const _bs = [Equipo.barra, Equipo.silla];
const _facil = Dificultad.masFacil;
const _igual = Dificultad.parecido;
const _duro = Dificultad.masDuro;
const _r = TipoEjercicio.reps;
const _t = TipoEjercicio.tiempo;

/// El orden importa: los más específicos primero ("scapular pull-ups"
/// antes que "pull-up", "pike" antes que "push-up"; los circuitos antes
/// que todo porque nombran otros ejercicios).
const _grupos = <_Grupo>[
  _Grupo(
    ['circuito', 'burpee', 'escalador'],
    TipoEjercicio.rondas,
    [
      Alternativa(
        'Circuito: sentadillas + flexiones',
        _f,
        _facil,
        'Ritmo constante; respira en cada rep.',
      ),
      Alternativa(
        'Circuito: burpees + escaladores',
        _f,
        _igual,
        'Pecho al piso en el burpee; rodillas rápidas.',
      ),
      Alternativa(
        'Circuito: fondos + rodillas al pecho en las paralelas',
        _p,
        _igual,
        'Sin bajarte de las paralelas entre ejercicios.',
      ),
      Alternativa(
        'Circuito: burpee con dominada + rodillas al pecho',
        _b,
        _duro,
        'Del burpee saltas a la barra.',
      ),
    ],
  ),
  _Grupo(
    ['scapular pull', 'retraccion escapular'],
    _r,
    [
      Alternativa(
        'Retracción escapular en las paralelas',
        _p,
        _facil,
        'Brazos estirados; solo junta y baja los omóplatos.',
      ),
      Alternativa(
        'Scapular pull-ups',
        _b,
        _igual,
        'Brazos rectos; sube el cuerpo bajando los hombros.',
      ),
      Alternativa(
        'Scapular pull-ups con pausa',
        _b,
        _duro,
        'Aguanta 2 segundos arriba con los omóplatos abajo.',
      ),
    ],
  ),
  _Grupo(
    ['scapular push', 'scapular dip'],
    _r,
    [
      Alternativa(
        'Scapular push-ups en la silla',
        _s,
        _facil,
        'Manos en la silla; separa y junta los omóplatos.',
      ),
      Alternativa(
        'Scapular push-ups',
        _f,
        _igual,
        'Brazos rectos; empuja el piso lejos al subir.',
      ),
      Alternativa(
        'Scapular dips en las paralelas',
        _p,
        _duro,
        'Brazos rectos; sube y baja solo con los hombros.',
      ),
    ],
  ),
  _Grupo(
    [
      'dead hang',
      'colgado activo',
      'colgado pasivo',
      'colgado a una',
      'colgado con rodillas',
    ],
    _t,
    [
      Alternativa(
        'Colgado pasivo',
        _b,
        _facil,
        'Suelta los hombros y respira; agarre firme.',
      ),
      Alternativa(
        'Dead hang activo',
        _b,
        _igual,
        'Hombros lejos de las orejas, abdomen apretado.',
      ),
      Alternativa(
        'Colgado con rodillas arriba',
        _b,
        _duro,
        'Rodillas a la cadera sin balancearte.',
      ),
      Alternativa(
        'Colgado a una mano alterno',
        _b,
        _duro,
        'La otra mano cerca, por si acaso.',
        porLado: true,
      ),
    ],
  ),
  _Grupo(
    ['front lever'],
    _t,
    [
      Alternativa(
        'Tuck front lever',
        _b,
        _facil,
        'Rodillas al pecho, brazos rectos, cadera a la altura de los hombros.',
      ),
      Alternativa(
        'Advanced tuck front lever',
        _b,
        _igual,
        'Espalda plana, rodillas lejos del pecho.',
      ),
      Alternativa(
        'Front lever a una pierna',
        _b,
        _igual,
        'Una pierna recogida; cadera sin caer.',
      ),
      Alternativa(
        'Straddle front lever',
        _b,
        _duro,
        'Piernas abiertas y rectas, cuerpo en línea.',
      ),
    ],
    progresiones: {'frontlever'},
  ),
  _Grupo(
    ['muscle', 'chest-to-bar', 'explosiva', 'transicion'],
    _r,
    [
      Alternativa(
        'Dominada explosiva',
        _b,
        _facil,
        'Tira fuerte y rápido; pecho a la barra.',
      ),
      Alternativa(
        'Chest-to-bar pull-up',
        _b,
        _igual,
        'Lleva el pecho, no el mentón, a la barra.',
      ),
      Alternativa(
        'Fondo en barra recta',
        _b,
        _igual,
        'Cuerpo un poco adelante; la barra a la cadera.',
      ),
      Alternativa(
        'Muscle-up con salto desde la silla',
        _bs,
        _igual,
        'Salta, tira y pasa las muñecas rápido sobre la barra.',
      ),
      Alternativa(
        'Muscle-up negativo',
        _b,
        _duro,
        'Arriba de la barra, baja lento por la transición.',
      ),
    ],
    progresiones: {'muscleup'},
  ),
  _Grupo(
    ['remo', 'australiano'],
    _r,
    [
      Alternativa(
        'Remo australiano con rodillas dobladas',
        _p,
        _facil,
        'Pies cerca; pecho a la barra.',
      ),
      Alternativa(
        'Remo australiano en las paralelas',
        _p,
        _igual,
        'Cuerpo recto como tabla, pecho a la barra.',
      ),
      Alternativa(
        'Remo australiano con pies en la silla',
        _ps,
        _duro,
        'Pies arriba en la silla; cadera sin caer.',
      ),
      Alternativa(
        'Remo australiano a un brazo',
        _p,
        _duro,
        'Pies abiertos para no girar.',
        porLado: true,
      ),
    ],
  ),
  _Grupo(
    ['dominada', 'chin', 'pull-up', 'pull up'],
    _r,
    [
      Alternativa(
        'Dominada negativa',
        _b,
        _facil,
        'Sube como sea (salta desde la silla) y baja en 5 segundos.',
      ),
      Alternativa(
        'Remo australiano en las paralelas',
        _p,
        _facil,
        'Cuerpo recto como tabla, pecho a la barra.',
      ),
      Alternativa(
        'Chin-up (palmas hacia ti)',
        _b,
        _igual,
        'Codos hacia las costillas; más bíceps.',
      ),
      Alternativa(
        'Dominada',
        _b,
        _igual,
        'Escápulas abajo primero; mentón sobre la barra.',
      ),
      Alternativa(
        'Dominada con tempo 3-1-1',
        _b,
        _duro,
        'Baja en 3, pausa 1 abajo, sube en 1.',
      ),
      Alternativa(
        'Dominada con pausa arriba',
        _b,
        _duro,
        'Mentón sobre la barra 2 segundos en cada rep.',
      ),
      Alternativa(
        'Dominada arquero',
        _b,
        _duro,
        'Un brazo tira y el otro va recto al costado.',
        porLado: true,
      ),
    ],
    progresiones: {'dominada'},
  ),
  _Grupo(
    ['fondo'],
    _r,
    [
      Alternativa(
        'Fondo en silla',
        _s,
        _facil,
        'Hombros lejos de las orejas; baja a 90 grados.',
      ),
      Alternativa(
        'Fondo negativo en las paralelas',
        _p,
        _facil,
        'Baja en 4 segundos; sube con los pies si hace falta.',
      ),
      Alternativa(
        'Fondo en paralelas',
        _p,
        _igual,
        'Pecho un poco adelante; hombro bajo el codo abajo.',
      ),
      Alternativa(
        'Flexión diamante',
        _f,
        _igual,
        'Manos juntas bajo el pecho; codos pegados.',
      ),
      Alternativa(
        'Fondo con pausa abajo',
        _p,
        _duro,
        'Aguanta 2 segundos abajo sin rebotar.',
      ),
      Alternativa(
        'Fondo en barra recta',
        _b,
        _duro,
        'Cuerpo un poco adelante; la barra a la cadera.',
      ),
    ],
    progresiones: {'fondo'},
  ),
  _Grupo(
    ['pike', 'handstand', 'hspu', 'pino'],
    _r,
    [
      Alternativa(
        'Pike push-up',
        _f,
        _facil,
        'Cadera alta; la cabeza va delante de las manos.',
      ),
      Alternativa(
        'Pike push-up con pies en la silla',
        _s,
        _igual,
        'Cadera sobre los hombros; codos a 45 grados.',
      ),
      Alternativa(
        'Pike push-up en las paralelas',
        _p,
        _duro,
        'Más rango: la cabeza baja entre las barras.',
      ),
      Alternativa(
        'Handstand push-up negativa en pared',
        _f,
        _duro,
        'Baja en 4 segundos; cabeza y manos en triángulo.',
      ),
    ],
    progresiones: {'vertical'},
  ),
  _Grupo(
    ['flexi', 'push-up', 'push up', 'planche'],
    _r,
    [
      Alternativa(
        'Flexión inclinada en la silla',
        _s,
        _facil,
        'Manos en la silla; cuerpo en línea.',
      ),
      Alternativa(
        'Flexión normal',
        _f,
        _igual,
        'Codos a 45 grados, pecho al piso.',
      ),
      Alternativa(
        'Flexión profunda en las paralelas',
        _p,
        _igual,
        'El pecho baja entre las barras.',
      ),
      Alternativa(
        'Flexión diamante',
        _f,
        _igual,
        'Manos juntas bajo el pecho; codos pegados.',
      ),
      Alternativa(
        'Flexión con pies en la silla',
        _s,
        _duro,
        'Abdomen apretado; no dejes caer la cadera.',
      ),
      Alternativa(
        'Flexión arquero',
        _f,
        _duro,
        'Un brazo empuja y el otro va recto al costado.',
        porLado: true,
      ),
      Alternativa(
        'Pseudo planche push-up',
        _f,
        _duro,
        'Manos a la altura de la cadera; hombros adelante.',
      ),
    ],
    progresiones: {'flexion'},
  ),
  _Grupo(
    ['toes to bar', 'colgado', 'rodillas al pecho', 'elevacion de piernas'],
    _r,
    [
      Alternativa(
        'Elevación de piernas en el piso',
        _f,
        _facil,
        'Espalda baja pegada al piso.',
      ),
      Alternativa(
        'Rodillas al pecho en las paralelas',
        _p,
        _facil,
        'Brazos rectos, hombros abajo; sin balanceo.',
      ),
      Alternativa(
        'Rodillas al pecho colgado',
        _b,
        _facil,
        'Sube las rodillas sin balancearte.',
      ),
      Alternativa(
        'Elevación de piernas en las paralelas',
        _p,
        _igual,
        'Piernas rectas hasta la cadera.',
      ),
      Alternativa(
        'Elevación de piernas colgado',
        _b,
        _igual,
        'Piernas rectas; baja lento.',
      ),
      Alternativa(
        'Toes to bar',
        _b,
        _duro,
        'Empuja la barra hacia abajo y lleva los pies a ella.',
      ),
      Alternativa(
        'Limpiaparabrisas colgado',
        _b,
        _duro,
        'Piernas arriba, gira de lado a lado lento.',
      ),
    ],
    progresiones: {'piernascolgado'},
  ),
  _Grupo(
    ['l-sit', 'tuck sit', 'v-sit'],
    _t,
    [
      Alternativa(
        'Tuck sit en dos sillas',
        _s,
        _facil,
        'Hombros abajo; rodillas al pecho.',
      ),
      Alternativa(
        'Tuck sit en las paralelas',
        _p,
        _facil,
        'Empuja las barras; rodillas al pecho.',
      ),
      Alternativa(
        'L-sit en las paralelas',
        _p,
        _igual,
        'Piernas rectas, puntas estiradas, hombros abajo.',
      ),
      Alternativa(
        'L-sit en el piso',
        _f,
        _duro,
        'Empuja el piso fuerte; sin espacio, más difícil.',
      ),
      Alternativa(
        'V-sit en progresión',
        _p,
        _duro,
        'Piernas más arriba que la cadera.',
      ),
    ],
    progresiones: {'lsit'},
  ),
  _Grupo(
    ['dragon'],
    _r,
    [
      Alternativa(
        'Hollow rocks',
        _f,
        _facil,
        'Cuerpo en banana; balancéate sin perder la forma.',
      ),
      Alternativa(
        'Dragon flag con rodillas',
        _ps,
        _facil,
        'Agarrado a la silla o a las paralelas; rodillas dobladas.',
      ),
      Alternativa(
        'Dragon flag negativo',
        _ps,
        _igual,
        'Cuerpo recto; baja en 5 segundos.',
      ),
      Alternativa(
        'Dragon flag',
        _ps,
        _duro,
        'Apoyo en los hombros, nunca en el cuello.',
      ),
    ],
    progresiones: {'dragonflag'},
  ),
  _Grupo(
    ['plancha lateral'],
    _t,
    [
      Alternativa(
        'Plancha lateral con rodilla apoyada',
        _f,
        _facil,
        'Cadera alta; codo bajo el hombro.',
        porLado: true,
      ),
      Alternativa(
        'Plancha lateral',
        _f,
        _igual,
        'Cuerpo en línea; cadera arriba.',
        porLado: true,
      ),
      Alternativa(
        'Plancha lateral con pies en la silla',
        _s,
        _duro,
        'Pies en la silla; no dejes caer la cadera.',
        porLado: true,
      ),
      Alternativa(
        'Plancha lateral con pierna arriba',
        _f,
        _duro,
        'Levanta la pierna de arriba y aguanta.',
        porLado: true,
      ),
    ],
  ),
  _Grupo(
    ['plancha', 'hollow'],
    _t,
    [
      Alternativa(
        'Plancha en rodillas',
        _f,
        _facil,
        'Cadera en línea; abdomen apretado.',
      ),
      Alternativa(
        'Plancha',
        _f,
        _igual,
        'Glúteos y abdomen apretados; no hundas la cadera.',
      ),
      Alternativa(
        'Hollow hold',
        _f,
        _igual,
        'Espalda baja pegada al piso; brazos atrás.',
      ),
      Alternativa(
        'Plancha con pies en la silla',
        _s,
        _duro,
        'Pies arriba; cuerpo como tabla.',
      ),
      Alternativa(
        'Plancha con brazos extendidos al frente',
        _f,
        _duro,
        'Manos más adelante que la cabeza.',
      ),
    ],
    progresiones: {'plancha'},
  ),
  _Grupo(
    ['pistol', 'shrimp'],
    _r,
    [
      Alternativa(
        'Pistol a la silla',
        _s,
        _facil,
        'Baja a sentarte con una pierna; sube sin impulso.',
        porLado: true,
      ),
      Alternativa(
        'Pistol asistida en las paralelas',
        _p,
        _facil,
        'Agárrate apenas; que trabaje la pierna.',
        porLado: true,
      ),
      Alternativa(
        'Pistol squat',
        _f,
        _igual,
        'Talón en el piso; rodilla sigue la punta del pie.',
        porLado: true,
      ),
      Alternativa(
        'Sentadilla búlgara (pie atrás en la silla)',
        _s,
        _igual,
        'Torso un poco adelante; rodilla de atrás casi al piso.',
        porLado: true,
      ),
      Alternativa(
        'Shrimp squat',
        _f,
        _duro,
        'Rodilla de atrás toca el piso suave.',
        porLado: true,
      ),
    ],
    progresiones: {'sentadilla'},
  ),
  _Grupo(
    ['bulgara', 'zancada', 'step-up', 'step up'],
    _r,
    [
      Alternativa(
        'Zancada atrás',
        _f,
        _facil,
        'Paso largo atrás; rodilla casi al piso.',
        porLado: true,
      ),
      Alternativa(
        'Step-up a la silla',
        _s,
        _igual,
        'Sube con la pierna de arriba, sin impulso de la otra.',
        porLado: true,
      ),
      Alternativa(
        'Sentadilla búlgara (pie atrás en la silla)',
        _s,
        _igual,
        'Torso un poco adelante; rodilla de atrás casi al piso.',
        porLado: true,
      ),
      Alternativa(
        'Pistol a la silla',
        _s,
        _duro,
        'Baja a sentarte con una pierna; sube sin impulso.',
        porLado: true,
      ),
      Alternativa(
        'Sentadilla búlgara con salto',
        _s,
        _duro,
        'Aterriza suave y baja de una.',
        porLado: true,
      ),
    ],
  ),
  _Grupo(
    ['sentadilla'],
    _r,
    [
      Alternativa(
        'Sentadilla a la silla',
        _s,
        _facil,
        'Toca la silla con los glúteos y sube.',
      ),
      Alternativa(
        'Sentadilla',
        _f,
        _igual,
        'Pecho arriba, rodillas afuera, talones abajo.',
      ),
      Alternativa(
        'Sentadilla con pausa abajo',
        _f,
        _igual,
        'Aguanta 2 segundos abajo.',
      ),
      Alternativa(
        'Sentadilla con salto',
        _f,
        _duro,
        'Aterriza suave y baja de una.',
      ),
      Alternativa(
        'Sentadilla búlgara (pie atrás en la silla)',
        _s,
        _duro,
        'Torso un poco adelante; rodilla de atrás casi al piso.',
        porLado: true,
      ),
    ],
  ),
  _Grupo(
    ['nordic', 'isquio'],
    _r,
    [
      Alternativa(
        'Puente de isquios con talones en la silla',
        _s,
        _facil,
        'Talones en la silla; sube la cadera apretando.',
      ),
      Alternativa(
        'Nordic curl negativo con pies bajo las paralelas',
        _p,
        _igual,
        'Cuerpo recto de rodillas a cabeza; baja lo más lento que puedas.',
      ),
      Alternativa(
        'Nordic curl asistido',
        _p,
        _igual,
        'Frena con los isquios; ayúdate con las manos abajo.',
      ),
      Alternativa(
        'Puente de isquios a una pierna en la silla',
        _s,
        _duro,
        'Un talón en la silla; cadera nivelada.',
        porLado: true,
      ),
    ],
  ),
  _Grupo(
    ['puente', 'gluteo', 'hip thrust'],
    _r,
    [
      Alternativa(
        'Puente de glúteo',
        _f,
        _facil,
        'Aprieta glúteos arriba 1 segundo.',
      ),
      Alternativa(
        'Puente de glúteo a una pierna',
        _f,
        _igual,
        'Cadera nivelada; empuja con el talón.',
        porLado: true,
      ),
      Alternativa(
        'Hip thrust con espalda en la silla',
        _s,
        _igual,
        'Mentón al pecho; cadera hasta la línea.',
      ),
      Alternativa(
        'Hip thrust a una pierna en la silla',
        _s,
        _duro,
        'Cadera nivelada; pausa arriba.',
        porLado: true,
      ),
    ],
  ),
  _Grupo(
    ['gemelo', 'pantorrilla'],
    _r,
    [
      Alternativa('Gemelos de pie', _f, _facil, 'Sube alto, baja lento.'),
      Alternativa(
        'Gemelos con pausa arriba',
        _f,
        _igual,
        'Aguanta 2 segundos en puntas.',
      ),
      Alternativa(
        'Gemelos a una pierna',
        _f,
        _duro,
        'Apóyate en la silla solo para el equilibrio.',
        porLado: true,
      ),
    ],
  ),
];

String _normal(String s) {
  const de = 'áéíóúüñÁÉÍÓÚÜÑ';
  const a = 'aeiouunAEIOUUN';
  final b = StringBuffer();
  for (final c in s.split('')) {
    final i = de.indexOf(c);
    b.write(i < 0 ? c : a[i]);
  }
  return b.toString().toLowerCase().trim();
}

_Grupo? _grupoDe(EjercicioRutina e) {
  final n = _normal(e.nombre);
  for (final g in _grupos) {
    if (g.palabras.any(n.contains)) return g;
  }
  if (e.progresion != null) {
    for (final g in _grupos) {
      if (g.progresiones?.contains(e.progresion) ?? false) return g;
    }
  }
  return null;
}

/// Lo que puedes hacer en vez de [e] con tu equipo, de más fácil a más
/// duro. Vacío si no hay (movilidad, por ejemplo).
List<Alternativa> alternativasDe(EjercicioRutina e) {
  final g = _grupoDe(e);
  if (g == null) return const [];
  final actual = _normal(e.nombre);
  final res = g.opciones.where((a) => _normal(a.nombre) != actual).toList();
  res.sort((a, b) => a.dificultad.index.compareTo(b.dificultad.index));
  return res;
}

/// [e] cambiado por [a]: mismas series, reps y descanso; nombre, técnica y
/// lado de la alternativa. Deja la progresión (las escaleras cuentan otro
/// ejercicio) y el lastre.
EjercicioRutina cambiarPor(EjercicioRutina e, Alternativa a) {
  final g = _grupoDe(e);
  final tipo = g?.tipo ?? e.tipo;
  return e.copyWith(
    nombre: a.nombre,
    tipo: tipo,
    porLado: a.porLado,
    lastre: false,
    nota: a.tecnica,
    quitarProgresion: true,
    quitarNivel: true,
  );
}
