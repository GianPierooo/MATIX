/// Aprender las palabras que el teléfono le oye mal, sin IA.
///
/// "paje" corregido a "pasaje" se guarda como un par: la primera vez solo se
/// sugiere, con dos iguales se cambia solo y se dice. Aprender de más es peor
/// que no aprender, así que una corrección solo enseña si las dos palabras
/// suenan parecido: "no a Marco" donde dijo Luis es otra idea, no otro oído.
/// Nunca se aprende de montos, días, horas ni nombres de otra persona suya.
///
/// Puro.
library;

import '../../../core/comandos/fechas_es.dart' show normFecha;
import '../entender/ruido.dart' show NombresPropios, comoSuena, distancia;
import '../entender/tiempo.dart' show tiemposDe;
import '../nlu/tema_pregunta.dart' show esPreguntaSuelta;
import 'aprendizaje_repository.dart';
import 'palabras_comunes.dart';

/// Lo oído (sin tildes) y lo que era, como se escribe.
class Palabra {
  const Palabra(this.oida, this.es, {this.usos = 0});

  final String oida;
  final String es;
  final int usos;

  /// Con dos veces iguales se cambia sola.
  bool get segura => usos >= vecesSegura;
  static const vecesSegura = 2;

  static const _clave = 'oi ', _valor = 'oido:';

  /// Va con lo demás que aprende, en la misma tabla.
  static Palabra? deAlias(AliasAprendido a) =>
      a.tipo == TipoAlias.empate &&
          a.clave.startsWith(_clave) &&
          a.valor.startsWith(_valor)
      ? Palabra(
          a.clave.substring(_clave.length),
          a.valor.substring(_valor.length),
          usos: a.usos,
        )
      : null;

  String get clave => '$_clave$oida';
  String get valor => '$_valor$es';

  @override
  String toString() => '$oida>$es($usos)';
}

typedef Cambio = ({String antes, Palabra palabra});

// ── Qué vale aprender ──────────────────────────────────────────────────────

RegExp _re(String s) => RegExp(s, caseSensitive: false, unicode: true);
final _trozo = _re(r'[\p{L}\d]+(?:[.,:/][\p{L}\d]+)*');

/// Palabras que le dicen al motor qué es o cuánto es: cambiarlas cambia todo.
final _deMotor = RegExp(
  r'^(?:de|del|la|las|el|los|un|una|unos|unas|en|a|al|y|e|o|u|que|con|por|para|pa|mi|mis|su|sus|tu|tus|me|te|se|le|les|lo|no|si|ya|es|son|era|eran|fue|fueron|hay|ay|hoy|ayer|anoche|anteayer|manana|pasado|tarde|noche|dia|dias|semana|semanas|mes|meses|ano|anos|hora|horas|minuto|minutos|media|medio|cuarto|quincena|fin|finde|proximo|proxima|antes|despues|desde|hasta|soles|sol|luca|lucas|dolar|dolares|centimos|china|ferro|mango|mangos|'
  r'uno|dos|tres|cuatro|cinco|seis|siete|ocho|nueve|diez|once|doce|trece|catorce|quince|dieci\w+|veint\w+|treinta|cuarenta|cincuenta|sesenta|setenta|ochenta|noventa|cien|ciento|\w+cientos|\w+cientas|quinientos|quinientas|mil|'
  r'lunes|martes|miercoles|jueves|viernes|sabados?|domingos?|enero|febrero|marzo|abril|mayo|junio|julio|agosto|se(?:p)?tiembre|octubre|noviembre|diciembre|navidad|am|pm|'
  r'gracias|perdon|digo|dije|mejor|nada|eso|esa|ese|esto|deshaz|borra|olvida|'
  r'(?:pag|gast|cobr|prest|compr|yape|pline|deposit|transfer|devolv|deb|recib(?!os?$)|ahorr)\w{0,6}|recuerdame|recordar|anota|anotame|agenda|agendame|apunta|apuntame|avisame)$',
);

List<String> _partes(String s) => [for (final m in _trozo.allMatches(s)) m[0]!];

bool _intocable(String p) => RegExp(r'\d').hasMatch(p) || _deMotor.hasMatch(normFecha(p));

/// Un nombre suyo entero o una parte ("Mario" de "Mario Rojas").
bool _esSuyo(String p, NombresPropios suyos) {
  final n = normFecha(p);
  return [...suyos.personas, ...suyos.cosas].any(
    (x) => _partes(normFecha(x)).contains(n),
  );
}

