/// Deja lo dictado listo para separarlo: errores típicos del dictado, horas y
/// montos hablados y correcciones sobre la marcha ("a las 5, no, mejor a las
/// 6"). Puro. No quita nada con contenido: solo reescribe formas de decir.
library;

import '../../../core/comandos/fechas_es.dart' show normFecha;
import '../nlu/normalizar.dart';
import 'sueno_dicho.dart' show horasDeSueno;
import 'ruido.dart';
import 'tiempo.dart';
import 'vocabulario.dart';

RegExp _re(String s) => RegExp(s, caseSensitive: false, unicode: true);

/// Borde de palabra que respeta tildes y eñes.
const _i = r'(?<![\p{L}\d])';
const _f = r'(?![\p{L}\d])';

final List<(RegExp, String)> _dictado = [
  (_re('$_i(?:ke|q)$_f'), 'que'),
  (
    _re('${_i}ay(?= (?:que|pendientes?|algo|clases?|tareas?|reuni[oó]n)$_f)'),
    'hay',
  ),
  (
    _re('^(?:quiero|necesito|quisiera|me gustaria) que me (?:recuerdes|avises|hagas acordar)(?: que| de)?$_f'),
    'recuérdame',
  ),
  // "que saque la ropa mañana" es un pedido, no una pregunta.
  (
    _re('^que (?=(?:(?:me|le|les|lo|la|los|las) )?(?:${verbosQue.keys.join('|')})$_f)(?!deje de )'),
    'recuérdame que ',
  ),
  // Horas dichas de otra forma.
  (
    _re(
      '${_i}desde (las? \\d{1,2}(?::\\d{2})?)$_f(?!.*(?:hasta| a las? )|\\s+a\\s)',
    ),
    r'a $1',
  ),
  // "compra de útiles 80", "el gasto de 20 en taxi": plata que ya salió.
  (_re('^compra (?:del? )(?=.*\\d)'), 'gasté en '),
  (_re('^compra (?=(?:s/ ?)?\\d+(?:[.,]\\d+)? (?:soles )?(?:en|de|por)$_f)'), 'gasté '),
  (_re('^(?:el |un )?gasto de (?=(?:s/ ?)?\\d)'), 'gasté '),
  (_re('${_i}a la noche$_f'), 'en la noche'),
  // "este 30", "el 2 a más tardar".
  (_re('${_i}(?:para )?este (\\d{1,2})(?=\$|,| (?:a|en|por|y|tengo|hay|vence)$_f)'), r'el $1'),
  (_re('(?:^|,? )(?:a m[aá]s tardar|como m[aá]ximo|a lo mucho)$_f'), ''),
  (_re('${_i}(?:bien )?tempranito$_f'), 'temprano'),
  (_re('${_i}(?:en|por) la (ma[ñn]an|tard)it?a$_f'), r'en la $1a'),
  (_re('${_i}(?:en|por) la (?:nochecita|nochesita)$_f'), 'en la noche'),
  (_re('${_i}ahorita (?=(?:en|por) la (?:ma[ñn]ana|tarde|noche)$_f)'), 'hoy '),
  (_re('^(?:tengo|me dieron|me muero de|ando con) ganas de (?=\\p{L}+[aei]r)'), 'quiero '),
  (_re('^me (?=(?:tengo que|quiero|debo|voy a) \\p{L}+[aei]r(?:me|le|lo|la)?$_f)'), ''),
  (_re('(?<=\\p{L}) (?:pe|pes|pues),'), ','),
  // Plata dicha de otra forma.
  (_re('$_i(?:1 |un )?sol (?:con )?(?:50|cincuenta)$_f'), '1.50 soles'),
  (
    _re('$_i(\\d+) sol(?:es)? con (\\d{2})(?: c[eé]ntimos)?$_f(?! sol)'),
    r'$1.$2 soles',
  ),
  (_re('${_i}se (?:(?:me|nos) )?(?:fueron|fue) (?=\\d+(?:[.,]\\d+)?(?: soles)? en$_f)'), 'gasté '),
  (
    _re('${_i}me cobr(?:aron|[oó]) (?=\\d+(?:[.,]\\d+)?(?: soles)? (?:en|por)$_f)'),
    'gasté ',
  ),
  (
    _re(
      '$_i(me (?:pagaron|dieron|yapearon)) (\\d+(?:[.,]\\d+)?) y (\\d+(?:[.,]\\d+)?)(?=\\s*(?:\$|,|y ))',
    ),
    r'$1 $2 y $1 $3',
  ),
  // "la cuota 7 del celular 129": el 7 no es plata.
  (_re('${_i}cuota (\\d{1,2}) (?=del? .*\\d)'), r'cuota número $1 '),
  (_re('^pesaje(?: de)?(?: hoy)? (?=\\d)'), 'pesé '),
  (
    _re(
      '${_i}y (?:ahora|luego|despu[eé]s) (?=(?:un|una) (?:batido|jugo|caf[eé]|yogur|fruta|pl[aá]tano|manzana|sandwich|s[aá]nguche|pan|ensalada)$_f)',
    ),
    'y comí ',
  ),
  (_re('${_i}ay(?= (?:un|una|\\p{L}+(?:ci[oó]n|si[oó]n))$_f)'), 'hay'),
  (_re('${_i}(?:senamos|zenamos)$_f'), 'cenamos'),
  (_re('$_i(\\d+) punto (\\d{1,2})$_f'), r'$1.$2'),
  // "de 9 a 12 de la mañana": la primera también es de la mañana.
  (
    _re(
      '${_i}de (?:las? )?(\\d{1,2}(?::\\d{2})?) a (?:las? )?(\\d{1,2}(?::\\d{2})?) (?:de|en) la mañana$_f',
    ),
    r'de $1am a $2 de la mañana',
  ),
  (
    _re(
      '^(?:mi |el |un )?vaso de agua(?: de la (?:mañana|tarde|noche))? (?:listo|hecho|tomado|ya)\$',
    ),
    'tomé un vaso de agua',
  ),
  // "no te olvides de recordarme el puntero" es un solo pedido.
  (_re('${_i}no te olvides de recordarme$_f'), 'recuérdame'),
  (_re('${_i}aser$_f'), 'hacer'),
  (_re('${_i}asta$_f'), 'hasta'),
  (_re('${_i}boy a$_f'), 'voy a'),
  // "Pepe me yapeo 35" sin tilde: se lo yapearon, no yapeó él.
  (_re('$_i(me|nos) (?:yapeo|yapé)$_f(?=\\s+(?:s/|\\d))'), r'$1 yapeó'),
  (_re('${_i}(?:yapié|yapie|yapeo|yapé)$_f(?=\\s+(?:s/|\\d))'), 'yapeé'),
  (
    _re(
      '${_i}yape$_f(?=\\s+\\d+(?:[.,]\\d+)?\\s*(?:sol(?:es)?\\s+)?(?:a|al|en|de|por)$_f)',
    ),
    'yapeé',
  ),
  // Verbos que el teclado o el dictado escriben mal.
  (_re('${_i}(?:conpr|kompr)(?=[eé]$_f|ar$_f|ado$_f)'), 'compr'),
  (_re('${_i}almor[sz][eé]$_f'), 'almorcé'),
  (_re('${_i}hi[sz]e$_f'), 'hice'),
  (_re('${_i}ne[sc]e[sc]ito$_f'), 'necesito'),
  (_re('${_i}ber$_f'), 'ver'),
  (_re('${_i}(?:(?:ahora|ya|solo)\\s+)+(?:me\\s+)?falta$_f'), 'falta'),
  (_re('${_i}y tambi[eé]n de (?=\\p{L}+[aei]r)'), 'y '),
  (
    _re('${_i}(?:me )?olvid[eé] (?=(?:el|la|los|las|mi) .*an[oó]talo)'),
    'me falta ',
  ),
  (_re('${_i}jueve$_f'), 'jueves'),
  (_re('(?<=$_i(?:el|este|pr[oó]ximo) )marte$_f'), 'martes'),
  (_re('$_i(?:asme|asme|hasme) acordar$_f'), 'hazme acordar'),
  (_re('$_i(despierta|levanta|recuerda|anota|agenda|avisa) me$_f'), r'$1me'),
  (
    _re(
      '^tengo (?:\\d+|varios|varias|unos|unas) (?:pendientes?|cosas?|tareas?)(?: (?:por|que) hacer)?$_f[,:]?\\s+(?=\\p{L})',
    ),
    'tengo que ',
  ),
  (
    _re(
      '^(?:hola|buenas(?: tardes| noches)?|buenos d[ií]as|oye|hey)[,]? matix[,]?\\s+(?:por ?fa(?:vor)?\\s+)?(?=\\p{L})',
    ),
    '',
  ),
  (_re('${_i}me (?:anotas|apuntas)$_f'), 'anótame'),
  (_re('${_i}me (?:agendas|programas)$_f'), 'agéndame'),
  (_re('${_i}desa(?:ll|y)un[eé]$_f'), 'desayuné'),
  (_re('${_i}(?:alluda|alludame)$_f'), 'ayuda'),
  (_re('${_i}(?:yapi[oó]|llap[eé]o)$_f'), 'yapeó'),
  (_re('${_i}(?:yapiaron|llapearon)$_f'), 'yapearon'),
  (_re('${_i}(?:lebant)(?=\\p{L})'), 'levant'),
  (
    _re(
      '$_i(?<!(?:mi|un|tu|su|al|el|otro) )(?:oye|oe|hey|hola)?\\s*(?<!(?:mi|un|tu|su|al|el|otro) )(?:causa|bro|pata|broder|hermano|amigo)$_f[,]?\\s+(?=(?:recu|haz|pon|an[oó]t|ag[eé]n|ap[uú]n|tengo|gast|pagu|que ))',
    ),
    '',
  ),
  (
    _re(
      '^(?:(?:haber|aver|a ver|bueno|ya pues|este(?=\\s+(?:mañana|manana)$_f))$_f[,\\s]*)+',
    ),
    '',
  ),
  // Muletillas en medio de la frase.
  (
    _re('$_i(?:eh+|em+|mmm*|o sea|osea|digamos|pes|pe|pues|oe|causita)$_f[,]?'),
    ' ',
  ),
  (
    _re(
      '${_i}este$_f(?=[,\\s]*(?:eh|y|a ver|tambi[eé]n|\\d|que|tengo|hay|me(?!s$_f)|'
      'gast|pagu|compr|recu|ag[eé]nd|anot|\\p{L}+(?:ar|er|ir)$_f))',
    ),
    ' ',
  ),
  (
    _re(
      '$_i(an[oó]ta(?:me)?|ap[uú]nta(?:me)?|pon(?:me)?|reg[ií]stra(?:me)?) (?:ah[ií]|por ah[ií]|nom[aá]s|por fa(?:vor)?)$_f',
    ),
    r'$1',
  ),
  // Lo que se dice antes de contar algo ya hecho.
  (
    _re(
      '^(?:listo|por fin|al fin|felizmente|menos mal(?: que)?|gracias a dios)$_f[,]?\\s+(?=(?:ya|me|nos|gast|pagu|cobr|vend|compr|termin|acab|llam)\\p{L}*)',
    ),
    '',
  ),
  (_re('$_i(almorc[eé]|desayun[eé]|cen[eé]|lonch[eé]) (?:tarde|temprano|rico)$_f(?= \\p{L})'), r'$1'),
  // "le tengo que hacer el envío" → "tengo que hacerle el envío".
  // "a mi abuela le tengo que comprar gotas".
  (_re('^(a (?:mi |la |el )?\\p{L}+) les? (tengo|tenemos|hay) que (\\p{L}+[aei]r)$_f(.*)\$'), r'$2 que $3$4 $1'),
  (_re('$_i(les?|l[oa]s?) (tengo|tenemos|hay) que (\\p{L}+[aei]r)$_f'), r'$2 que $3$1'),
  // Pedidos educados: "¿puedes quitarme…?" → "quita…".
  (
    _re(
      '^(?:me )?(?:puedes|podr[ií]as|quisiera|quiero) (quita|borra|cancela|elimina|marca|completa|posterga|atrasa|adelanta|tacha|anula|suspende)r(?:me)?$_f',
    ),
    r'$1',
  ),
  (_re('${_i}el otro (lunes|martes|mi[eé]rcoles|jueves|viernes|s[aá]bado|domingo)$_f'), r'el próximo $1'),
  // Horas.
  // "efraín 50 a mí me tocan 80" no es una hora.
  (_re(r'(\d)\s*([ap])\s*\.?\s*m(?![\wáéíóúñ])\.?'), r'$1$2m'),
  (_re('${_i}hoy d[ií]a$_f'), 'hoy'),
  (_re('$_i(mañana|manana|hoy) mismo$_f'), r'$1'),
  (_re('${_i}medio d[ií]a$_f'), 'mediodía'),
  (_re('$_i(?:a la |a )?medianoche$_f'), 'a las 12 de la noche'),
  (
    _re(
      '$_i(?:a eso de|como a|tipo|cerca de|a partir de|sobre|más o menos a|'
      'mas o menos a|para) (las?)(?= \\d)',
    ),
    r'a $1',
  ),
  (_re('${_i}tipo(?= \\d)'), 'a las'),
  (_re('$_i(\\d{1,2}(?::\\d{2})?) (?:en punto|en ponto)$_f'), r'$1'),
  (_re('$_i(\\d{1,2}(?::\\d{2})?) horas?$_f(?<=las? \\d+ horas?)'), r'$1:00'),
  // Plata.
  (_re('$_i(?:una )?medi[ao] (?:luca|sol)$_f'), '0.50 soles'),
  (_re('$_i(?:una|un) (?:luca|sol)$_f'), '1 sol'),
  (_re('${_i}una (?:gamba)$_f'), '100 soles'),
  (_re('${_i}(\\d+) gambas$_f'), r'$100 soles'),
  (_re('${_i}una china$_f'), '0.50 soles'),
  (_re('$_i(?:una quina|una kina)$_f'), '5 soles'),
  (_re('$_i(?:un ferro|una ferro|un ferrito)$_f'), '0.10 soles'),
  (_re('$_i(\\d+) sol(?:es)? y medio$_f'), r'$1.50 soles'),
  (
    _re(
      '$_i(\\d+) (?:sol(?:es)?|con) (\\d{2})(?: c[eé]ntimos)?$_f(?! sol(?:es)?| de |:|%| kilos?| kg)',
    ),
    r'$1.$2 soles',
  ),
  (_re('$_i(\\d+) con (\\d{2})$_f(?= de \\p{L})'), r'$1.$2 soles'),
  (_re('$_i(\\d{3,}) con (\\d{2}) soles$_f'), r'$1.$2 soles'),
  (_re('$_i(\\d+) c[eé]ntimos$_f'), r'0.$1 soles'),
  (_re('$_i(\\d+) con (\\d{2})$_f(?=,? (?:y )?\\p{L}+ (?:por|a|en) \\d)'), r'$1.$2 soles'),
  // Formas de decir que se gastó, entró o se movió plata.
  (
    _re('$_i(\\d+(?:[.,]\\d+)?)(?: soles)? se me (?:fueron|fue|han ido) (?=(?:en|por|con)$_f)'),
    r'gasté $1 soles ',
  ),
  (
    _re('${_i}me (?:baj[eé]|tir[eé]|vol[eé]|quem[eé]) (?=\\d+(?:[.,]\\d+)?(?: soles)? (?:en|por)$_f)'),
    'gasté ',
  ),
  (
    _re('$_i(?:tuve|tuvimos) que (?:soltar|pagar|poner|dar|desembolsar|gastar) (?=(?:como )?\\d)'),
    'gasté ',
  ),
  (_re('${_i}se (?:vendieron|vendi[oó]) (?=\\d)'), 'vendí '),
  (
    _re('^este mes (?=(?:el|la|los|las) .*\\d)'),
    '',
  ),
  (
    _re('(?<=\\d)(?: soles)?,? (?:y )?ya est[aá]n? (?:cancelad|pagad)[oa]s?$_f'),
    ' soles',
  ),
  (
    _re(
      '^(?:mueve|p[aá]sa(?:te|me)?|transfiere|manda) (?=\\d+(?:[.,]\\d+)?(?: soles)? (?:de|del|desde) .* (?:a|al) )',
    ),
    'pasé ',
  ),
  (
    _re(
      '^(?:cargu[eé]|recargu[eé]) (?:el |mi )?(yape|plin) con (\\d+(?:[.,]\\d+)?(?: soles)?) (?:desde|de|del)(?: el| la)? (.+)\$',
    ),
    r'pasé $2 de $3 a $1',
  ),
  // Fechas.
  (_re('${_i}del (\\d{1,2})(?= a las? \\d)'), r'el $1'),
  (_re('${_i}primero de$_f'), '1 de'),
  (
    _re('$_i(?:de aqu[ií] a|de ac[aá] a|dentro de)(?= (?:un|una|media|\\d+) )'),
    'en',
  ),
  (_re('${_i}cada (\\d{1,2}) de(?:l)? mes$_f'), r'cada $1 del mes'),
  (_re('${_i}(?:para )?la pr[oó]xima\$'), 'la próxima semana'),
  (_re('$_i(?:la otra semana|la semana siguiente)$_f'), 'la próxima semana'),
  (
    _re(
      '$_i(?:el |este )?(lunes|martes|mi[eé]rcoles|jueves|viernes|s[aá]bado|'
      'domingo) (?:que viene|pr[oó]ximo|siguiente)$_f',
    ),
    r'el próximo $1',
  ),
  // Pedir que recuerde: todas las formas, a una.
  (
    _re(
      '$_i(?:recordarme|recordar|acu[eé]rdame|hazme acordar|hazme recordar|'
      'haz que me acuerde|no me dejes olvidar|que no se me olvide|'
      'no olvidarme|no olvidar|no te olvides|no me quiero olvidar|'
      '(?:ponme|pon|crea|cr[eé]ame|agrega) (?:un )?recordatorio|recordatorio|'
      '(?:que )?no (?:se me (?:vaya a )?(?:pase|pasar|olvide|olvidar)|me (?:vaya a )?(?:olvide|olvidar)|dejes que (?:me olvide|se me (?:olvide|pase)))|'
      'me (?:avisas|recuerdas|haces acordar)|recu[eé]rdenme)'
      '$_f(?: (?:de|para|que))?$_f',
    ),
    'recuérdame',
  ),
  (
    _re(
      '$_i(?:me olvid[eé]|se me olvid[oó]|se me pas[oó])(?: de)?'
      '(?= \\p{L}+(?:ar|er|ir)(?:me|lo|la|le|se)?$_f)',
    ),
    'recuérdame',
  ),
  (_re('${_i}av[ií]same (?:que|para|de)$_f'), 'recuérdame'),
];

