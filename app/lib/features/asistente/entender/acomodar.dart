/// Un relato, dicho como se diría suelto: "el cable y el teléfono, todo junto
/// fueron 129" es "el cable y el teléfono por 129". Solo quita o cambia lo que
/// une; los montos, los días y los nombres quedan como los dijo.
///
/// Puro.
library;

import '../../../core/comandos/fechas_es.dart' show normFecha;
import 'dicho.dart' show prepararDicho;

const _monto = r'(?=(?:como\s+)?(?:s/\s*)?\d)';
const _une =
    r'(?:(?:y\s+)?(?:todo\s+junto|todo|juntos?|en\s+total|vin(?:o|ieron)\s+juntos?|(?:de\s+)?este\s+mes|que\s+vienen?\s+en\s+(?:el|un)\s+(?:mismo|solo)\s+recibo|en\s+(?:un|el)\s+(?:mismo|solo)\s+recibo|por\s+fin)\s*,?\s+)*';

/// Nada de esto puede estar en medio: ahí ya empezó otra cosa.
const _sinOtra =
    r'(?:(?!\d|(?:gaste|pague|compre|cobre|vendi|cene|almorce|comi|tengo|hay|manana|ayer|hoy|lunes|martes|miercoles|jueves|viernes|sabado|domingo|pero|despues|luego|me|que|son|fueron|vino|fui)(?![a-z]))[a-z]+\s*,?\s+)';

const _n = r'(?:s/\s*)?\d[\d.]*(?:\s+soles)?(?![\d.])';

