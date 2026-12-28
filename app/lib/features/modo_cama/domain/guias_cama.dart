/// Lo que Matix hace contigo para dormir: respirar juntos, aflojar el cuerpo y
/// contarte algo tranquilo. Todo está escrito aquí (sin IA ni internet). Puro.
library;

import 'frases_cama.dart' show planoCama, sinLlamadoCama;

enum GuiaCama { respirar, cuerpo, relato }

/// La respiración: 4 segundos para tomar aire y 6 para soltarlo, 2 minutos.
const Duration kTomaAire = Duration(seconds: 4);
const Duration kSuelta = Duration(seconds: 6);
const int kRespiraciones = 12;

/// Las primeras van con voz; después solo Matix y una vibración suave.
const int kRespiracionesConVoz = 3;

/// Una línea de la guía y el silencio que le sigue.
typedef PasoGuia = ({String voz, int silencio});

const List<PasoGuia> kGuiaCuerpo = [
  (voz: 'Acomódate y suelta el peso en la cama.', silencio: 6),
  (voz: 'Aprieta los dedos de los pies. Ahora suéltalos.', silencio: 7),
  (voz: 'Deja caer las piernas. Que pesen.', silencio: 8),
  (voz: 'Afloja la barriga. No tienes que sostener nada.', silencio: 8),
  (voz: 'Sube los hombros hacia las orejas. Y suelta.', silencio: 7),
  (voz: 'Cierra las manos con fuerza. Y ábrelas despacio.', silencio: 8),
  (voz: 'Afloja el cuello. La almohada te sostiene.', silencio: 8),
  (voz: 'Separa un poquito los dientes. Suelta la mandíbula.', silencio: 8),
  (voz: 'Alisa la frente. Deja quietos los ojos.', silencio: 9),
  (voz: 'Todo el cuerpo pesa. Quédate así.', silencio: 10),
];

/// Relatos sin sorpresas ni final que esperar: aburridos a propósito.
const List<({String titulo, List<String> lineas})> kRelatos = [
  (
    titulo: 'La caleta',
    lineas: [
      'Es de noche en una caleta chiquita. Ya guardaron todos los botes.',
      'El mar llega despacio, toca la arena y se regresa.',
      'Hay un bote azul amarrado al muelle. Se mece un poco a la derecha.',
      'Y un poco a la izquierda.',
      'Una luz amarilla queda prendida en la última casa.',
      'Alguien pone a secar una red. La estira sin apuro.',
      'El viento huele a sal y está tibio.',
      'Se apaga la luz de la última casa.',
      'El bote azul sigue meciéndose, cada vez más suave.',
      'El mar llega. Y se regresa.',
    ],
  ),
  (
    titulo: 'El tren de noche',
    lineas: [
      'Vas en un tren que cruza la sierra de noche. Tienes una manta gruesa.',
      'No hay que bajarse en ninguna parte. El tren conoce el camino.',
      'Por la ventana pasa un cerro oscuro. Después pasa otro.',
      'Las ruedas suenan siempre igual, parejo, parejo.',
      'A lo lejos hay un pueblo con tres luces.',
      'Las tres luces se van quedando atrás.',
      'El tren entra en una curva larga, muy larga.',
      'Adentro hace calorcito y nadie habla.',
      'Pasa un cerro más. Y el tren sigue, parejo.',
      'Falta mucho para llegar. Puedes cerrar los ojos.',
    ],
  ),
  (
    titulo: 'La panadería antes del pan',
    lineas: [
      'Es tarde y la panadería del barrio está cerrada.',
      'Adentro, la masa descansa en una mesa larga, tapada con un paño.',
      'No hay nada que hacerle. Solo esperar.',
      'La masa crece despacito, sin que nadie la mire.',
      'El horno guarda un poco de calor del día.',
      'En la repisa hay frascos con harina, azúcar y canela.',
      'Todo está limpio y en su sitio.',
      'Afuera pasa un auto, lejos. Después, nada.',
      'La masa sigue creciendo bajo el paño.',
      'Mañana habrá pan. Ahora todo descansa.',
    ],
  ),
  (
    titulo: 'La garúa',
    lineas: [
      'Cae una garúa finita sobre los techos de la ciudad.',
      'Es tan suave que casi no suena.',
      'Las hojas del parque se van mojando una por una.',
      'Un gato se acomoda debajo de una banca y cierra los ojos.',
      'Los postes dibujan círculos de luz en la vereda.',
      'Las ventanas se apagan, primero una, después otra.',
      'La garúa sigue, sin apuro, igual que hace un rato.',
      'Tú estás adentro, seco y abrigado.',
      'No hay que ir a ningún lado.',
      'Sigue cayendo la garúa, finita, sobre los techos.',
    ],
  ),
  (
    titulo: 'La laguna',
    lineas: [
      'Hay una laguna quieta, arriba, entre los cerros.',
      'El agua está tan tranquila que tiene estrellas adentro.',
      'En la orilla crece un pasto suave, bajito.',
      'Una llama se echa y dobla las patas despacio.',
      'Pasa un poco de viento y las estrellas del agua tiemblan.',
      'El viento se va. Las estrellas vuelven a su sitio.',
      'El aire es frío, pero tú tienes tres mantas encima.',
      'Los cerros están donde siempre, sin moverse.',
      'La laguna sigue quieta.',
      'Una estrella. Otra más. Y el agua tranquila.',
    ],
  ),
];