/// Palabras de mando y de tiempo que el dictado o el teclado escriben mal.
/// Solo estas: corregir de más cambiaría lo que dijo.
const _lexico = [
  'necesito',
  'recuerdame',
  'agendame',
  'anotame',
  'despiertame',
  'avisame',
  'levantame',
  'manana',
  'miercoles',
  'viernes',
  'jueves',
  'sabado',
  'domingo',
];
const _bien = {
  'recuerdame': 'recuérdame',
  'agendame': 'agéndame',
  'anotame': 'anótame',
  'despiertame': 'despiértame',
  'avisame': 'avísame',
  'manana': 'mañana',
  'miercoles': 'miércoles',
  'sabado': 'sábado',
};
const _noTocar = {
  'dominio',
  'dominios',
  'vienes',
  'sabana',
  'sabanas',
  'banana',
  'hermana',
  'mananas',
  'sabados',
  'domingos',
  'domino',
  'avisale',
  'avisarme',
  'anotar',
  'recuerdale',
  'semana',
  'ventana',
  'macana',
  'bananas',
  'manzana',
  'nueves',
  'levantarme',
  'levantarse',
  'levantarte',
  'levantate',
};

int _distancia(String a, String b) {
  var prev = List.generate(b.length + 1, (i) => i);
  var ante = prev;
  for (var i = 1; i <= a.length; i++) {
    final cur = List.filled(b.length + 1, i);
    for (var j = 1; j <= b.length; j++) {
      final c = a[i - 1] == b[j - 1] ? 0 : 1;
      var v = prev[j - 1] + c;
      if (prev[j] + 1 < v) v = prev[j] + 1;
      if (cur[j - 1] + 1 < v) v = cur[j - 1] + 1;
      if (i > 1 && j > 1 && a[i - 1] == b[j - 2] && a[i - 2] == b[j - 1]) {
        if (ante[j - 2] + 1 < v) v = ante[j - 2] + 1;
      }
      cur[j] = v;
    }
    ante = prev;
    prev = cur;
  }
  return prev[b.length];
}