/// "comprar" y "compra", "zapato" y "zapatos": otra forma, no otro oído.
bool _mismaRaiz(String a, String b) {
  final corta = a.length < b.length ? a : b;
  var i = 0;
  while (i < corta.length && a[i] == b[i]) {
    i++;
  }
  final fin = RegExp(r'^(?:[aeo]?s?|[aei]r|[aei]ndo|it[ao]s?)$');
  return i >= 3 && i >= corta.length - 2 && fin.hasMatch(a.substring(i)) && fin.hasMatch(b.substring(i));
}

/// Cuánto se aleja lo que suena, de 0 (igual) a 1.
double _aleja(String a, String b) {
  final x = comoSuena(a.replaceAll(' ', '')), y = comoSuena(b.replaceAll(' ', ''));
  final largo = x.length > y.length ? x.length : y.length;
  return largo == 0 ? 1 : distancia(x, y) / largo;
}

const _cerca = .42;

/// ¿Vale guardar que [a] era [b]? [ensenada]: lo dijo él con todas sus letras.
Palabra? palabraQueVale(
  String a,
  String b, {
  NombresPropios suyos = const NombresPropios(),
  bool ensenada = false,
}) {
  final pa = _partes(a), pb = _partes(b);
  final na = normFecha(pa.join(' ')), nb = normFecha(pb.join(' '));
  if (pa.isEmpty || pb.isEmpty || na == nb) return null;
  if (pa.length > 3 || pb.length > (ensenada ? 6 : 3)) return null;
  // "la chamba" se enseña con su artículo; suelto no dice nada.
  final nucleo = [for (final p in pa) if (!_intocable(p)) p];
  if (nucleo.isEmpty || nucleo.join().length < 3) return null;
  if (pa.any((p) => RegExp(r'\d').hasMatch(p)) || pb.any((p) => RegExp(r'\d').hasMatch(p))) return null;
  if (tiemposDe(na).isNotEmpty || tiemposDe(nb).isNotEmpty) return null;
  if (pb.every(_intocable)) return null;
  // "Mario Vargas" y "Mario Vargas Llosa": lo completó.
  if (!ensenada && (' $na ').contains(' $nb ') || !ensenada && (' $nb ').contains(' $na ')) {
    return null;
  }
  if (pa.length == 1 && _esSuyo(pa.single, suyos)) return null;
  if (!ensenada) {
    // "villa corta" por su proyecto Villacorta: suena igual y es suyo.
    final suya =
        pa.length > 1 &&
        pb.length == 1 &&
        _aleja(na, nb) == 0 &&
        _esSuyo(pb.single, suyos);
    if (!suya && (pa.any(_intocable) || pb.any(_intocable))) return null;
    if (!suya && pa.every((p) => comunes.contains(normFecha(p)))) return null;
    // "zapatillos" no existe y "zapatillas" sí: eso fue el oído.
    if (pa.length == 1 &&
        pb.length == 1 &&
        _mismaRaiz(na, nb) &&
        !(na.length == nb.length &&
            // Corta, casi siempre existe: "foca" y "foco".
            (na.length >= 7 && comunes.contains(nb) ||
                _esSuyo(pb.single, suyos)))) {
      return null;
    }
    if (_aleja(na, nb) > _cerca) return null;
  }
  return Palabra(na, pb.join(' '));
}

/// Qué palabras cambió entre lo que se oyó y cómo quedó.
List<Palabra> palabrasCorregidas(
  String oido,
  String queda, {
  NombresPropios suyos = const NombresPropios(),
}) {
  final a = _partes(oido), b = _partes(queda);
  if (a.isEmpty || b.isEmpty || a.length > 60 || b.length > 60) return const [];
  final na = [for (final x in a) normFecha(x)], nb = [for (final x in b) normFecha(x)];
  // Lo que se quedó igual, en orden; lo demás son los cambios.
  final t = List.generate(a.length + 1, (_) => List.filled(b.length + 1, 0));
  for (var i = a.length - 1; i >= 0; i--) {
    for (var j = b.length - 1; j >= 0; j--) {
      t[i][j] = na[i] == nb[j]
          ? t[i + 1][j + 1] + 1
          : (t[i + 1][j] > t[i][j + 1] ? t[i + 1][j] : t[i][j + 1]);
    }
  }
  final out = <Palabra>[];
  var i = 0, j = 0, i0 = 0, j0 = 0;
  void cierra() {
    if (i > i0 && j > j0) {
      final p = palabraQueVale(
        a.sublist(i0, i).join(' '),
        b.sublist(j0, j).join(' '),
        suyos: suyos,
      );
      if (p != null) out.add(p);
    }
  }

  while (i < a.length && j < b.length) {
    if (na[i] == nb[j]) {
      cierra();
      i0 = ++i;
      j0 = ++j;
    } else if (t[i + 1][j] >= t[i][j + 1]) {
      i++;
    } else {
      j++;
    }
  }
  i = a.length;
  j = b.length;
  cierra();
  // Rehízo la frase: no se sabe qué fue por el oído.
  return out.length > 2 ? const [] : out;
}

