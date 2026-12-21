/// "Mis porqués" y la motivación del día (sesión METAS, `0092_porques.sql`).
///
/// Las razones de fondo de Gian, con sus palabras: por qué quiere el dinero,
/// lo que no quiere volver a vivir, frases que lo empujan. Hoy muestra una al
/// día: primero las suyas; si tiene pocas, se intercalan con un banco propio
/// de frases cortas (sin IA y sin citas de nadie).
///
/// Todo es puro. Estos textos son muy personales: nunca van a logs.
library;

import '../../../widgets/matix_personaje.dart' show GestoMatix;

enum TipoPorque {
  porque('porque', 'Por qué lo hago', 'Mis porqués'),
  noQuiero(
    'no_quiero',
    'Lo que no quiero volver a vivir',
    'Lo que no quiero volver a vivir',
  ),
  frase('frase', 'Frase', 'Frases que me empujan');

  const TipoPorque(this.valor, this.etiqueta, this.seccion);

  /// Valor en la base (`porques.tipo`).
  final String valor;
  final String etiqueta;

  /// Título de su grupo en la lista.
  final String seccion;

  static TipoPorque desde(String? v) => switch (v) {
    'no_quiero' => noQuiero,
    'frase' => frase,
    _ => porque,
  };

  /// La pose de Matix que acompaña a este tipo de texto.
  GestoMatix get gesto => switch (this) {
    TipoPorque.porque => GestoMatix.piensa,
    TipoPorque.noQuiero => GestoMatix.normal,
    TipoPorque.frase => GestoMatix.feliz,
  };
}

class Porque {
  const Porque({
    required this.id,
    required this.texto,
    this.tipo = TipoPorque.porque,
    this.sobrePlata = false,
    this.metaId,
    this.finMetaId,
    this.creadoEn,
  });

  final String id;
  final String texto;
  final TipoPorque tipo;

  /// Se ve en todas las metas de plata.
  final bool sobrePlata;

  /// Ligado a una meta general (opcional).
  final String? metaId;

  /// Ligado a una meta de compra de Plata (opcional).
  final String? finMetaId;
  final DateTime? creadoEn;

  factory Porque.fromJson(Map<String, dynamic> j) => Porque(
    id: j['id'] as String,
    texto: (j['texto'] as String?) ?? '',
    tipo: TipoPorque.desde(j['tipo'] as String?),
    sobrePlata: (j['sobre_plata'] as bool?) ?? false,
    metaId: j['meta_id'] as String?,
    finMetaId: j['fin_meta_id'] as String?,
    creadoEn: DateTime.tryParse((j['creado_en'] as String?) ?? ''),
  );

  /// Fila para insertar o actualizar (sin id ni fechas).
  static Map<String, dynamic> fila({
    required String texto,
    required TipoPorque tipo,
    bool sobrePlata = false,
    String? metaId,
    String? finMetaId,
  }) => {
    'texto': texto.trim(),
    'tipo': tipo.valor,
    'sobre_plata': sobrePlata,
    'meta_id': metaId,
    'fin_meta_id': finMetaId,
  };

  /// Si toca mostrarlo en una meta de plata ([finMetaId]) o en una meta
  /// general ([metaId]).
  bool ligadoA({String? metaId, String? finMetaId, bool esPlata = false}) =>
      (metaId != null && this.metaId == metaId) ||
      (finMetaId != null && this.finMetaId == finMetaId) ||
      (esPlata && sobrePlata);
}