String _tipeo(String s) => s.replaceAllMapped(_re(r'\p{L}{6,}'), (m) {
  final w = normFecha(m[0]!);
  if (_lexico.contains(w) || _noTocar.contains(w)) return m[0]!;
  for (final l in _lexico) {
    if ((l.length - w.length).abs() <= 1 && _distancia(w, l) == 1) {
      return _bien[l] ?? l;
    }
  }
  return m[0]!;
});

const _mesesNombre = [
  'enero',
  'febrero',
  'marzo',
  'abril',
  'mayo',
  'junio',
  'julio',
  'agosto',
  'setiembre',
  'octubre',
  'noviembre',
  'diciembre',
];
const _dias = {
  'lunes': 1,
  'martes': 2,
  'miercoles': 3,
  'jueves': 4,
  'viernes': 5,
  'sabado': 6,
  'domingo': 7,
};

/// "el viernes de la próxima semana" y "20/12" → fecha exacta.
String _fechasExactas(String s, DateTime ahora) {
  final hoy = DateTime.utc(ahora.year, ahora.month, ahora.day);
  var r = s.replaceAllMapped(
    _re(
      '$_i(?:el )?(lunes|martes|mi[eé]rcoles|jueves|viernes|s[aá]bado|domingo)'
      ' de (?:la )?(?:pr[oó]xima semana|semana que viene)$_f',
    ),
    (m) {
      final d = hoy.add(
        Duration(days: 7 - (hoy.weekday - 1) + _dias[normFecha(m[1]!)]! - 1),
      );
      return 'el ${d.day} de ${_mesesNombre[d.month - 1]}';
    },
  );
  r = r.replaceAllMapped(
    _re(
      '$_i(?:para )?(?:la )?(?:pr[oó]xima semana|semana que viene),? (?:el )?(lunes|martes|mi[eé]rcoles|jueves|viernes|s[aá]bado|domingo)$_f',
    ),
    (m) {
      final d = hoy.add(
        Duration(days: 7 - (hoy.weekday - 1) + _dias[normFecha(m[1]!)]! - 1),
      );
      return 'el ${d.day} de ${_mesesNombre[d.month - 1]}';
    },
  );
  // Fechas con nombre: se nombra el día y la palabra se queda en el título.
  if (tiemposDe(normFecha(r)).every((t) => !t.dia)) {
    for (final (que, dia) in const [
      ('navidad', '25 de diciembre'),
      ('nochebuena|noche buena', '24 de diciembre'),
      ('año nuevo', '1 de enero'),
      ('fin de año', '31 de diciembre'),
      ('fiestas patrias', '28 de julio'),
      ('san valent[ií]n', '14 de febrero'),
      ('halloween', '31 de octubre'),
      ('reyes', '6 de enero'),
    ]) {
      final m = _re('$_i(?:la |el |en |para |por )*(?:$que)$_f').firstMatch(r);
      if (m != null &&
          _re('$_i(?:de|sobre|del) \$').hasMatch(r.substring(0, m.start)))
        continue;
      if (m == null) continue;
      // "la navidad del otro año".
      final otro = _re('\\s+del? (?:(?:otro|pr[oó]ximo) año|año que viene|${hoy.year + 1})$_f');
      if (que != 'año nuevo' && otro.hasMatch(r)) {
        r = '${r.replaceFirst(otro, '')} el $dia de ${hoy.year + 1}';
        break;
      }
      r = '$r el $dia';
      break;
    }
  }
  r = r.replaceAllMapped(_re(r'(?<![\d/])(\d{1,2})/(\d{1,2})(?![\d/])'), (m) {
    final d = int.parse(m[1]!), mes = int.parse(m[2]!);
    if (d < 1 || d > 31 || mes < 1 || mes > 12) return m[0]!;
    return '$d de ${_mesesNombre[mes - 1]}';
  });
  return r;
}