/// Estos valen también en una frase corta: lo que no pasó, las correcciones y
/// otras formas de decir "gasté" o "tengo que".
final _siempre = <(RegExp, String Function(List<String>))>[
  // Comentarios que no son nada que anotar.
  (RegExp(r'(?:^|\s*,?\s+)(?:ay\s+)?(?:que\s+(?:alivio|colera|roche|flojera|pena)(?:\s+de\s+verdad)?|(?:que\s+)?ni\s+modo|casi\s+(?:se\s+)?me\s+olvid[oa](?:\s+(?:de\s+)?anotarlo)?|no\s+se\s+me\s+puede\s+pasar)(?![a-z])()'), (g) => ''),
  (RegExp(r'(?<![a-z])(?:y\s+)?anota\s+de\s+una\s+vez\s+que\s+()'), (g) => 'y '),
  (RegExp('(?<![a-z])iba\\s+a\\s+(?:pedir|comprar(?:me)?)\\s+$_sinOtra{1,6}(?:de|en|por|a)\\s+$_n\\s+$_sinOtra{0,4}pero\\s+(?:al\\s+final\\s+|mejor\\s+)?no(?:\\s+y)?\\s*()'), (g) => ''),
  // "gasté 85 en el veterinario, no mentira, fueron 95".
  (
    RegExp('(?<![a-z])(gaste|pague)\\s+$_n\\s+($_sinOtra{1,6})no\\s*,?\\s+(?:mentira|perdon|miento)\\s*,?\\s+(?:fueron|eran|son)\\s+($_n)'),
    (g) => '${g[0]} ${g[2]} ${g[1]}',
  ),
  (RegExp(r'(?<![a-z])(?:y\s+)?lo\s+primero\s+que\s+hice\s+fue\s+comprar(?:me)?()'), (g) => 'y compré'),
  (RegExp(r'(?<![a-z])aproveche\s+para\s+(?:pagar|cancelar)()'), (g) => 'pagué'),
  (RegExp(r'(?<![a-z])aproveche\s+para\s+comprar(?:me)?()'), (g) => 'compré'),
  (RegExp('(?<![a-z])(pague\\s+$_sinOtra{1,7})que\\s+(?:eran|son|fueron)\\s+(?:de\\s+)?($_n)'), (g) => '${g[0]}por ${g[1]}'),
  // "el llantero me cobró 25".
  (RegExp('(?<![a-z])((?:el|la)\\s+[a-z]+(?:ero|era|or|ora|ista|ico|ica))\\s+me\\s+cobro\\s+($_n)'), (g) => 'gasté ${g[1]} en ${g[0]}'),
  // "me cayó una papeleta de 420, tengo que pagarla el lunes".
  (
    RegExp('(?<![a-z])me\\s+(?:cayo|llego|pusieron)\\s+(?:una?|la|el)\\s+(papeleta|multa|recibo|cobro)\\s+(?:de\\s+|por\\s+)?($_n)\\s*,?\\s+(?:y\\s+)?(?:tengo|hay)\\s+que\\s+pagarl[oa]'),
    (g) => 'pagar ${g[0]} ${g[1]}',
  ),
  (RegExp('(?<![a-z])me\\s+cayo\\s+((?:la\\s+|el\\s+|mi\\s+)?(?:gratificacion|grati|sueldo|quincena|cts|bono|pago|utilidades)(?:\\s+complet[oa])?)\\s+(?:de\\s+)?($_n)'), (g) => 'me depositaron ${g[1]} de ${g[0]}'),
  (RegExp('(?<![a-z])(?:solo\\s+)?fui\\s+(?:a\\s+la\\s+[a-z]+\\s+)?por\\s+($_sinOtra{1,7})($_n)'), (g) => 'compré ${g[0]}por ${g[1]}'),
  (RegExp(r'(?<![a-z])(?:el|la)\s+(doctor|doctora|dentista|medico|medica|psicologo|psicologa|oculista)\s+me\s+(?:reprogramo|cito|paso)(?:\s+para)?(?![a-z])'), (g) => 'cita con el ${g[0]}'),
  // Lo que no pasó no se anota: "me ofrecieron un parlante en 140 pero no lo compré".
  (
    RegExp('(?<![a-z])(?:me\\s+ofrecieron|vi|queria\\s+comprar(?:me)?)\\s+(?:un|una|unos|unas|el|la)\\s+$_sinOtra{1,6}(?:en|a|por|de)\\s+$_n\\s*,?\\s+pero\\s+(?:al\\s+final\\s+)?no\\s+l[oa]s?\\s+(?:compre|lleve|quise)(?:\\s+ni\\s+loc[oa])?\\s*,?\\s*()'),
    (g) => '',
  ),
  // "la práctica del viernes ya la suspendieron, así que esa no va".
  (
    RegExp(r'(?<![a-z])(?:el|la)\s+[a-z]+\s+(?:del?\s+)?(?:(?:el\s+)?(?:lunes|martes|miercoles|jueves|viernes|sabado|domingo)|hoy|manana)\s+(?:ya\s+)?(?:l[oa]\s+(?:suspendieron|cancelaron)|se\s+(?:suspendio|cancelo))(?:\s*,?\s+(?:asi\s+que|entonces)\s+(?:es[ea]\s+)?(?:ya\s+)?no\s+va)?\s*,?\s*()'),
    (g) => '',
  ),
  // "lo que sí tengo que hacer el sábado es devolver los libros".
  (
    RegExp(r'(?<![a-z])lo\s+que\s+si\s+tengo\s+que\s+hacer\s+((?:(?:el|este)\s+)?[a-z]+)\s+es\s+(?=[a-z]+(?:ar|er|ir)(?![a-z]))'),
    (g) => '${g[0]} tengo que ',
  ),
  (RegExp(r'(?<![a-z])lo\s+que\s+si\s+(?:me\s+lleve|compre)\s+fue(?:ron)?(?=\s)()'), (g) => 'compré'),
  // "…me falta pedir el camión, eso lo tengo que hacer mañana temprano".
  (RegExp(r'\s*,?\s+(?:y\s+)?eso\s+l[oa]\s+tengo\s+que\s+hacer(?=\s)()'), (g) => ''),
  // "no me puedo olvidar de imprimir".
  (RegExp(r'(?<![a-z])(?:no\s+me\s+puedo\s+olvidar|que\s+no\s+se\s+me\s+(?:olvide|pase)|no\s+me\s+tengo\s+que\s+olvidar)\s+(?:de\s+)?(?=[a-z]+(?:ar|er|ir)(?:l[oae]s?)?(?![a-z]))()'), (g) => 'tengo que '),
  (RegExp(r'(?<![a-z])acuerdate\s+(?:de\s+)?que\s+(?=(?:(?:hoy|manana|el\s+[a-z]+)\s+)?(?:tengo|hay)\s+que)()'), (g) => ''),
  // "el martes, ah no mentira, el miércoles".
  (
    RegExp(r'(?<![a-z])(?:el\s+)?(?:lunes|martes|miercoles|jueves|viernes|sabado|domingo)\s*,?\s+(?:ah\s+)?no\s*,?\s+(?:mentira|perdon|miento)\s*,?\s+((?:el\s+)?(?:lunes|martes|miercoles|jueves|viernes|sabado|domingo))(?![a-z])'),
    (g) => g[0],
  ),
  (RegExp(r'(?<![a-z])y\s+antes\s+de\s+eso(?=\s)()'), (g) => 'y'),
  (RegExp(r'(?<![a-z])con\s+eso\s+mismo\s+()'), (g) => ''),
  (RegExp(r'(?<=\d(?:\s+soles)?)\s+(?:las|los)\s+(?:2|3|dos|tres)\s+(?:cosas|platos|juntos|juntas)(?![a-z])()'), (g) => ''),
  // Más formas de decir "gasté".
  (RegExp('(?<![a-z])(?:solte|se\\s+(?:me\\s+)?fueron|me\\s+clavaron|me\\s+volaron|desembolse)\\s+($_n)\\s+(?:en|del?|por)\\s+(?!(?:mi|la)\\s+cuenta)'), (g) => 'gasté ${g[0]} en '),
  (RegExp('(?<![a-z])le\\s+meti\\s+($_n)\\s+a\\s+'), (g) => 'gasté ${g[0]} en '),
  (RegExp('(?<![a-z])en\\s+([a-z]+)\\s+(?:habia\\s+(?:metido|gastado)|meti|se\\s+fueron)\\s+($_n)(?:\\s+entre(?:\\s+[a-z]+){2,6}?(?=\\s*\$|\\s*,))?'), (g) => 'gasté ${g[1]} en ${g[0]}'),
  (RegExp('(?<![a-z])cerre\\s+una\\s+(?:buena\\s+)?venta\\s+(?:buena\\s+)?(?:de\\s+)?($_sinOtra{1,5})(?:por\\s+|en\\s+|de\\s+)?($_n)'), (g) => 'vendí ${g[0]}por ${g[1]}'),
  // "la propina fue 5 y el pedido de sushi 62".
  (
    RegExp('(?<![a-z])(?:el|la)\\s+($_sinOtra{1,4})fue(?:ron)?\\s+(?:de\\s+)?($_n)\\s+y\\s+(?:el|la)\\s+($_sinOtra{1,4})(?:fue(?:ron)?\\s+)?($_n)'),
    (g) => 'gasté ${g[1]} en ${g[0].trim()} y gasté ${g[3]} en ${g[2].trim()}',
  ),
];

