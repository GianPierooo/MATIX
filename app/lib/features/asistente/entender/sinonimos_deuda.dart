part of 'compartida.dart';

// Las mil formas de decir lo mismo sobre una deuda, llevadas a las pocas que
// se leen: "me debe(n)", "le debo", "le devolví", "me devolvió", "le presté",
// "pagué N de tal cosa". Son familias de verbos, no frases.

const _no = '(?!(?:y|e|o|me|le|les|que|los|por|de|del|con|como|para|a|al|en|nos|se|yo|tiene|tienen)\\s)';

/// Una persona: "Ana", "mi hermana Rebeca", "don Ramón", "la vecina Tomasa".
const _p = '(?:(?:mi|la|el|don|dona|al)\\s+)?$_no[a-z]+(?:\\s+$_no[a-z]+)?';

/// Dos o más: "Elena y Gustavo", "Fátima, Diego y mi hermano".
const _pp = '$_p(?:\\s*,\\s*$_p)*\\s+(?:y|e)\\s+$_p';
const _dar = '(?:pagar|dar|pasar|devolver|depositar|yapear|plinear|transferir|girar|reembolsar)';
const _den = '(?:paguen?|den?|pasen?|devuelvan?|depositen?|yapeen?|transfieran?|cancelen?)';
const _saldar = '(?:salde|liquide|cancele|pague|devolvi|regrese|termine\\s+de\\s+pagar)';
const _todoYo =
    '(?:(?:y\\s+)?(?:(?:l[oa]|l[oa]s)\\s+(?:puse|pague|cubri|cancele)\\s+(?:(?:todo|toda|completo|completa|entero|entera)\\s+)?yo|'
    'yo\\s+(?:l[oa]s?\\s+)?(?:puse|pague|cubri|cancele)(?:\\s+(?:todo|toda|completo|completa))?|'
    'l[oa]\\s+(?:pague|cubri|puse)\\s+(?:completa|completo|entera|entero|todo|toda)(?:\\s+yo)?))';

String _debe(String quien) => RegExp(r'\s(?:y|e)\s|,').hasMatch(quien) ? 'me deben' : 'me debe';