const _decenas = {
  'veinte': 20, 'treinta': 30, 'cuarenta': 40, 'cincuenta': 50, //
  'sesenta': 60, 'setenta': 70, 'ochenta': 80, 'noventa': 90,
};
const _unidades = {
  'uno': 1, 'un': 1, 'dos': 2, 'tres': 3, 'cuatro': 4, 'cinco': 5, //
  'seis': 6, 'siete': 7, 'ocho': 8, 'nueve': 9, 'diez': 10,
};

String _centimosDichos(String s) {
  final d = _decenas.keys.join('|'), u = _unidades.keys.join('|');
  // Nadie cuenta "treinta y cuatro noventa" si no es un precio; sin nada que
  // siga ("treinta y nueve noventa y uno" se deja como está).
  s = s.replaceAllMapped(
    _re('$_i(?<!las? )($d) y ($u) ($d)$_f(?! y )'),
    (m) => '${_decenas[m[1]!.toLowerCase()]! + _unidades[m[2]!.toLowerCase()]!}.${_decenas[m[3]!.toLowerCase()]}',
  );
  return s.replaceAllMapped(
    _re('$_i($u|\\d+) (soles|d[oó]lares) con ($d)(?: y ($u))?$_f(?: (?:c[eé]ntimos|centavos))?'),
    (m) {
      final n = _unidades[m[1]!.toLowerCase()] ?? int.parse(m[1]!);
      final c = _decenas[m[3]!.toLowerCase()]! + (m[4] == null ? 0 : _unidades[m[4]!.toLowerCase()]!);
      return '$n.$c ${m[2]}';
    },
  );
}

