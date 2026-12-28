/// Cómo se dicen las horas y los verbos de dormir, despertar y alarmas al
/// dictar: "alarma 6 15", "me paré 5 y 50", "caí a la una". Los deja como los
/// lee el motor. Puro.
library;

import '../../../core/comandos/fechas_es.dart' show normFecha;
import '../nlu/normalizar.dart' show numerosEnPalabras;
import 'dicho.dart' show montoTrasVerbo, verbosDePrecio;

RegExp _re(String s) => RegExp(s, caseSensitive: false, unicode: true);
const _i = r'(?<![\p{L}\d])';
const _f = r'(?![\p{L}\d])';

final _contexto = RegExp(
  r'\b(?:alarmas?|despertador|desp[ie]+rt[a-z]*|levant[a-z]*|acost[a-z]*|dorm[a-z]*|durm[a-z]*|insomnio|me\s+(?:eche|quede|pare)|jate[a-z]*|abri\s+(?:el|los)\s+ojos?|suene)\b',
);
final _otroVerbo = RegExp(
  r'\b(?:desperte|levante|acoste|dormi|me\s+eche|me\s+pare|abri\s+(?:el|los)\s+ojos?|jate[a-z]*)\b',
);

const _verbo =
    '(?:me despert[eé]|despert[eé]|me levant[eé]|me acost[eé]|me dorm[ií]|dorm[ií]|me ech[eé]|desp[ie]+rtame|lev[aá]ntame|(?:la |una |mi )?alarma|suene|(?:me )?despiertes)';

const _horas = {
  'una': 1, 'dos': 2, 'tres': 3, 'cuatro': 4, 'cinco': 5, 'seis': 6, //
  'siete': 7, 'ocho': 8, 'nueve': 9, 'diez': 10, 'once': 11, 'doce': 12,
};