// ── Usar lo aprendido ──────────────────────────────────────────────────────

typedef Aplicado = ({String texto, List<Cambio> cambios, List<Palabra> sugeridas});

/// Cambia lo que ya es seguro y dice qué cambió. Solo palabras enteras, una
/// sola pasada, y nunca sobre un nombre suyo.
Aplicado conPalabras(
  String texto,
  Iterable<Palabra> sabidas, {
  NombresPropios suyos = const NombresPropios(),
}) {
  final cambios = <Cambio>[], sugeridas = <Palabra>[];
  final porClave = <String, Palabra>{for (final p in sabidas) _sinArticulo(p.oida): p};
  if (porClave.isEmpty) return (texto: texto, cambios: cambios, sugeridas: sugeridas);
  final ms = _trozo.allMatches(texto).toList();
  final ns = [for (final m in ms) normFecha(m[0]!)];
  final todo = ' ${ns.join(' ')} ';
  final b = StringBuffer();
  var desde = 0, i = 0;
  while (i < ms.length) {
    Palabra? p;
    var n = 0;
    for (n = 3; n > 0; n--) {
      if (i + n > ms.length) continue;
      // Solo espacios en medio: "pan, de" no es "pan de".
      if (n > 1 && texto.substring(ms[i].start, ms[i + n - 1].end).contains(RegExp(r'[,;.!?]\s'))) {
        continue;
      }
      p = porClave[ns.sublist(i, i + n).join(' ')];
      if (p != null) break;
    }
    if (p == null ||
        n == 1 && _esSuyo(ms[i][0]!, suyos) ||
        todo.contains(' ${normFecha(p.es)} ')) {
      i++;
      continue;
    }
    if (!p.segura) {
      sugeridas.add(p);
      i += n;
      continue;
    }
    var ini = ms[i].start;
    var es = p.es;
    final fin = ms[i + n - 1].end;
    // "la chamba" → "Tambora": el artículo se va con ella; "al jato" → "a la
    // casa de mi mamá".
    if (_sinArticulo(p.oida) != p.oida || _conArticulo.hasMatch(normFecha(es))) {
      final previa = i == 0 ? '' : ns[i - 1];
      if (i > 0 && texto.substring(ms[i - 1].end, ini).trim().isEmpty) {
        if (_articulo.hasMatch(previa)) {
          ini = ms[i - 1].start;
        } else if (previa == 'del' || previa == 'al') {
          ini = ms[i - 1].start;
          final pre = previa == 'del' ? 'de' : 'a';
          es = normFecha(es).startsWith('el ')
              ? '$previa${es.substring(2)}'
              : '$pre $es';
        }
      }
    }
    b
      ..write(texto.substring(desde, ini))
      ..write(es);
    cambios.add((antes: texto.substring(ms[i].start, fin), palabra: p));
    desde = fin;
    i += n;
  }
  b.write(texto.substring(desde));
  return (texto: '$b', cambios: cambios, sugeridas: sugeridas);
}

final _articulo = RegExp(r'^(?:el|la|los|las|mi)$');
// "mi causa" es alguien; "a causa de" no: el «mi» no se quita.
final _conArticulo = RegExp(r'^(?:el|la|los|las) ');
String _sinArticulo(String s) => s.replaceFirst(_conArticulo, '');

// ── Enseñar y desaprender hablando ─────────────────────────────────────────

sealed class Leccion {
  const Leccion();
}

/// "cuando digo la chamba es Tambora".
class Ensena extends Leccion {
  const Ensena(this.palabra);
  final Palabra palabra;
}