const verbosDePrecio = r'(?:me )?cost[oó]|pagu[eé]|gast[eé]|(?:me )?sali[oó]|(?:me )?cobr(?:[oó]|aron)';
const _enteros = [
  'cero', 'uno', 'dos', 'tres', 'cuatro', 'cinco', 'seis', 'siete', 'ocho', 'nueve', //
  'diez', 'once', 'doce', 'trece', 'catorce', 'quince',
  'diecis[eé]is', 'diecisiete', 'dieciocho', 'diecinueve', 'veinte',
];

/// "gasté doce cincuenta" → "gasté 12.50 soles"; sumado daba 62.
String montoTrasVerbo(String s, String tras) => s.replaceAllMapped(
  _re(
    '(?<=$_i(?:$tras) )(\\d{1,3}|un|${_enteros.skip(1).join('|')}|treinta|cuarenta|cincuenta) (veinte|treinta|cuarenta|cincuenta|sesenta|setenta|ochenta|noventa)$_f(?! (?:soles|y (?:uno|dos|tres|cuatro|cinco|seis|siete|ocho|nueve)$_f|minutos|kilos|por ciento))',
  ),
  (m) {
    final a = m[1]!.toLowerCase();
    final n = int.tryParse(a) ??
        _decenas[a] ??
        (a == 'un' ? 1 : _enteros.indexWhere((e) => RegExp('^$e\$').hasMatch(a)));
    return '$n.${_decenas[m[2]!.toLowerCase()]} soles';
  },
);