/// Los que mueven pedazos de sitio.
final _mueven = <(RegExp, String Function(List<String>))>[
  // "no sabes, total que me abonaron…": lo de antes es la introducción.
  (RegExp(r'(?<![a-z])(?:no\s+sabes\s+)?(?:total|el\s+caso|la\s+cosa\s+es)\s+que\s+(?=me\s)()'), (g) => ', '),
  // "tomé un colectivo hasta Javier Prado que me costó 7".
  (
    RegExp('(?<![a-z])(?:hice|tome|tomamos|agarre|agarramos)\\s+(?:un\\s+)?((?:taxi|mototaxi|colectivo|uber|bus|combi|carro)\\s+$_sinOtra{0,6})(?:que\\s+)?(?:me|nos)\\s+(?:costo|cobro|cobraron|salio)\\s+($_n)'),
    (g) => 'gasté ${g[1]} en ${g[0].trim()} ',
  ),
  // "almorcé un seco de cabrito, me costó 28".
  (
    RegExp('(?<![a-z])(?:almorce|cene|desayune|comi)\\s+($_sinOtra{1,10})(?:que\\s+)?(?:me\\s+(?:costo|salio|cobraron)|pague|por)\\s+(?:a\\s+|en\\s+)?($_n)'),
    (g) => 'gasté ${g[1]} en ${g[0].trim()} ',
  ),
  // "en la ferretería tornillos y una brocha, todo me salió 19".
  (
    RegExp('(?<![a-z])(en\\s+(?:el|la)\\s+[a-z]+)\\s+($_sinOtra{1,8})todo\\s+(?:me\\s+)?(?:salio|costo|fueron)\\s+($_n)'),
    (g) => 'compré ${g[1]}${g[0]} por ${g[2]}',
  ),
  // "a mi hermano le debía 200, le acabo de devolver 120".
  (
    RegExp('(?<![a-z])(a\\s+(?:mi\\s+)?[a-z]+)\\s+le\\s+debia\\s+(?:$_n)\\s*,?\\s+(?:y\\s+)?(?:ya\\s+)?le\\s+(?:acabo\\s+de\\s+(?:devolver|pagar)|devolvi|pague)\\s+($_n)(?:\\s+por\\s+(?:yape|plin))?(?:\\s+y\\s+(?:todavia\\s+)?(?:me\\s+)?falta\\s+el\\s+resto)?'),
    (g) => 'le devolví ${g[1]} ${g[0]}',
  ),
  // "llamé a la casera… y quedamos en vernos el domingo".
  (
    RegExp(r'(?<![a-z])(?:llame|hable|escribi)\s+(?:a|con)\s+((?:(?:la|el|mi|don|dona)\s+)?[a-z]+)(?:\s+(?!y\s)[a-z]+){0,9}\s+y\s+quedamos\s+en\s+vernos(?![a-z])'),
    (g) => 'cita con ${g[0]}',
  ),
  (
    RegExp(r'(?<![a-z])((?:el|la)\s+(?:doctor|doctora|dentista|medico|medica|psicologo|psicologa|oculista|veterinario|veterinaria|ginecologo|ginecologa))\s+me\s+dijo\s+que\s+(?:regrese|vuelva)(?![a-z])'),
    (g) => 'cita con ${g[0]}',
  ),
  // "hoy vence la tarjeta, tengo que pagar 320".
  (
    RegExp('(?<![a-z])(hoy|manana)\\s+vence\\s+((?:el|la)\\s+[a-z]+(?:\\s+del?\\s+(?:la\\s+)?[a-z]+)?)\\s*,?\\s+(?:y\\s+)?(?:tengo\\s+que\\s+pagar|hay\\s+que\\s+pagar|son)\\s+($_n)'),
    (g) => 'pagar ${g[1]} ${g[2]} ${g[0]} ',
  ),
  // El recibo que trae los dos es uno.
  (RegExp(r'(?<=(?:recibo|pago)\s+(?:del?\s+)?(?:la\s+|el\s+)?)(agua|luz)\s+y\s+(?:la\s+|el\s+)?(luz|agua)(?![a-z])'), (g) => '${g[0]} con ${g[1]}'),
  // "al vecino del 302": un departamento, no plata.
  (RegExp(r'(?<=(?:vecin[oa]|casa|depa|departamento)\s+)del\s+\d{3,4}(?!\s*soles)(?![\d.])()'), (g) => ''),
  // "mañana hay que regar, mañana sí".
  (RegExp(r'\s+(?:manana|hoy)\s+si(?=\s+y\s)()'), (g) => ''),
  // "me quedé sin azúcar, tengo que comprar".
  (RegExp(r'(?<![a-z])me\s+quede\s+sin\s+([a-z]{3,})\s*,?\s+(?:(?:y|asi\s+que)\s+)?(?:tengo|hay)\s+que\s+comprar(?=\s*$|\s+(?:en|hoy|manana|el|esta|mas)(?![a-z]))'), (g) => 'tengo que comprar ${g[0]}'),
  // Muletillas que solo estorban en medio.
  (RegExp(r'\s+por\s+fin(?=\s+(?:me|se|le|nos)\s)()'), (g) => ''),
  (RegExp(r'\s+que\s+(?:tanto\s+)?queria(?=\s+(?:a|en|por)\s+(?:s/\s*)?\d)()'), (g) => ''),
  (RegExp(r'\s+todo\s+eso(?:\s+en\s+la\s+misma\s+(?:manana|tarde|noche))?(?=\s*$|\s+y\s)()'), (g) => ''),
  // "un cargador 40 soles, 45 soles perdón".
  (RegExp('(?:$_n)\\s*,?\\s+(?:no\\s+)?($_n)\\s*,?\\s+(?:perdon|digo|miento)(?![a-z])'), (g) => g[0]),
  // "también unos audífonos chinos a 25", "y en el terminal un sándwich 8.50".
  (
    RegExp('(?<![a-z])(?:tambien|aparte|ademas|y\\s+en\\s+(?:el|la)\\s+[a-z]+)\\s+((?:un|una|unos|unas)\\s+$_sinOtra{1,6})(?:a\\s+|por\\s+|en\\s+|de\\s+)?($_n)'),
    (g) => 'y compré ${g[0]}por ${g[1]}',
  ),
  // "fueron 90 la consulta más 65 de las pastillas".
  (
    RegExp('(?<![a-z])(?:y\\s+)?(?:fueron|gaste|pague)\\s+($_n)\\s+(?:en\\s+|de\\s+|por\\s+)?((?:el|la|los|las)\\s+[a-z]+)\\s+(?:y|mas)\\s+($_n)\\s+(?:en|del?|por)\\s+((?:(?:el|la|los|las)\\s+)?[a-z]+)'),
    (g) => 'y gasté ${g[0]} en ${g[1]} y gasté ${g[2]} en ${g[3]}',
  ),
  // "el lavado del carro me lo dejaron a 25".
  (RegExp('(?<![a-z])me\\s+l[oa]s?\\s+(?:dejaron|dejo|vendieron|vendio|cobraron)\\s+(?:a|en|por)\\s+($_n)'), (g) => 'me costó ${g[0]}'),
  (RegExp('(?<![a-z])pedi\\s+($_sinOtra{1,6})(?:me\\s+cobraron|por)\\s+($_n)'), (g) => 'compré ${g[0]}por ${g[1]}'),
  // "el recibo de la luz llegó 134 y vence el lunes 21".
  (
    RegExp(
      '(?<![a-z])((?:el|la)\\s+(?:recibo|cuota|luz|agua|internet|tarjeta|telefono|cable|gas|alquiler|mantenimiento|mensualidad|pension)(?:\\s+(?:del?|la|el|y|con|agua|luz|gas|internet|cable|telefono|banco|colegio|tarjeta|casa|carro|departamento)(?![a-z]))*)\\s+$_une(?:llego|vino|son|es)?\\s*(?:por\\s+|en\\s+|de\\s+|a\\s+)?($_n)\\s*,?\\s+(?:y\\s+)?(?:se\\s+)?vence\\s+',
    ),
    (g) => 'pagar ${g[0]} ${g[1]} ',
  ),
  (RegExp(r'\s+(?:en|durante)\s+toda\s+la\s+(?:manana|tarde|noche)(?![a-z])()'), (g) => ''),
];