/// "no, quise decir pasaje": cambia [antes] por [ahora] en lo último dicho.
/// [palabra] null = lo cambia, pero no es cosa del oído y no se aprende.
class Corrige extends Leccion {
  const Corrige(this.antes, this.ahora, this.palabra, {this.ensenada = false});

  /// Un apodo: dicho una vez, basta.
  final bool ensenada;
  final String antes;
  final String ahora;
  final Palabra? palabra;
}

/// "olvida eso" (null) o "ya no cambies paje".
class Olvida extends Leccion {
  const Olvida(this.cual);
  final String? cual;
}

const _x = r"([\p{L}\d' ]+?)";
final _ensenar = [
  _re('^(?:oye\\s+)?(?:(?:aprende|recuerda|acu[eé]rdate|anota)\\s+que\\s+)?cuando\\s+(?:yo\\s+)?(?:te\\s+)?(?:digo|diga|oigas|escuches|escribo|escriba|hablo\\s+de|hable\\s+de|menciono|mencione)\\s+$_x\\s+(?:es|son|quiero\\s+decir|quise\\s+decir|me\\s+refiero\\s+a|estoy\\s+hablando\\s+de|hablo\\s+de|significa|se\\s+refiere\\s+a|entiende|pon|ponle|escribe)\\s+$_x\$'),
  _re('^(?:aprende|apr[eé]ndete)\\s+que\\s+$_x\\s+(?:es|son|significa|quiere\\s+decir)\\s+$_x\$'),
  _re('^$_x\\s+(?:significa|quiere\\s+decir)\\s+$_x\$'),
];
const _neg =
    r'(?:(?:no|nop|perd[oó]n|oye|ay|uy|mal|matix|corrige|corr[ií]gelo|otra\s+vez|de\s+nuevo|ya|te|escucha(?:\s+bien)?)\s+)*';
const _dice = r'(?:quise\s+decir|quer[ií]a\s+decir|quiero\s+decir|dije|digo|eran|era|son|es|se\s+llama|se\s+dice|se\s+escribe|me\s+refer[ií]a\s+a|me\s+refiero\s+a|entendiste\s+mal\s+(?:era|es|dije)|escuchaste\s+mal\s+(?:era|es|dije))';

/// (qué grupo es lo bueno, qué grupo lo oído)
final _corregir = <(RegExp, int, int)>[
  (_re('^$_neg$_dice\\s+$_x\\s+(?:y\\s+)?no\\s+$_x\$'), 1, 2),
  (_re('^no\\s+(?:$_dice\\s+)?$_x\\s+(?:sino|es|era|dije|digo|se\\s+llama|no)\\s+$_x\$'), 2, 1),
  (_re('^$_x\\s+no\\s+$_x\$'), 1, 2),
  (_re('^$_neg$_dice\\s+$_x\$'), 1, 0),
  (_re('^(?:no|otra\\s+vez|de\\s+nuevo)\\s+$_x\$'), 1, 0),
  (_re('^[\\p{L} ]{2,25}?\\s(?:es|se\\s+llama)\\s+$_x\$'), 1, 0),
];
final _olvidar = [
  _re('^(?:no\\s+)?olv[ií]da(?:te|lo|la)?(?:\\s+(?:de\\s+)?(?:eso|esa\\s+palabra|lo\\s+que\\s+(?:aprendiste|te\\s+ense[ñn][eé])))?\$'),
  _re('^(?:ya\\s+)?no\\s+(?:me\\s+)?(?:lo\\s+|la\\s+)?(?:cambies|corrijas|reemplaces)(?:\\s+(?:m[aá]s\\s+)?(?:eso|esa\\s+palabra|m[aá]s))?\$'),
];
final _olvidarEsa = [
  _re('^(?:ya\\s+)?no\\s+(?:me\\s+)?(?:cambies|corrijas|reemplaces)\\s+(?:m[aá]s\\s+)?(?:la\\s+palabra\\s+)?$_x(?:\\s+(?:por|a)\\s+$_x)?\$'),
  _re('^(?:deja|para)\\s+de\\s+(?:cambiar|corregir|reemplazar)(?:me)?\\s+(?:la\\s+palabra\\s+)?$_x(?:\\s+(?:por|a)\\s+$_x)?\$'),
  _re('^olv[ií]da(?:te)?\\s+(?:de\\s+)?(?:lo\\s+de\\s+|la\\s+palabra\\s+|que\\s+)?$_x(?:\\s+(?:es|son|por)\\s+$_x)?\$'),
];