/// "tres cincuenta en una gaseosa" → "3.50 soles" (el lector de números
/// haría 53).
String _montoHablado(String s) {
  const u = [
    'un',
    'dos',
    'tres',
    'cuatro',
    'cinco',
    'seis',
    'siete',
    'ocho',
    'nueve',
    'diez',
  ];
  const d = {
    'diez': 10,
    'veinte': 20,
    'treinta': 30,
    'cuarenta': 40,
    'cincuenta': 50,
    'sesenta': 60,
    'setenta': 70,
    'ochenta': 80,
    'noventa': 90,
  };
  // "un cuaderno a 6 cincuenta".
  final t = montoTrasVerbo(
    s,
    'a|en|por|$verbosDePrecio|(?:deben?|debo|debía|prest[eéoó]|prestaron|fi[eéoó])(?: a [a-záéíóúñ]+)?',
  );
  return t.replaceAllMapped(
    _re(
      '$_i(${u.join('|')}|uno)\\s+(${d.keys.join('|')})$_f(?=\\s+(?:en|de|por|porque|que|pero|luego|m[aá]s|a|un|una|el|la)\\s|\\s*(?:\$|,|\\sy\\s))',
    ),
    (m) {
      final a = m[1]!.toLowerCase();
      return '${a == 'uno' ? 1 : u.indexOf(a) + 1}.${d[m[2]!.toLowerCase()]} soles';
    },
  );
}

/// "a las 5 y 40", "7 y media", "cuarto para las 8" → con dos puntos.
String horasDichas(String s) => _horasHabladas(s);

String _horasHabladas(String s) {
  // "a las 5 y 40 de la mañana" → 5:40. Dos cifras y sin una cosa detrás
  // ("a las 5 y 20 soles en pan" son dos cosas).
  var r = s.replaceAllMapped(
    _re(
      '$_i(las? )(\\d{1,2}) (?:y|con) (\\d{2})(?=\\s*(?:[ap]\\.?m|\$|[,.;]|(?:de la|del|y|en|con|para|el|la|que|hoy|mañana|manana|lunes|martes|mi[eé]rcoles|jueves|viernes|s[aá]bado|domingo|minutos|todos|cada|los|porque|pero|luego)$_f|\\p{L}+[aei]r(?:me|te|le|les|lo|la|los|las|se)?$_f))',
    ),
    (m) {
      final h = int.parse(m[2]!), min = int.parse(m[3]!);
      return h < 1 || h > 23 || min > 59 ? m[0]! : '${m[1]}$h:${m[3]}';
    },
  );
  // "a las 6 menos 10" → 5:50.
  r = r.replaceAllMapped(
    _re('${_i}las? (\\d{1,2}) menos (cuarto|\\d{1,2})(?: minutos)?$_f(?!:)'),
    (m) {
      final h = int.parse(m[1]!);
      final min = m[2]!.toLowerCase() == 'cuarto' ? 15 : int.parse(m[2]!);
      if (h < 1 || h > 23 || min < 1 || min > 30) return m[0]!;
      return 'las ${h == 1 ? 12 : h - 1}:${60 - min}';
    },
  );
  // "media hora antes de las 7" → 6:30.
  r = r.replaceAllMapped(
    _re(
      '$_i(media hora|una hora|\\d{1,2} min(?:utos)?) antes de las? (\\d{1,2})(?::(\\d{2}))?$_f',
    ),
    (m) {
      final q = m[1]!.toLowerCase();
      final menos = q.startsWith('media')
          ? 30
          : q.startsWith('una')
          ? 60
          : int.parse(q.split(' ').first);
      final t = int.parse(m[2]!) * 60 + int.parse(m[3] ?? '0') - menos;
      if (t < 60) return m[0]!;
      return 'a las ${t ~/ 60}:${(t % 60).toString().padLeft(2, '0')}';
    },
  );
  // "cuarto para las 8", "10 para las 8" → 7:45, 7:50.
  r = r.replaceAllMapped(
    _re(
      '$_i(?:a (?:las )?|al |a un )?(?:un )?(cuarto|\\d{1,2}) para las? (\\d{1,2})$_f(?!:)',
    ),
    (m) {
      final min = m[1]!.toLowerCase() == 'cuarto' ? 15 : int.parse(m[1]!);
      final h = int.parse(m[2]!);
      if (h < 1 || h > 12 || min < 1 || min > 30) return m[0]!;
      return 'a las ${h == 1 ? 12 : h - 1}:${60 - min}';
    },
  );
  // "a las 7 y 30" → "a las 7:30".
  r = r.replaceAllMapped(
    _re('(${_i}a las? )(\\d{1,2}) y ([1-5]?[05])$_f(?! (?:minutos? (?:de|para)|soles|personas))'),
    (m) => int.parse(m[2]!) > 23
        ? m[0]!
        : '${m[1]}${m[2]}:${m[3]!.padLeft(2, '0')}',
  );
  // "7 y media" sin "a las" (con "a las" ya lo hizo `numerosEnPalabras`).
  r = r.replaceAllMapped(
    _re(
      '$_i(\\d{1,2}) y (media|cuarto)$_f(?! (?:horas?|tazas?|docenas?|kilos?|de (?!la )))',
    ),
    (m) {
      final h = int.parse(m[1]!);
      if (h < 1 || h > 12) return m[0]!;
      final previo = normFecha(r.substring(0, m.start));
      final hora = '$h:${m[2]!.toLowerCase() == 'media' ? '30' : '15'}';
      return RegExp(r'\b(?:las?|de|a|desde|hasta)\s*$').hasMatch(previo)
          ? hora
          : 'a las $hora';
    },
  );
  // "reunión las 5", "dentista las 4 y luego…" → "a las".
  return r.replaceAllMapped(
    _re(
      '(?<!$_i(?:a|de|entre|desde|hasta|y|son|todas|por|en|con)\\s)'
      '${_i}las (\\d{1,2}(?::\\d{2})?(?:[ap]m)?)(?=\\s*(?:\$|,|y\\s|de la\\s|con\\s|en\\s))',
    ),
    (m) => 'a las ${m[1]}',
  );
}