/// El que toca, sin repetir hasta darles la vuelta a todos.
({String titulo, List<String> lineas}) relatoDe(int turno) =>
    kRelatos[turno.abs() % kRelatos.length];

const kOfreceGuia =
    'No pasa nada, no mires la hora. ¿Respiramos, te aflojo el cuerpo o te '
    'cuento algo?';

/// La respuesta a [kOfreceGuia]. null = no eligió ninguna.
GuiaCama? guiaElegida(String dicho) {
  final n = sinLlamadoCama(planoCama(dicho));
  if (RegExp(r'\b(?:cuerpo|aflo\w+|relaj\w+|segund[oa])\b').hasMatch(n)) {
    return GuiaCama.cuerpo;
  }
  if (RegExp(
    r'\b(?:cuent\w+|historia|relato|algo|tercer[oa]?|ultim[oa])\b',
  ).hasMatch(n)) {
    return GuiaCama.relato;
  }
  if (RegExp(
    r'\brespir\w+\b|\bprimer[oa]?\b|^(?:si|ya|dale|ok|okey|bueno|claro|cualquiera|lo que sea|el que quieras)$',
  ).hasMatch(n)) {
    return GuiaCama.respirar;
  }
  return null;
}

// ── En qué parte de la noche estamos ─────────────────────────────────────

enum MomentoCama {
  /// Falta más de una hora para dormir (o no se sabe).
  temprano,

  /// Falta una hora o menos.
  cerca,

  /// Ya pasó la hora.
  tarde,

  /// Ya se había dormido, o son más de las 12: poca luz y nada de apuro.
  madrugada,

  /// Ya es de día.
  manana,
}

/// [ahora], [dormir] y [alarma] son instantes; [hora], la de Lima.
MomentoCama momentoCama({
  required DateTime ahora,
  required int hora,
  required bool yaDormia,
  DateTime? dormir,
  DateTime? alarma,
}) {
  final faltaAlarma =
      alarma != null && ahora.isBefore(alarma) && hora < 9 && hora >= 5;
  if (hora < 5 || faltaAlarma || (yaDormia && hora >= 19)) {
    return MomentoCama.madrugada;
  }
  if (hora < 12) return MomentoCama.manana;
  if (dormir == null) return MomentoCama.temprano;
  if (!ahora.isBefore(dormir)) return MomentoCama.tarde;
  return dormir.difference(ahora) <= const Duration(hours: 1)
      ? MomentoCama.cerca
      : MomentoCama.temprano;
}

/// "20 minutos", "1 hora", "1 hora y 10".
String faltaCorta(Duration d) {
  final m = d.inMinutes < 1 ? 1 : d.inMinutes;
  if (m < 60) return m == 1 ? '1 minuto' : '$m minutos';
  final h = m ~/ 60;
  final r = m % 60;
  return '$h ${h == 1 ? 'hora' : 'horas'}${r == 0 ? '' : ' y $r'}';
}

/// Lo que se lee en reposo, según la hora. null = la ayuda de siempre.
String? saludoCama(MomentoCama m, {DateTime? dormir, required DateTime ahora}) {
  switch (m) {
    case MomentoCama.temprano:
      if (dormir == null) return null;
      final falta = dormir.difference(ahora);
      if (falta.isNegative || falta > const Duration(hours: 4)) return null;
      return 'Te quedan ${faltaCorta(falta)} para dormir. Toca y háblame.';
    case MomentoCama.cerca:
      return 'Te quedan ${faltaCorta(dormir!.difference(ahora))}. Toca y dime: '
          'ayúdame a dormir.';
    case MomentoCama.tarde:
      return 'Ya es tu hora. Toca y dime buenas noches.';
    case MomentoCama.madrugada:
      return 'Todavía es de noche. Si no te duermes, toca y dime.';
    case MomentoCama.manana:
      return 'Buenos días. Toca y te digo qué tienes hoy.';
  }
}

/// Lo que se ofrece para tocar. Pasada la hora no se proponen más temas.
List<String> ofrecerCama(
  MomentoCama m, {
  required bool yaDormia,
  required List<String> aprendidas,
}) => switch (m) {
  MomentoCama.temprano => aprendidas,
  MomentoCama.cerca => [
    'ayúdame a dormir',
    ...aprendidas.where((t) => planoCama(t) != 'ayudame a dormir').take(2),
  ],
  MomentoCama.madrugada when yaDormia => const [
    'no puedo dormir',
    'respira conmigo',
    'pon lluvia',
  ],
  MomentoCama.tarde || MomentoCama.madrugada => const [
    'me voy a dormir',
    'respira conmigo',
    'cuéntame algo',
  ],
  MomentoCama.manana => const ['qué tengo hoy'],
};