final _sinonimos = <(RegExp, String Function(List<String>))>[
  // ── Cada uno ──
  (RegExp(r'(?<=\d(?:\s+(?:soles|dolares))?\s+)(?:cada\s+cual|por\s+cabeza|por\s+persona|a\s+cada\s+uno|c/u)(?![a-z])()'), (g) => 'cada uno'),
  // "Valeria Ronald y Milena": tres, sin la coma. "Ana María y Luis", no.
  (
    RegExp('(?<![a-z,]\\s)(?<![a-z])([a-z]{3,})\\s+([a-z]{3,})(?=\\s+y\\s+(?:yo(?![a-z])|[a-z]{3,}\\s+(?:me|tienen|y\\s+yo|cada|\$)))'),
    (g) => _dosNombres(normFecha(g[0]), normFecha(g[1])) ? '${g[0]}, ${g[1]}' : '${g[0]} ${g[1]}',
  ),

  // "el gordo Pancho 45": con el nombre basta.
  (RegExp(r'(?<![a-z])(?:el|la)\s+(?:gord[oa]|flac[oa]|chin[oa]|negr[oa]|zamb[oa]|colorad[oa]|chat[oa])\s+(?=[a-z]{3,}\s+(?:s/\s*)?\d)()'), (g) => ''),
  // "mitad Rubén, mitad yo".
  (RegExp('mitad\\s+($_p)\\s*,?\\s+(?:y\\s+)?mitad\\s+yo'), (g) => 'a medias entre ${g[0]} y yo'),

  // ── Me deben ──
  (RegExp(r'(?<![a-z])me\s+qued(?:o|aron)\s+debiendo(?![a-z])()'), (g) => 'me debe'),
  (RegExp('(?<![a-z])me\\s+(?:tiene|tienen)\\s+que\\s+reponer(?=\\s+(?:s/\\s*)?\\d)()'), (g) => 'me deben'),
  (RegExp(r'(?<![a-z])cada\s+una\s+de\s+l[oa]s\s+[a-z]+\s+([a-z]+\s+y\s+[a-z]+)\s+me\s+debe(?![a-z])'), (g) => 'cada uno de ${g[0]} me debe'),
  // "abónale a la cuenta de Estefany 25 que me acaba de dar".
  (RegExp('(?<![a-z])(?:abonale|ponle|apuntale)\\s+a\\s+la\\s+cuenta\\s+de\\s+($_p)\\s+$_plata\\s+que\\s+me\\s+(?:acaba\\s+de\\s+(?:dar|pagar)|dio|pago)'), (g) => '${g[0]} me devolvió ${g[1]}${g[2]}'),
  // "ya les devolví la plata a Iker 60 y a Luzmila 15".
  (RegExp('(?<![a-z])les?\\s+devolvi\\s+(?:la\\s+plata|el\\s+dinero|su\\s+plata)\\s+(a\\s+$_p)\\s+$_plata\\s+y\\s+(a\\s+$_p)\\s+$_plata'), (g) => 'le devolví ${g[1]}${g[2]} ${g[0]} y ${g[4]}${g[5]} ${g[3]}'),
  (RegExp('(?<![a-z])me\\s+(?:cancelo|yapeo|pago|deposito)(?=\\s+los\\s+(?:s/\\s*)?\\d.{0,20}\\s+que\\s+me\\s+debia)()'), (g) => 'me devolvió'),
  (RegExp('(?<![a-z])me\\s+(?:yapearon|pagaron|depositaron)\\s+($_p)\\s+$_plata\\s+y\\s+($_p)\\s+$_plata\\s+de\\s+su\\s+deuda'), (g) => '${g[0]} me devolvió ${g[1]}${g[2]} y ${g[3]} ${g[4]}${g[5]}'),
  // Fueron con alguien y falta ver cómo.
  (RegExp(r'(?<![a-z])(?:y\s+)?(?:falta|hay\s+que|quedamos\s+en)\s+(?:ver\s+como\s+l[oa]\s+(?:partimos|dividimos)|arreglar\s+despues)(?![a-z])()'), (g) => 'nadie me pagó'),
  (RegExp(r'(?<![a-z])y\s+[a-z]+\s+(?:con|y)\s+[a-z]+\s+(?:todavia|aun)\s+no\s+(?:sueltan|ponen|pagan|dan)(?:\s+nada)?()'), (g) => 'nadie me pagó'),
  (RegExp(r'(?<![a-z])(?:me\s+toco|tuve\s+que)\s+pagar(?=\s.*\d)()'), (g) => 'pagué'),
  (RegExp(r'(?<![a-z])me\s+adeuda(n)?(?![a-z])'), (g) => 'me debe${g[0]}'),
  (RegExp(r'(?<![a-z])(?:esta|anda|sigue)(n)?\s+debiendome(?![a-z])'), (g) => 'me debe${g[0]}'),
  // "me está debiendo".
  (RegExp(r'(?<![a-z])me\s+(?:esta|anda|sigue)(n)?\s+debiendo(?![a-z])'), (g) => 'me debe${g[0]}'),
  (RegExp('(?<=[a-z]\\s)tiene(n)?\\s+que\\s+${_dar}me(?=\\s+(?:como\\s+|los\\s+)?(?:s/\\s*)?\\d)()'), (g) => 'me debe${g[0]}'),
  (RegExp('(?<![a-z])me\\s+tiene(n)?\\s+que\\s+$_dar(?=\\s+(?:$_p\\s+)?(?:los\\s+)?(?:s/\\s*)?\\d)()'), (g) => 'me debe${g[0]}'),
  (
    RegExp('(?<![a-z])(?:falta|espero|estoy\\s+esperando)n?\\s+que\\s+($_pp|$_p)\\s+me\\s+$_den(?:\\s+(?:los|las|sus))?\\s+$_plata'),
    (g) => '${g[0]} ${_debe(g[0])} ${g[1]}${g[2]}',
  ),
  (
    RegExp('(?<![a-z])(?:aun|todavia)\\s+no\\s+me\\s+(?:pagan?|devuelven?|dan?|pasan?)\\s+(?:ni\\s+)?($_p)\\s+(?:ni|y)\\s+($_p)\\s+(?:los\\s+)?$_plata'),
    (g) => '${g[0]} y ${g[1]} me deben ${g[2]}${g[3]}',
  ),
  // "tengo por cobrar 320 a los hermanos Quispe".
  (
    RegExp('(?<![a-z])(?:(?:tengo|me\\s+queda|me\\s+falta)\\s+por\\s+cobrar(?:l[eo]s?)?|me\\s+(?:toca|falta)\\s+cobrarles?)\\s+$_plata\\s+a\\s+(l[oa]s\\s+[a-z]+(?:\\s+(?:del?\\s+)?(?!por\\s|para\\s|y\\s)[a-z]+)?|$_pp|$_p)(?=\\s*\$|\\s*,|\\s+(?:por|de|para|del)\\s)'),
    (g) => '${g[2]} ${g[2].startsWith(RegExp('l[oa]s ', caseSensitive: false)) ? 'me deben' : _debe(g[2])} ${g[0]}${g[1]}',
  ),
  (
    RegExp('(?<![a-z])(?:(?:tengo|me\\s+queda|me\\s+falta)\\s+por\\s+cobrar(?:les?)?|me\\s+(?:toca|falta)\\s+cobrarles?)\\s+$_plata\\s+a\\s+($_p)\\s+y\\s+$_plata\\s+a\\s+($_p)'),
    (g) => '${g[2]} me debe ${g[0]}${g[1]} y ${g[5]} me debe ${g[3]}${g[4]}',
  ),
  // "la vecina Tomasa tiene una conmigo de 30".
  (
    RegExp('($_p)\\s+tiene\\s+una(?:\\s+deuda)?\\s+conmigo\\s+(?:de\\s+)?$_plata'),
    (g) => '${g[0]} me debe ${g[1]}${g[2]}',
  ),
  (
    RegExp('($_p)\\s+tiene\\s+una\\s+deuda\\s+(?:de\\s+)?$_plata\\s+conmigo'),
    (g) => '${g[0]} me debe ${g[1]}${g[2]}',
  ),

  // ── Debo ──
  (
    RegExp('(?<![a-z])(?:tengo\\s+que|debo|me\\s+toca)\\s+(${_dar}les?)\\s+(.{3,60}?)\\s+que\\s+(?:me\\s+)?(?:l[oa]s?\\s+)?(?:presto|prestaron|habian?\\s+prestado)(?![a-z])'),
    (g) => 'le debo ${g[1]}',
  ),
  (
    RegExp('(?<![a-z])(entre\\s+)?($_p\\s+y\\s+yo|yo\\s+y\\s+$_p)\\s+tenemos\\s+una\\s+deuda\\s+(?:de\\s+)?$_plata\\s+con\\s+($_p)'),
    (g) => '${g[1]} le debemos ${g[2]}${g[3]} a ${g[4]}',
  ),
  (RegExp('(?<![a-z])tengo\\s+una\\s+deuda\\s+(?:de\\s+)?$_plata\\s+con\\s+($_p)'), (g) => 'le debo ${g[0]}${g[1]} a ${g[2]}'),
  (RegExp('(?<![a-z])tengo\\s+una\\s+deuda\\s+con\\s+($_p)\\s+(?:de|por)\\s+$_plata'), (g) => 'le debo ${g[1]}${g[2]} a ${g[0]}'),
  (
    RegExp('(?<![a-z])la\\s+deuda\\s+con\\s+($_p)\\s+es\\s+(?:de\\s+)?$_plata\\s+y\\s+(?:la\\s+)?(?:partimos|pagamos|dividimos)\\s+(?:entre\\s+)?($_p)\\s+y\\s+yo'),
    (g) => '${g[3]} y yo le debemos ${g[1]}${g[2]} a ${g[0]}',
  ),
  (RegExp(r'(?<![a-z])(les?)\s+estamos\s+debiendo(?![a-z])'), (g) => '${g[0]} debemos'),
  (RegExp(r'(?<![a-z])(les?)\s+estoy\s+debiendo(?![a-z])'), (g) => '${g[0]} debo'),
  // "al contador le debemos 500 mi socio Ramiro y yo".
  (
    RegExp('(?<![a-z])(al?\\s+$_p)\\s+(les?\\s+debemos)\\s+$_plata\\s+($_p)\\s+y\\s+yo'),
    (g) => '${g[4]} y yo ${g[1]} ${g[2]}${g[3]} ${g[0]}',
  ),
  // "don Ramón nos fió 110 a mí y a mi roommate".
  (
    RegExp('(?<![a-z])($_p)\\s+nos\\s+(?:fio|presto)\\s+$_plata\\s+a\\s+mi\\s+y\\s+a\\s+($_p)'),
    (g) => '${g[3]} y yo le debemos ${g[1]}${g[2]} a ${g[0]}',
  ),
  // "mi jefe me prestó 250 y mi hermana 100".
  (
    RegExp('(?<![a-z])($_p)\\s+me\\s+presto\\s+$_plata\\s+y\\s+($_p)\\s+(?:me\\s+presto\\s+)?$_plata'),
    (g) => 'le debo ${g[1]}${g[2]} a ${g[0]} y ${g[4]}${g[5]} a ${g[3]}',
  ),

  // ── Presté ──
  (
    RegExp('(?<![a-z])les?\\s+fie\\s+(?:[a-z]+\\s+)?(a\\s+$_p)\\s+(?:por\\s+)?$_plata\\s+y\\s+(a\\s+$_p)\\s+(?:por\\s+)?$_plata'),
    (g) => 'le presté ${g[1]}${g[2]} ${g[0]} y le presté ${g[4]}${g[5]} ${g[3]}',
  ),
  (
    RegExp('(?<![a-z])(les?)\\s+(?:di|pase|yapee|transferi|deposite)\\s+$_plata\\s+(a\\s+(?:$_pp|$_p))(?=\\s.*(?:me\\s+l[oa]s?\\s+(?:tienen?\\s+que|van?\\s+a|devuelven?)|prestad[oa]s?))'),
    (g) => '${g[0]} presté ${g[1]}${g[2]} ${g[3]}',
  ),

  // ── Devolví ──
  (RegExp('(?<![a-z])(les?)\\s+(?:regrese|reembolse|reintegre)(?![a-z])'), (g) => '${g[0]} devolví'),
  // "a Hugo le devolví 48".
  (
    RegExp('(?<![a-z])(al?\\s+$_p)\\s+le\\s+(?:devolvi|pague)\\s+$_plata\\s+y\\s+(al?\\s+$_p)\\s+(?:le\\s+(?:devolvi|pague)\\s+)?$_plata'),
    (g) => 'le devolví ${g[1]}${g[2]} ${g[0]} y ${g[4]}${g[5]} ${g[3]}',
  ),
  (
    RegExp('(?<![a-z])le\\s+(?:entregue|di|devolvi|pague)\\s+(al?\\s+$_p)\\s+(?:los\\s+|sus\\s+)?$_plata(?:\\s+que\\s+le\\s+debia)?\\s+y\\s+(al?\\s+$_p)\\s+(?:sus\\s+|los\\s+)?$_plata(?:\\s+que\\s+le\\s+debia)?'),
    (g) => 'le devolví ${g[1]}${g[2]} ${g[0]} y ${g[4]}${g[5]} ${g[3]}',
  ),
  (
    RegExp('(?<![a-z])le\\s+(?:entregue|di|deposite|transferi)\\s+(al?\\s+$_p)\\s+(?:los\\s+|sus\\s+)?$_plata\\s+que\\s+le\\s+debia'),
    (g) => 'le devolví ${g[1]}${g[2]} ${g[0]}',
  ),
  (
    RegExp('(?<![a-z])$_saldar\\s+(?:lo\\s+que\\s+(?:le\\s+)?debia|(?:mi|la)\\s+deuda|mis\\s+deudas|cuentas)\\s+con\\s+($_p)\\s+(?:de\\s+)?$_plata\\s+y\\s+con\\s+($_p)\\s+(?:de\\s+)?$_plata'),
    (g) => 'le devolví ${g[1]}${g[2]} a ${g[0]} y ${g[4]}${g[5]} a ${g[3]}',
  ),
  (
    RegExp('(?<![a-z])$_saldar\\s+(?:lo\\s+que\\s+(?:le\\s+)?debia|(?:mi|la)\\s+deuda|cuentas)\\s+con\\s+($_p)\\s+(?:de\\s+|eran\\s+|fueron\\s+)?$_plata'),
    (g) => 'le devolví ${g[1]}${g[2]} a ${g[0]}',
  ),

  // ── Me devolvieron ──
  (
    RegExp('(?<![a-z])me\\s+(?:cancelaron|saldaron|pagaron|liquidaron)\\s+(?:por\\s+fin\\s+)?(?:su|la|sus)\\s+(?:deudas?|partes?)\\s+(?=$_p\\s+(?:s/\\s*)?\\d)()'),
    (g) => 'me devolvieron ',
  ),
  (
    RegExp('(?<![a-z])(?:me\\s+)?(?:abono|pago|devolvio|transfirio|regreso)\\s+($_p)\\s+$_plata\\s+y\\s+($_p)\\s+$_plata\\s+de\\s+lo\\s+que\\s+me\\s+debian?'),
    (g) => '${g[0]} me devolvió ${g[1]}${g[2]} y ${g[3]} ${g[4]}${g[5]}',
  ),
  (RegExp('(?<![a-z])me\\s+(?:transfiri|deposit|yape|regres|reembols|gir)(?:o|io)(?=\\s+(?:los\\s+)?(?:s/\\s*)?\\d.{0,20}\\s+que\\s+me\\s+debia)()'), (g) => 'me devolvió'),
  (
    RegExp('(?<![a-z])recibi\\s+$_plata\\s+de\\s+($_p)\\s+y\\s+$_plata\\s+de\\s+($_p)(?=\\s+(?:por|de)\\s+(?:la|su|lo)\\s+(?:deuda|prestamo|que\\s+me))'),
    (g) => '${g[2]} me devolvió ${g[0]}${g[1]} y ${g[5]} ${g[3]}${g[4]}',
  ),

  // ── Pagué yo ──
  // "del equipo al campeonato 280 y hay que cobrarle a cada jugador".
  (
    RegExp('(?:y\\s+)?(?:ahora\\s+)?(?:hay\\s+que|tengo\\s+que|falta|toca)\\s+cobrarles?\\s+(?:su\\s+parte\\s+)?a\\s+(?:cada\\s+[a-z]+|todos|los\\s+demas|l[oa]s\\s+[a-z]+)\\s*\$()'),
    (g) => 'me falta cobrarles',
  ),
  (RegExp('(?:y\\s+)?(?:nadie|ninguno)\\s+(?:me\\s+)?(?:ha\\s+dado|dio|da|ha\\s+puesto|ha\\s+pagado)(?:\\s+(?:nada|un\\s+sol|su\\s+parte))?()'), (g) => 'nadie me pagó'),
  (RegExp('porque\\s+(?:los\\s+demas|nadie|los\\s+otros)\\s+(?:no\\s+)?(?:tenian?|traian?|trajeron|llevaron|llevaban?)(?:\\s+[a-z]+){1,3}()'), (g) => 'nadie me pagó'),
  (
    RegExp('hicimos\\s+(?:una\\s+)?(?:chancha|bolsa|colecta)\\s+para\\s+((?:el|la|los|las|un|una)\\s+[a-z]+(?:\\s+[a-z]+)?)\\s+pero\\s+(?:al\\s+final\\s+)?(?:$_todoYo|puse\\s+yo(?:\\s+todo)?|pague\\s+yo(?:\\s+todo)?)\\s+$_plata'),
    (g) => 'pagué ${g[1]}${g[2]} de ${g[0]} nadie me pagó',
  ),
  // "me fui a medias con Kevin en la impresora que costó 260 y la pagué yo".
  (
    RegExp('(?:me\\s+fui|fui|voy|vamos|fuimos)\\s+(?:a\\s+medias|miti\\s*miti|mitad\\s+(?:y\\s+)?mitad)\\s+con\\s+($_p)\\s+(?:en|con|por)\\s+((?:el|la|los|las|un|una)\\s+[a-z]+(?:\\s+(?!que)[a-z]+)?)\\s+(?:que\\s+)?(?:costo|salio|fue|cuesta|vale)?\\s*(?:de\\s+)?$_plata\\s*(?:$_todoYo)?'),
    (g) => 'pagué ${g[2]}${g[3]} de ${g[1]} a medias con ${g[0]}',
  ),
  (
    RegExp('($_p)\\s+y\\s+yo\\s+vamos\\s+(?:a\\s+medias|miti\\s*(?:miti)?|mitad\\s+(?:y\\s+)?mitad)\\s+con\\s+(?:los\\s+)?$_plata\\s+del?\\s+((?:(?:el|la|los|las)\\s+)?[a-z]+)\\s+que\\s+ya\\s+pague'),
    (g) => 'pagué ${g[1]}${g[2]} de ${g[3]} a medias con ${g[0]}',
  ),
  // "…y con Esteban la partimos en dos".
  (RegExp('y\\s+con\\s+($_p)\\s+(?:l[oa]s?\\s+)?(?:partimos|dividimos|vamos)\\s+(?:en\\s+(?:2|dos)|a\\s+medias|a\\s+la\\s+mitad)'), (g) => 'a medias con ${g[0]}'),
  // "la cuenta salió 126, la cubrí yo", "150 soles lo puse yo dividido entre…".
  (
    RegExp('^((?:(?:ayer|anoche|hoy)\\s+)?)((?:el|la|los|las)\\s+(?!cuenta\\s+de\\s+[a-z]+\\s+es)[a-z]+(?:\\s+(?!salio|costo|fue|me\\s|nos\\s|le\\s|y\\s|que\\s)[a-z]+){0,4})\\s+(?:salio\\s+|costo\\s+|fue\\s+|fueron\\s+|salieron\\s+)?(?:en\\s+|a\\s+)?$_plata\\s*,?\\s+$_todoYo'),
    (g) => '${g[0]}pagué ${g[2]}${g[3]} de ${g[1]}',
  ),
  (RegExp('(?:lo\\s+)?dividid[oa]s?\\s+entre\\s+(?:los\\s+|las\\s+)?(?:\\d+\\s+)?(?:hermanos|hermanas|amigos|amigas|primos|primas)\\s+($_pp)\\s+y\\s+yo()'), (g) => 'entre ${g[0]} y yo'),
  // "por los cuatro que vamos".
  (RegExp(r'(?:por|para)\s+l[oa]s\s+(\d{1,2})\s+que\s+(?:vamos|fuimos|somos|iremos)(?![a-z])'), (g) => 'somos ${g[0]}'),
  // "adelanté 240 del tour": lo pagó por todos.
  (RegExp('(?<![a-z])(?:yo\\s+)?adelante\\s+(?=(?:s/\\s*)?\\d.*(?:somos\\s+\\d|entre\\s+\\d))()'), (g) => 'pagué '),
  // "a 22 nos tocó cada uno la cena con Álvaro y Jazmín y yo puse todo".
  (
    RegExp('a\\s+$_plata\\s+nos\\s+(?:toco|salio|toca|sale)\\s+(?:a\\s+)?cada\\s+uno\\s+((?:el|la|los|las)\\s+[a-z]+)\\s+con\\s+($_pp)\\s*,?\\s+$_todoYo'),
    (g) {
      // Dijo lo de cada uno: el total es por los que fueron, él incluido.
      final n = RegExp(r'\s(?:y|e)\s|,').allMatches(g[3]).length + 2;
      final v = (double.tryParse(g[0]) ?? 0) * n;
      return 'pagué ${_num(v)}${g[1]} de ${g[2]} entre ${g[3]} y yo';
    },
  ),
];

/// "Valeria Ronald" son dos personas; "Ana María" y "José Luis", una.
bool _dosNombres(String a, String b) =>
    (_nombresComunes.contains(a) || _depila.contains(a)) &&
    (_nombresComunes.contains(b) || _depila.contains(b)) &&
    !const {
      'maria', 'jose', 'luis', 'carlos', 'alberto', 'antonio', 'marina', 'isabel', 'elena', 'pilar', //
      'fernanda', 'miguel', 'angel', 'manuel', 'eduardo', 'enrique', 'andres', 'jesus', 'fernando',
      'cecilia', 'lucia', 'rosa', 'luisa', 'teresa', 'paula', 'cristina', 'carolina', 'david', 'daniel',
    }.contains(b);