final _marcaCorreccion = _re(
  '[,.\\s]+(?:(?:pero\\s+)?(?:me\\s+rebajaron\\s+|me\\s+cobraron\\s+)?(?:y\\s+)?(?:as[ií]\\s+que|al\\s+final)\\s+(?:fueron|fue)|(?:ay\\s+|uy\\s+)?no[,\\s]+(?:no[,\\s]+)?(?:espera[,\\s]+|perd[oó]n[,\\s]+)?'
  '(?:mejor(?:\\s+(?:dicho|ponlo|ponla|que\\s+sea|p[aá]salo|p[aá]sala))?|digo|miento|mentira|perd[oó]n|fueron|fue|eran|era|son|es)'
  '|(?:a\\s+ver|espera|ah|ay|uy|perd[oó]n)[,\\s]+(?:que\\s+)?no|no[,\\s]+no|mejor\\s+(?:ponlo|ponla|que\\s+sea|p[aá]salo|p[aá]sala|dicho)'
  '|(?:ay[,\\s]+|uy[,\\s]+)?(?:perd[oó]n|digo|mejor dicho|corrijo|me equivoqu[eé]|mentira|miento|no espera)'
  '(?:[,\\s]+(?:no|digo|mejor|que|quise decir))*(?:[,\\s]+(?:fueron|fue|eran|era|son|es))?'
  '|no|mejor)$_f[,\\s]+(?:(?:para|mejor)\\s+)?',
);

/// "dentista a las 5 no mejor a las 6" → "dentista a las 6". Solo cambia un
/// dato por otro de la misma clase (hora por hora, día por día, monto por
/// monto); si no calza, no toca nada.
String aplicarCorrecciones(String s) {
  var r = s;
  for (var vuelta = 0; vuelta < 3; vuelta++) {
    var hecho = false;
    for (final m in _marcaCorreccion.allMatches(r)) {
      final antes = r.substring(0, m.start);
      final despues = r.substring(m.end);
      final suelta = RegExp(
        r'^[,.\s]*(?:no|mejor)[,\s]*(?:para\s+)?$',
        caseSensitive: false,
      ).hasMatch(m[0]!);
      final nuevo = _reemplazar(antes, despues, exigirPegado: suelta);
      if (nuevo == null) continue;
      r = nuevo;
      hecho = true;
      break;
    }
    if (!hecho) return r;
  }
  return r;
}

final _montoIni = _re(
  '^(?:s/\\s*)?(\\d+(?:[.,]\\d{1,2})?)(\\s*sol(?:es)?)?$_f(?!\\s*(?:de\\s+(?:enero|febrero|marzo|abril|mayo|junio|julio|agosto|se[pt]|octubre|nov|dic)|[ap]m|:))',
);

String? _reemplazar(
  String antes,
  String despues, {
  required bool exigirPegado,
}) {
  final n = normFecha(despues);
  final t = tiempoAl(n);
  if (t != null) {
    // El último tramo de la misma clase de lo ya dicho.
    final previos = tiemposDe(normFecha(antes));
    for (final p in previos.reversed) {
      final mismo =
          (t.hora &&
              p.hora &&
              (!(t.dia && !p.dia) || exigirPegado == false && t.partes.first.hora)) || (t.dia && p.dia);
      if (!mismo) continue;
      if (exigirPegado && normFecha(antes).substring(p.fin).trim().isNotEmpty) {
        return null;
      }
      // "el lunes a las 5, digo a las 5:30": solo cambia la hora.
      var ini = p.ini, fin = p.fin;
      if (p.partes.length > 1 && t.partes.length == 1) {
        final parte = p.partes.lastWhere(
          (x) => x.hora == t.partes.single.hora,
          orElse: () => p.partes.last,
        );
        ini = parte.ini;
        fin = parte.fin;
      }
      final viejo = antes.substring(ini, fin);
      var nuevo = despues.substring(0, t.fin);
      // "a las 5 de la tarde, no, a las 6": sigue siendo de la tarde.
      if (t.hora && !_conFranja(n.substring(0, t.fin))) {
        final f = _re(
          '(?:[ap]m|\\s+de la (?:mañana|manana|tarde|noche|madrugada))',
        ).firstMatch(viejo);
        if (f != null) nuevo = '${nuevo.trim()}${f[0]}';
      }
      final cola = despues
          .substring(t.fin)
          .replaceFirst(
            _re('^\\s*(?:a la misma hora|a esa hora|misma hora)$_f'),
            '',
          );
      return '${antes.substring(0, ini)}$nuevo${antes.substring(fin)}$cola';
    }
    return null;
  }
  // "me pagaron 80 por las clases, no, 90 me pagaron".
  final eco = _re(
    '^(?:s/\\s*)?(\\d+(?:[.,]\\d{1,2})?)(?:\\s*sol(?:es)?)?\\s*(?:(?:me|le)\\s+\\p{L}+|fueron|eran)?\\s*\$',
  ).firstMatch(despues);
  if (exigirPegado && eco != null) {
    final v = _re(
      '(?<![\\d:/])\\d+(?:[.,]\\d{1,2})?(?![\\d:]|[ap]m)',
    ).allMatches(antes).toList();
    if (v.length != 1) return null;
    return '${antes.substring(0, v.single.start)}${eco[1]}${antes.substring(v.single.end)}';
  }
  // "vendí en 70 no en 65", "tres vasos no cuatro de agua": pegado al dato.
  if (exigirPegado) {
    final va = _re(
      '^(?:(?:a|en|por|son|de) )?(?:s/\\s*)?(\\d+(?:[.,]\\d{1,2})?)$_f(?! *(?:[ap]m|:))',
    ).firstMatch(despues);
    final vino = _re(
      '(?<![\\d:/])\\d+(?:[.,]\\d{1,2})?(?= *((?:sol(?:es)?|d[oó]lares|vasos?|minutos?|horas?|kil[oó]metros?|km|kilos?|libros?|veces)?(?: de agua)?)\\s*\$)',
    ).firstMatch(antes);
    if (va != null && vino != null) {
      final cola = despues.substring(va.end);
      final unidad = vino[1]!;
      final sigue = unidad.isEmpty || cola.trimLeft().startsWith(unidad);
      return '${antes.substring(0, vino.start)}${va[1]}${sigue ? '' : ' $unidad'}$cola';
    }
    // "le debo 80 a Luis no a Marco": vale el último.
    final a = _re('^(a|con|de|para) (\\p{L}{2,})$_f').firstMatch(despues);
    final b = a == null
        ? null
        : _re('$_i${a[1]} (?:(?:mi|el|la) )?\\p{L}{2,}\\s*\$').firstMatch(antes);
    return b == null ? null : '${antes.substring(0, b.start)}$despues';
  }
  // "llamar a Marcos, no, mejor escribirle": cambia la acción entera.
  if (reInfFuerte.hasMatch(n) || reInfDebil.hasMatch(n)) {
    final v = [
      for (final m in RegExp(r'\b[a-z]+').allMatches(normFecha(antes)))
        if (reInfFuerte.matchAsPrefix(m[0]!) != null) m.start,
    ];
    return v.isEmpty ? null : '${antes.substring(0, v.last)}$despues';
  }
  final conA = despues.replaceFirst(_re('^(?:a|en|por|son) (?=\\d)'), '');
  final m = _montoIni.firstMatch(conA);
  if (m == null) return null;
  final viejos = _re('(?<![\\d:/])(\\d+(?:[.,]\\d{1,2})?)(?![\\d:]|[ap]m)')
      .allMatches(antes)
      .where(
        (x) => !tiemposDe(
          normFecha(antes),
        ).any((p) => x.start >= p.ini && x.end <= p.fin),
      )
      .toList();
  if (viejos.isEmpty) return null;
  final v = viejos.last;
  return '${antes.substring(0, v.start)}${m[1]}${antes.substring(v.end)}'
      '${conA.substring(m.end)}';
}