/// Cómo se nombra una letra al deletrear. "Con Ana" no deletrea nada.
const _letra =
    'ch|ll|rr|sh|be|ce|de|ge|pe|te|ve|cu|ka|ye|efe|ele|eme|ene|eñe|ere|ese|uve|erre|hache|jota|equis|zeta';

/// "cuándo es la reunión con Ana" pregunta algo: no corrige "revisión".
/// "que era…", "que es…" se dejan pasar: pueden corregir.
final _pregunta = RegExp(
  r'^(?:y\s+)?(?:(?:a|de|en|con|por|para|desde|hasta)\s+)?(?:cuando|cuant[oa]s?|cual(?:es)?|donde|como|quien(?:es)?|que(?!\s+(?:es|era|eran|son|dije|digo|quise|queria|quiero|no|si)(?![a-z])))(?![a-z])',
);
bool _pregunto(String frase) =>
    RegExp(r'^\s*(?:¿|qué\s)|\?\s*$', caseSensitive: false).hasMatch(frase) ||
    _pregunta.hasMatch(normFecha(frase).trim()) ||
    esPreguntaSuelta(normFecha(frase).trim());

/// ¿Está enseñando una palabra? [anterior] es lo último que dijo; [aplicadas],
/// lo que se cambió ahí. [sabidas] sirve para "olvida lo de paje".
Leccion? leccionDe(
  String frase, {
  String? anterior,
  List<Cambio> aplicadas = const [],
  Iterable<Palabra> sabidas = const [],
  NombresPropios suyos = const NombresPropios(),
}) {
  final f = frase
      .replaceAll(RegExp(r'[«»"“”.,;:!¡¿?]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  if (f.isEmpty || f.split(' ').length > 16) return null;
  // "mantenimiento, con i", "Rosaura es un solo nombre".
  final corta = f.replaceFirst(
    _re('\\s+(?:con\\s+(?:\\p{L}|$_letra)|(?:es|son)\\s+un[oa]?\\s+sol[oa]\\s+(?:nombre|palabra)|(?:va\\s+)?(?:todo\\s+)?junto|pues|pe|por\\s+favor)\$'),
    '',
  );
  for (final re in _ensenar) {
    final m = re.firstMatch(f);
    if (m == null) continue;
    final p = palabraQueVale(m[1]!, m[2]!, suyos: suyos, ensenada: true);
    return p == null ? null : Ensena(p);
  }
  // "la tía Veneno se llama Graciela": un apodo de alguien suyo.
  final llama = _re('^(?:oye\\s+)?((?:el|la|mi)\\s+[\\p{L} ]{3,25}?)\\s+(?:es|se\\s+llama)\\s+$_x\$').firstMatch(f);
  final deEl = NombresPropios(personas: suyos.personas);
  if (llama != null &&
      _partes(llama[1]!).length <= 3 &&
      _partes(llama[2]!).every((p) => _esSuyo(p, deEl))) {
    final p = palabraQueVale(llama[1]!, llama[2]!, suyos: suyos, ensenada: true);
    if (p != null) return Ensena(p);
  }
  for (final re in _olvidar) {
    if (re.hasMatch(f)) return const Olvida(null);
  }
  for (final re in _olvidarEsa) {
    final m = re.firstMatch(f);
    if (m == null) continue;
    final n = _sinArticulo(normFecha(m[1]!));
    for (final p in sabidas) {
      if (_sinArticulo(p.oida) == n || _sinArticulo(normFecha(p.es)) == n) {
        return Olvida(p.oida);
      }
    }
  }
  // Una pregunta, una frase larga o la misma repetida no corrige nada.
  if (anterior == null ||
      _pregunto(frase) ||
      f.split(' ').length > 9 ||
      normFecha(f) == normFecha(_partes(anterior).join(' '))) {
    return null;
  }
  final dicha = _partes(anterior);
  // "mi causa es Rodolfo" justo después de decir "mi causa me debe 35".
  final apodo = _re('^(?:no\\s+)?$_x\\s+(?:es|se\\s+llama)\\s+$_x\$').firstMatch(f);
  // "le debo 65 al profe": el artículo va pegado a la preposición.
  if (apodo != null &&
      _buscar(dicha, _sinArticulo(normFecha(apodo[1]!))) != null) {
    final x = apodo[1]!, y = apodo[2]!;
    final p = palabraQueVale(x, y, suyos: suyos, ensenada: true);
    // "el profe es Abelardo": un nombre, no otra palabra de todos los días.
    final alguien =
        RegExp(r'^(?:mi|el|la) ').hasMatch(normFecha(x)) &&
        !RegExp(r'\b(?:cuenta|proyecto|meta|tienda|bodega|curso|banco|lugar)\b').hasMatch(normFecha(x)) &&
        _partes(y).length <= 2 &&
        !_partes(y).any((w) => _intocable(w) || comunes.contains(normFecha(w)));
    final parecido = p != null && _aleja(p.oida, normFecha(y)) <= _cerca;
    if (p != null && (parecido || alguien)) {
      return Corrige(x, y, p, ensenada: !parecido);
    }
  }
  // "no nicacho, Nicasio": lo oído y lo bueno, seguidos.
  final seguidas = _partes(corta.replaceFirst(_re('^$_neg(?:$_dice\\s+)?'), ''));
  for (var k = 1; k < seguidas.length && seguidas.length <= 6; k++) {
    final x = _buscar(dicha, seguidas.sublist(0, k).join(' '));
    if (x == null) continue;
    final y = _sinEntrada(seguidas.skip(k).join(' '));
    final p = palabraQueVale(x, y, suyos: suyos);
    if (p != null) return Corrige(x, y, p);
  }
  final dicho = corta == f || _re('^$_neg$_dice\\s').hasMatch(corta) ? corta : 'era $corta';
  for (final (re, bueno, malo) in _corregir) {
    final m = re.firstMatch(dicho);
    if (m == null) continue;
    // "en marzo es mi mudanza": dice cuándo es, no cómo se llama.
    if (re == _corregir.last.$1 &&
        tiemposDe(normFecha(dicho.substring(0, dicho.length - m[bueno]!.length))).isNotEmpty) {
      continue;
    }
    final y = _sinEntrada(m[bueno]!), ny = normFecha(y);
    if (ny.isEmpty || _partes(y).every(_intocable)) continue;
    if (RegExp(r'\d').hasMatch(ny) || tiemposDe(ny).isNotEmpty) continue;
    // "no dije paje": lo cambió Matix y estaba bien.
    for (final c in aplicadas) {
      if (_sinArticulo(normFecha(c.antes)) == _sinArticulo(ny)) return Olvida(c.palabra.oida);
    }
    if (malo > 0) {
      final x = _sinEntrada(m[malo]!);
      final hallada = _buscar(dicha, x);
      if (hallada == null || normFecha(hallada) == ny) continue;
      final p = palabraQueVale(hallada, y, suyos: suyos);
      // Otra idea y no otro oído: solo palabra por palabra.
      if (p == null && (_partes(hallada).length > 2 || _partes(y).length > 2)) {
        continue;
      }
      return Corrige(hallada, y, p);
    }
    // Dijo solo lo bueno: la palabra de antes que más se le parece.
    final ps = <(double, Palabra, String)>[];
    // "se llama Zulimar la tienda": lo bueno va primero.
    final solo = _partes(y).length > 1 &&
            RegExp(r'\s(?:el|la|los|las)\s').hasMatch(ny)
        ? _partes(y).first
        : y;
    for (var n = 1; n <= 3; n++) {
      for (var i = 0; i + n <= dicha.length; i++) {
        final x = dicha.sublist(i, i + n).join(' ');
        final p = palabraQueVale(x, solo, suyos: suyos);
        if (p != null) ps.add((_aleja(normFecha(x), normFecha(solo)), p, x));
      }
    }
    ps.sort((a, b) => a.$1.compareTo(b.$1));
    if (ps.isNotEmpty && (ps.length == 1 || ps[1].$1 - ps[0].$1 > .04)) {
      return Corrige(ps.first.$3, solo, ps.first.$2);
    }
    // Es una palabra de todos los días: se corrige sin aprenderla.
    final cerca = [
      for (final x in dicha)
        if (!_intocable(x) &&
            !_esSuyo(x, suyos) &&
            normFecha(x) != ny &&
            comunes.contains(normFecha(x)) &&
            !_mismaRaiz(normFecha(x), ny) &&
            _aleja(normFecha(x), ny) <= _cerca)
          x,
    ];
    if (cerca.length == 1) return Corrige(cerca.single, y, null);
  }
  return null;
}

/// "a Marco", "con el pasaje" → "Marco", "pasaje".
String _sinEntrada(String s) => s.trim().replaceFirst(
  _re(r'^(?:(?:a|al|con|de|del|en|para|por|el|la|los|las|un|una|que|dije|digo|era|es|decir)\s+)+(?=\p{L})'),
  '',
);

String? _buscar(List<String> dicha, String x) {
  final n = normFecha(_partes(x).join(' '));
  final largo = _partes(x).length;
  for (var i = 0; i + largo <= dicha.length; i++) {
    final t = dicha.sublist(i, i + largo).join(' ');
    if (normFecha(t) == n) return t;
  }
  return null;
}

/// La frase con lo corregido en su sitio.
String conCorreccion(String anterior, Corrige c) => c.ensenada
    ? conPalabras(anterior, [
        Palabra(c.palabra!.oida, c.ahora, usos: Palabra.vecesSegura),
      ]).texto
    : anterior.replaceFirst(
  _re('(?<![\\p{L}\\d])${RegExp.escape(c.antes).replaceAll(' ', r'\s+')}(?![\\p{L}\\d])'),
  c.ahora,
);

/// "Entendí «pasaje» donde oí «paje»."
String? avisoPalabras(List<Cambio> cs) => cs.isEmpty
    ? null
    : 'Entendí ${[for (final c in cs) '«${c.palabra.es}» donde oí «${c.antes}»'].join(' y ')}.';

// ── Con lo guardado ────────────────────────────────────────────────────────

List<Palabra> palabrasDe(AprendizajeRepository? repo) => [
  for (final a in repo?.yaTodo ?? const <AliasAprendido>[]) ?Palabra.deAlias(a),
];

/// Guarda lo aprendido. Si dice lo contrario de algo ya sabido, no era el
/// oído: se olvida eso y no se aprende nada.
void aprenderPalabras(
  Iterable<Palabra> ps,
  AprendizajeRepository? repo, {
  bool ensenada = false,
}) {
  if (repo == null) return;
  for (final p in ps) {
    final al = [
      for (final s in palabrasDe(repo))
        if (s.oida == normFecha(p.es) && normFecha(s.es) == p.oida) s,
    ];
    if (al.isNotEmpty && !ensenada) {
      for (final s in al) {
        olvidarPalabra(s, repo);
      }
      continue;
    }
    // "peluqueria" y "Peluquería" son la misma: se queda la mejor escrita.
    final ya = _alias(p, repo);
    final previa = ya == null ? null : Palabra.deAlias(ya);
    final misma = previa != null && normFecha(previa.es) == normFecha(p.es);
    final escrita =
        misma && previa.es != previa.es.toLowerCase() ||
            misma && p.es == normFecha(p.es)
        ? previa
        : p;
    if (misma && escrita.es != previa.es) {
      repo
          .aprender(
            TipoAlias.empate,
            p.clave,
            p.valor,
            suma: previa.usos + (ensenada ? Palabra.vecesSegura : 1),
          )
          .catchError((_) {});
      repo.ultimaPalabra = p.clave;
      continue;
    }
    repo.ultimaPalabra = p.clave;
    repo
        .aprender(
          TipoAlias.empate,
          p.clave,
          escrita.valor,
          suma: ensenada ? Palabra.vecesSegura : 1,
        )
        .catchError((_) {});
  }
}

AliasAprendido? _alias(Palabra p, AprendizajeRepository repo) =>
    repo.yaAprendido(TipoAlias.empate, p.clave);

/// La última que aprendió con la app abierta, para "olvida eso".
Palabra? ultimaDe(AprendizajeRepository? repo) => palabrasDe(
  repo,
).where((p) => p.clave == repo?.ultimaPalabra).firstOrNull;

/// Lo deshizo o no hizo caso de la sugerencia: vale una vez menos.
void dudarPalabra(Palabra p, AprendizajeRepository? repo) {
  final a = repo == null ? null : _alias(p, repo);
  if (a != null) repo!.bajar(a).catchError((_) {});
}

void olvidarPalabra(Palabra p, AprendizajeRepository? repo) {
  final a = repo == null ? null : _alias(p, repo);
  if (a != null) repo!.olvidar(a).catchError((_) {});
}