final _desde = RegExp(
  r'(que\s+me\s+debia[n]?)\s+desde\s+(?:el\s+|la\s+|las\s+|hace\s+)?(?:fiestas\s+patrias|navidad|ano\s+nuevo|[a-z]+(?:\s+pasad[oa])?)',
);

final _cambios = <(RegExp, String)>[
  // "compré pan, jamón y queso, todo me salió 16".
  (
    RegExp(
      '(?<![a-z])((?:compre|pague|cancele|saque|pedi)\\s+$_sinOtra{1,18}?)$_une(?<!(?:^|\\s)y\\s)(?:que\\s+)?'
      '(?:me\\s+(?:salio|salieron|costo|costaron|cobro|cobraron)|(?:me\\s+)?fueron|gaste|son|pague)\\s+(?:todo\\s+|en\\s+total\\s+)?$_monto',
    ),
    'por ',
  ),
  // "vendí mi bicicleta y por fin me dieron 300".
  (
    RegExp('(?<![a-z])(vendi\\s+$_sinOtra{1,10}?)$_une(?:y\\s+)?(?:me\\s+(?:dieron|pagaron|dio|pago))\\s+$_monto'),
    'por ',
  ),
  // "pagar el internet el lunes, son 89".
  (
    RegExp(
      '(?<![a-z])((?:pagar|cancelar|pagarle|pago|vence|vencen)\\s+(?:(?!\\d|(?:y|e|pero|gaste|pague|compre|son|que)(?![a-z]))[a-z]+\\s*,?\\s+){1,12}?(?:\\d{1,2}\\s+(?:de\\s+[a-z]+\\s+)?)?)(?:que\\s+)?(?:son|es|seria|serian)\\s+(?:de\\s+)?(?=(?:s/\\s*)?\\d[\\d.,]*\\s*(?:soles|dolares)|s/)',
    ),
    '',
  ),
  // "hice taxi hasta la Molina 28".
  (RegExp(r'(?<![a-z])()(?:hice|tome|agarre)\s+(?:un\s+)?taxi(?=\s+[a-z ]{2,30}?\d)'), 'gasté en taxi'),
  // "dejé 56 soles entre pintura y brochas".
  (RegExp(r'(?<![a-z])()deje\s+(?=\d[\d.,]*\s+soles\s+(?:entre|en)\s)'), 'gasté '),
  (RegExp(r'(?<=\d\s)(soles\s+)entre\s+(?!(?:\d|los\s+\d|yo|mi|todos|nosotros)(?![a-z]))(?=[a-z]+\s+y\s+(?!yo(?![a-z]))[a-z]+)'), 'en '),
  (RegExp(r'(?<![a-z])()si\s+o\s+si\s+'), ''),
];