bool _conFranja(String s) => RegExp(
  r'[ap]m\b|de la (?:manana|tarde|noche|madrugada)|mediodia',
).hasMatch(s);

/// La frase dictada, lista para separar en cosas.
/// Lo que el dictado parte o escribe mal y cambiaría un número o el verbo.
final _antesDeNumeros = [
  (_re('${_i}dos (cientos)$_f'), 'dos'),
  (_re('${_i}tres (cientos)$_f'), 'tres'),
  (_re('${_i}cuatro (cientos)$_f'), 'cuatro'),
  (_re('${_i}seis (cientos)$_f'), 'seis'),
  (_re('${_i}ocho (cientos)$_f'), 'ocho'),
  (_re('${_i}a(?:o|ho)r(r?(?:ar|o|é|e)(?:me)?)(?= (?:\\d|s/|para|cada|dinero|plata|\\p{L}+(?: \\p{L}+)? soles))'), 'ahor'),
  (_re('${_i}(?<=(?:le|les|me|te|a \\p{L}+) )e (prestado|fiado|pagado|devuelto)$_f'), 'he '),
];

String prepararDicho(String texto, DateTime ahora) {
  var s = quitarRuido(horasDeSueno(texto.trim()).replaceAll(RegExp(r'\s*\n+\s*'), ', '));
  // "a siento ochenta": así escribe el dictado "ciento" (y se perdían 100).
  s = s.replaceAllMapped(
    _re('$_i(?:siento|sien) (?=(?:diez|once|doce|trece|catorce|quince|dieci[a-zé]+|veint[a-zéó]+|treinta|cuarenta|cincuenta|sesenta|setenta|ochenta|noventa)$_f)'),
    (_) => 'ciento ',
  );
  // "el 5 mil quinientos": el día y después el monto.
  s = s.replaceAllMapped(
    _re('$_i(el|día|dia) (\\d{1,2}|cinco|diez|quince|veinte|treinta) (?=(?:mil|cien|ciento|doscientos|trescientos|cuatrocientos|quinientos|seiscientos|setecientos|ochocientos|novecientos)$_f)'),
    (m) => '${m[1]} ${m[2]}, ',
  );
  // "treinta y nueve noventa" es 39.90; "tres dólares con noventa y nueve", 3.99.
  s = _centimosDichos(s);
  s = milesDichos(s);
  for (final (re, por) in _antesDeNumeros) {
    s = s.replaceAllMapped(re, (m) => '$por${m[1]}');
  }
  if (s.isEmpty) return s;
  s = _montoHablado(s);
  s = prepararFrase(s, sinonimos: false);
  s = _horasHabladas(_tipeo(s));
  for (final (re, por) in _dictado) {
    s = s.replaceAllMapped(
      re,
      (m) => por.replaceAllMapped(
        RegExp(r'\$(\d)'),
        (g) =>
            m.groupCount >= int.parse(g[1]!) ? (m[int.parse(g[1]!)] ?? '') : '',
      ),
    );
  }
  s = _fechasExactas(_horasHabladas(s), ahora);
  s = s.replaceFirst(_re('^(?:mis )?gastos(?: de)? hoy$_f[:,]?'), 'gasté hoy');
  s = s
      .replaceAll(RegExp(r'\s+'), ' ')
      .replaceAllMapped(RegExp(r'\s+([,.;])'), (m) => m[1]!)
      .trim();
  s = s.replaceFirst(_re('^ya (?=recuérdame$_f)'), '');
  s = aplicarCorrecciones(s);
  // "Franco 25 nada más": el "nada más" del final no dice nada.
  s = s.replaceFirst(_re('(?<=\\d(?: soles)?) (?:nada más|nada mas|nomás|nomas)[.]?\$'), '');
  return s.replaceAll(RegExp(r'\s+'), ' ').trim();
}