String horasDeSueno(String texto, {bool siempre = false}) {
  if (!siempre && !_contexto.hasMatch(normFecha(texto))) return texto;
  // "seis cuarenta" es 6:40; sumado daba 46 y la hora se perdía.
  final suelto = montoTrasVerbo(texto, verbosDePrecio).replaceAllMapped(
    _re('$_i(?<!(?:gast\\p{L}+|pagu\\p{L}+|cost\\p{L}+|cobr\\p{L}+|son|soles|por|en) )(${_horas.keys.join('|')}) (?=(?:diez|quince|veinte|veinticinco|treinta|cuarenta|cincuenta)$_f)'),
    (m) => '${_horas[m[1]!.toLowerCase()]} ',
  );
  var s = numerosEnPalabras(suelto).replaceAllMapped(
    _re('$_i(de|desde|a) una(?= (?:y |a |hasta |de la )|\$)'),
    (m) => '${m[1]} 1',
  );
  void cambia(String re, String Function(Match) por) =>
      s = s.replaceAllMapped(_re(re), por);

  // "necesito que suene a las 4": una alarma.
  cambia('$_i(?:necesito|quiero|quisiera|haz) que (?:me )?suene$_f', (_) => 'alarma');
  cambia('${_i}me hab[ií]a (acostado|dormido)$_f', (m) => m[1]!.startsWith('a') ? 'me acosté' : 'me dormí');
  cambia('${_i}reci[eé]n (?=me (?:par|levant|despert|acost|dorm))', (_) => '');
  // "6 15", "5 y 50", "10 40": hora y minutos sin dos puntos.
  cambia(
    '(?<![\\d:.,/])(?<!(?:gast\\p{L}+|pagu\\p{L}+|cost\\p{L}+|cobr\\p{L}+|son|soles|por) )(\\d{1,2})(?: y | con | )([0-5]\\d)$_f(?![:.,]\\d| ?(?:soles|sol|lucas|minutos?|min|horas?|d[oó]lares|ml|cuotas)$_f)',
    (m) => int.parse(m[1]!) > 23 ? m[0]! : '${m[1]}:${m[2]}',
  );
  // "me quedé jato", "me quedé seco": se durmió.
  cambia(
    '${_i}me qued[eé] (?:jato|sec[oa]|privad[oa]|dormid[oa]|jateando)(?=\\s+(?:a |tipo |como |\\d))',
    (_) => 'me dormí',
  );
  if (_otroVerbo.hasMatch(normFecha(s))) {
    cambia(
      '${_i}ca[ií](?: (?:rendid[oa]|muert[oa]|sec[oa]))?(?= (?:tipo |como |reci[eé]n )?a? ?las? \\d)',
      (_) => 'me dormí',
    );
    cambia(
      '$_i(?:reci[eé]n )?abr[ií] (?:el ojo|los ojos)(?=.{0,20}\\d)',
      (_) => 'me desperté',
    );
    cambia(
      '${_i}me (?:levant[oó]|despert[oó]) (?:mi |el |la |los |las )?(?:\\p{L}+ ){1,3}?(?=(?:tipo |como )?a las? \\d)',
      (_) => 'me desperté ',
    );
    cambia('${_i}me par[eé](?= (?:tipo |como |reci[eé]n )?(?:a las? )?\\d)', (_) => 'me levanté');
  }
  // "me desperté 7 y media", "tipo 10:40": le falta el "a las".
  cambia(
    '$_i($_verbo(?: (?:hoy|anoche|ayer|ma[ñn]ana|reci[eé]n|temprano|para ma[ñn]ana|(?:para )?(?:el |este )?(?:lunes|martes|mi[eé]rcoles|jueves|viernes|s[aá]bado|domingo)))?)(?: (?:tipo|como|a eso de|casi|para))? (?=\\d{1,2}(?::\\d\\d)?$_f(?! ?(?:horas?|h$_f|minutos?|min$_f|d[ií]as|de (?!la )|veces|alarmas)))',
    (m) => '${m[1]} a las ',
  );
  cambia('$_i(?:tipo|como|a eso de) (?=a? ?las? \\d)', (_) => '');
  cambia('$_i(?:tipo) (?=\\d{1,2}(?::\\d\\d)?$_f)', (_) => 'a las ');
  final despierta = RegExp(r'\b(?:alarma|alarmas|despertador|desp[ie]+rtame|levantame|jateame)\b');
  if (despierta.hasMatch(normFecha(s))) {
    const h = r'(?:a )?las? \d{1,2}(?::\d\d)?(?: de la (?:ma[ñn]ana|tarde|noche|madrugada))?';
    // "dos alarmas para mañana, una a las 6 y otra a las 6:10".
    cambia(
      '^(.*?)$_i(?:\\d|dos|tres|un par de) alarmas?((?: para)?(?: ma[ñn]ana| hoy| (?:el )?\\p{L}+)?),? (?:una )?($h)((?:,? (?:y |e )?(?:la )?otra $h)+)',
      (m) => [
        '${m[1]}alarma${m[2]} ${m[3]}',
        for (final x in _re(h).allMatches(m[4]!)) 'alarma${m[2]} ${x[0]}',
      ].join(', '),
    );
    // "…que tengo que viajar", "…voy a cerrar los ojos": por qué, no otra tarea.
    cambia(
      '(?<=\\d(?: de la \\p{L}+)?|cuarto|media|minutos?|horas?|ma[ñn]ana),? (?:(?:por)?que (?:tengo|hay|me toca|voy|salgo|viajo)$_f|voy a (?:cerrar los ojos|echarme|dormir|descansar|jatear|tirarme)$_f)[^\\d,]*?(?=\$|,| (?:y|e|pero|luego|despu[eé]s|adem[aá]s|tambi[eé]n) )',
      (_) => '',
    );
  }
  // "la noche del martes me acosté a las 3": qué noche fue.
  cambia(
    '^(?:en )?la noche del (lunes|martes|mi[eé]rcoles|jueves|viernes|s[aá]bado|domingo),? (me (?:acost[eé]|dorm[ií]|ech[eé]))',
    (m) => '${m[2]} el ${m[1]}',
  );
  return s;
}