/// Frases propias de Matix, cortas y en tono de pana. Se usan solo para
/// completar cuando Gian tiene pocos porqués escritos.
const kBancoMotivacion = <String>[
  'No tienes que poder con todo hoy. Solo con lo que sigue.',
  'Lo que haces hoy lo agradece el tú de dentro de un año.',
  'Un paso chiquito igual te mueve.',
  'Acuérdate de por qué empezaste.',
  'No es suerte, es lo que repites cada día.',
  'Hoy cuenta, aunque no se note todavía.',
  'Lo difícil de hoy es lo normal de mañana.',
  'Tú ya saliste de cosas peores. Esto también lo sacas.',
  'Hazlo aunque sea a medias. A medias es más que nada.',
  'Cada sol que guardas es una decisión que tomas por ti.',
  'Despacio también se llega, pero hay que seguir.',
  'No te compares con nadie. Compárate con el tú de ayer.',
  'Las ganas van y vienen. Lo que te sostiene es el hábito.',
  'Hoy te toca ser constante, no perfecto.',
  'Lo que quieres de verdad vale más que lo que quieres ahorita.',
  'Ponle cariño a lo que te toca hoy y suelta lo demás.',
  'Ya llegaste hasta aquí. Eso no lo hace cualquiera.',
  'Si te cansas, descansa. Pero no te sueltes.',
  'Un día a la vez. Hoy es el que te toca.',
  'Lo que construyes en silencio se nota con el tiempo.',
];

/// Con cuántos porqués propios Hoy ya no mezcla frases del banco.
const kPropiosSinBanco = 3;

/// Lo que Hoy muestra un día.
class MotivacionDelDia {
  const MotivacionDelDia({
    required this.texto,
    required this.tipo,
    this.porqueId,
  });

  final String texto;
  final TipoPorque tipo;

  /// El porqué de Gian del que sale, o null si es del banco.
  final String? porqueId;

  bool get esPropia => porqueId != null;
  GestoMatix get gesto => tipo.gesto;

  /// Lo que encabeza la tarjeta.
  String get etiqueta => switch (tipo) {
    _ when !esPropia => 'Para hoy',
    TipoPorque.porque => 'Tu porqué de hoy',
    TipoPorque.noQuiero => 'Lo que no quieres volver a vivir',
    TipoPorque.frase => 'Tu frase de hoy',
  };
}

int _numeroDia(DateTime dia) =>
    DateTime.utc(dia.year, dia.month, dia.day).millisecondsSinceEpoch ~/
    Duration.millisecondsPerDay;

/// La motivación de [dia] (día de Lima). Rota sin repetir dos días seguidos:
/// - con [kPropiosSinBanco] o más porqués propios, solo los suyos, uno por día;
/// - con 1 o 2, un día uno suyo y al siguiente una frase del banco;
/// - sin ninguno, solo el banco.
/// [propios] en orden estable (de creación).
MotivacionDelDia motivacionDelDia(
  List<Porque> propios,
  DateTime dia, {
  List<String> banco = kBancoMotivacion,
}) {
  final n = _numeroDia(dia);
  final suyos = [
    for (final p in propios)
      if (p.texto.trim().isNotEmpty) p,
  ];
  MotivacionDelDia deBanco(int i) =>
      MotivacionDelDia(texto: banco[i % banco.length], tipo: TipoPorque.frase);
  MotivacionDelDia suya(int i) {
    final p = suyos[i % suyos.length];
    return MotivacionDelDia(
      texto: p.texto.trim(),
      tipo: p.tipo,
      porqueId: p.id,
    );
  }

  if (suyos.isEmpty) return deBanco(n);
  if (suyos.length >= kPropiosSinBanco) return suya(n);
  return n.isEven ? suya(n ~/ 2) : deBanco(n ~/ 2);
}

/// Los porqués que se ven en una meta, en orden de creación.
List<Porque> porquesDeMeta(
  List<Porque> todos, {
  String? metaId,
  String? finMetaId,
  bool esPlata = false,
}) => [
  for (final p in todos)
    if (p.ligadoA(metaId: metaId, finMetaId: finMetaId, esPlata: esPlata)) p,
];

// ── Lo que entiende el asistente sin IA ──────────────────────────────────

/// "anota una motivación: …", "por qué quiero el dinero: …".
class OrdenPorque {
  const OrdenPorque(this.texto, this.tipo, {this.sobrePlata = false});
  final String texto;
  final TipoPorque tipo;
  final bool sobrePlata;
}