String acomodar(String dicho, DateTime ahora) {
  // "me debía desde fiestas patrias": antes de que se lea como una fecha.
  final crudo = normFecha(dicho);
  final desde = crudo.length == dicho.length ? _desde.firstMatch(crudo) : null;
  // "a 160 soles las dos": no es la hora.
  var s = prepararDicho(
    (desde == null
            ? dicho
            : dicho.replaceRange(desde.start + desde[1]!.length, desde.end, ''))
        .replaceAll(RegExp(r'(?<=soles)\s+l[ao]s\s+(?:dos|tres)(?=\s|$)'), ''),
    ahora,
  );
  s = _mover(_mover(s, _siempre), _mueven);
  for (final (re, por) in _cambios) {
    // Puede haber más de una: "compré…, compré…".
    for (var vez = 0, desde = 0; vez < 4; vez++) {
      final n = normFecha(s);
      if (n.length != s.length) return s;
      final m = re.allMatches(n, desde).firstOrNull;
      if (m == null) break;
      final queda = m.start + m[1]!.length;
      final cabeza = s.substring(0, queda);
      s = '$cabeza$por${s.substring(m.end)}';
      desde = queda + por.length;
    }
  }
  return s.replaceAll(RegExp(r'\s+(?=,)'), '').replaceAll(RegExp(r'\s{2,}'), ' ').replaceFirst(RegExp(r'^[\s,]+'), '').trim();
}

/// Una frase corta sin lo que estorba; igual que vino si no había nada.
String sinEstorbo(String dicho, DateTime ahora) {
  final s = prepararDicho(dicho, ahora), x = _mover(s, _siempre);
  return x == s ? dicho : x.replaceAll(RegExp(r'\s{2,}'), ' ').replaceFirst(RegExp(r'^[\s,]+(?:y\s+)?'), '').trim();
}

String _mover(String s, List<(RegExp, String Function(List<String>))> reglas) {
  for (final (re, como) in reglas) {
    for (var vez = 0; vez < 3; vez++) {
      final n = normFecha(s);
      if (n.length != s.length) return s;
      final m = re.firstMatch(n);
      if (m == null) break;
      // Los grupos, con sus tildes: van en orden y no se repiten.
      final g = <String>[];
      var i = m.start;
      for (var k = 1; k <= m.groupCount; k++) {
        final a = n.indexOf(m[k]!, i);
        g.add(s.substring(a, a + m[k]!.length));
        i = a + m[k]!.length;
      }
      s = '${s.substring(0, m.start)}${como(g)}${s.substring(m.end)}';
    }
  }
  return s;
}