/// Minúsculas y sin tildes, SIN cambiar el largo (los índices sirven para
/// cortar la frase original y guardar el texto con sus mayúsculas y tildes).
String _plano(String s) {
  const de = 'áéíóúüÁÉÍÓÚÜ';
  const a = 'aeiouuaeiouu';
  final b = StringBuffer();
  for (final c in s.split('')) {
    final i = de.indexOf(c);
    b.write(i >= 0 ? a[i] : c.toLowerCase());
  }
  return b.toString();
}

const _llamado = r'^\s*(?:(?:oye|hey|ya)\s+)?(?:matix\s*,?\s+)?';
const _anota =
    r'(?:anota(?:me)?|apunta(?:me)?|guarda(?:me)?|agrega(?:me)?|'
    r'a[nñ]ade(?:me)?|pon(?:me)?|escribe(?:me)?)';
const _sep = r'\s*(?::|,|-|que)?\s*';

final _reglas = <(RegExp, TipoPorque, bool)>[
  // por qué quiero el dinero / la plata: …
  (
    RegExp(
      '$_llamado(?:$_anota\\s+)?(?:el\\s+|mi\\s+)?(?:por\\s*que|porque)\\s+'
      'quiero\\s+(?:el\\s+|la\\s+)?(?:dinero|plata|billete|money)$_sep',
    ),
    TipoPorque.porque,
    true,
  ),
  // lo que no quiero volver a vivir: …
  (
    RegExp(
      '$_llamado(?:$_anota\\s+)?(?:lo\\s+que\\s+)?no\\s+quiero\\s+volver\\s+a\\s+'
      '(?:vivir|pasar)(?:\\s+por)?$_sep',
    ),
    TipoPorque.noQuiero,
    false,
  ),
  // anota un porqué / una razón: …
  (
    RegExp('$_llamado$_anota\\s+(?:un|una|mi)\\s+(?:por\\s*que|razon)$_sep'),
    TipoPorque.porque,
    false,
  ),
  // anota una motivación / una frase: …
  (
    RegExp(
      '$_llamado$_anota\\s+(?:una|mi|otra)\\s+(?:motivacion|frase)'
      '(?:\\s+del\\s+dia)?$_sep',
    ),
    TipoPorque.frase,
    false,
  ),
];

/// Lee una orden para anotar un porqué. null si la frase no es eso o no trae
/// texto. Conserva las mayúsculas y tildes de lo que dictó.
OrdenPorque? leerOrdenPorque(String mensaje) {
  final p = _plano(mensaje);
  for (final (re, tipo, plata) in _reglas) {
    final m = re.firstMatch(p);
    if (m == null) continue;
    var texto = mensaje.substring(m.end).trim();
    if (texto.length >= 2 &&
        '"“«\''.contains(texto[0]) &&
        '"”»\''.contains(texto[texto.length - 1])) {
      texto = texto.substring(1, texto.length - 1).trim();
    }
    if (texto.isEmpty) return null;
    texto = texto[0].toUpperCase() + texto.substring(1);
    return OrdenPorque(texto, tipo, sobrePlata: plata);
  }
  return null;
}

final _rePedir = RegExp(
  r'^\s*(?:(?:oye|hey)\s+)?(?:matix\s*,?\s+)?(?:'
  r'(?:dame|dime|pasame|muestrame|ensename)\s+(?:mi|una|la)\s+'
  r'(?:motivacion|frase)(?:\s+(?:del|de)\s+(?:dia|hoy))?|'
  r'(?:mi\s+)?motivacion\s+(?:del|de)\s+(?:dia|hoy)|'
  r'motivame(?:\s+un\s+poco)?|necesito\s+(?:motivacion|animos)|'
  r'(?:dame|dime)\s+(?:mis?|un)\s+(?:por\s*ques?|razon(?:es)?)|'
  r'por\s*que\s+hago\s+esto)'
  r'\s*[.!?¿¡]*\s*$',
);

/// "dame mi motivación", "motívame", "dime mis porqués".
bool pidenMotivacion(String mensaje) => _rePedir.hasMatch(_plano(mensaje));
