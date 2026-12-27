/// Cuando cuenta algo largo no se adivina todo: se parte donde empieza cada
/// acción, se lee cada trozo solo y se saca lo seguro.
///
/// Puro.
library;

import '../../../core/comandos/fechas_es.dart' show normFecha;
import 'acomodar.dart';
import 'confianza.dart';
import 'cosa.dart';
import 'entender.dart' show compartidaEn, diaDicho, entender;
import 'plata_dicha.dart' show montosDichos;
import 'tiempo.dart';
import 'vocabulario.dart';

/// Lo que se sacó de un relato: lo seguro va marcado, lo dudoso sin marcar y
/// lo que no se entendió se señala con sus propias palabras.
class Relato {
  const Relato(this.cosas, this.fuera, this.sueltos);
  final List<Cosa> cosas;

  /// Las de [cosas] que empiezan sin marcar.
  final Set<int> fuera;
  final List<String> sueltos;
}

final _empiezan = [
  reGasto, reIngreso, reTransfer, reComida, reSueno, reEntreno, reAlarma, //
  reRecordar, reDeber, reAgendar, reAnotar,
];

/// Deudas, citas y pedidos que no están en [_empiezan].
final _otros = RegExp(
  r'^(?:debo\s+\d|'
  r'(?:tengo|hay|tenemos)\s+(?:(?:un|una|el|la|mi|otra?)\s+)?(?:cita|reunion|examen|parcial|clase|control|turno|vuelo|viaje|partido|concierto|fiesta|cumpleanos|matrimonio|boda|entrega|exposicion|sustentacion|entrevista|ensayo|misa|almuerzo|cena|pichanga|consulta|terapia|taller|charla|junta|asamblea|feria|show|parrillada|bautizo|capacitacion)|'
  r'dime\s|cuanto\s+(?:he|gaste|tengo|debo)|se\s+me\s+(?:ocurrio|fue|fueron))(?![a-z])',
);

/// Lo que uno hizo, en primera persona, con o sin "me", "le", "se los".
final _hice = RegExp(
  r'^(?:(?:me|le|les|lo|la|los|las|se|nos|te)\s+){0,2}(?:fui|fuimos|vi|vine|tomamos|salimos|comimos|gastamos|pusimos|acabo\s+de\s+[a-z]+[aei]r|llegue|llegamos|tuve|hice|hicimos|estuve|sali|entre|pase|llene|lleve|llame|saque|puse|deje|quede|quedamos|devolvi|di|pedi|recogi|tome|sente|subi|subimos|baje|regrese|volvi|acorde|acompane|encontre|encontramos|perdi|gane|empece|termine|avance|estudie|lei|camine|corri|nade|dormi|desperte|levante|acoste|comi|almorce|almorzamos|cene|desayune|gaste|pague|pagamos|compre|compramos|yapee|plinee|vendi|cobre|preste|debo|invite|cancele|abone|recargue|guarde|junte|ahorre|separe|encargue|prometi)(?![a-z])',
);

/// Lo que hizo otro o le pasa a algo: va con su sujeto, que está antes.
final _aMi = RegExp(
  r'^(?:(?:me|nos)\s+l[oa]s?\s+(?:dejaron|dejo|cobro|cobraron|vendio|vendieron)\s+(?:a|en|por)\s+\d|nos\s+(?:cobro|cobraron|costo|costaron|salio|salieron)|(?:fue|fueron|estaba|estaban)\s+(?:en\s+|a\s+)?\d[\d.]*\s+soles|me\s+(?:debe[n]?|quedo\s+debiendo|presto|prestaron|pago|pagaron|devolvio|devolvieron|yapeo|yapearon|plineo|deposito|depositaron|dio|dieron|fio|fiaron|tiene[n]?\s+que|cobro|cobraron|sacaron|saco|costo|costaron|salio(?!\s+con\s+que)|salieron|escribio|llamo|dijo|pidio|pide|ayudo|trajo|invito|regalo|cayo|llego|adelantaron|adelanto|abonaron|abono|reembolsaron|conto|encargo)|'
  r'(?:le\s+|se\s+)?(?:gasto|toca|gana|pago|compro|puso|pone|queria[n]?|dice|dijo|vino|necesita(?:ba)?|cuesta[n]?|costo|costaron|costaba|vence[n]?|cobra[n]?|invito|malogro|rompio)|'
  r'(?:es|era|son|seria)\s+(?:el|la|mi|hoy|manana|todos|todas|cada|a\s+las|\d))(?![a-z])',
);
final _infinitivo = RegExp(r'^(?!(?:azucar|mujer|lugar|hogar|celular|alquiler|taller|collar|dolar|bar|mar|ayer|chofer|paladar|calamar|familiar|pulgar|auxiliar|placer|poder)(?![a-z]))[a-z]{2,}[aei]r(?:l[eoa]s?|me|se)?(?![a-z])');

/// Lo que va a hacer, dicho en presente: "mañana llamo al gasfitero". Solo
/// cuenta tras un día o una "y"; suelto puede ser otra cosa.
final _hare = RegExp(
  r'^(?:(?:me|le|les|lo|la|los|las|se|nos|te)\s+){0,2}(?:llamo|llevo|entrego|recojo|compro|viajo|salgo|bajo|lavo|escribo|voy|vamos|mando|envio|reviso|termino|empiezo|visito|cocino|paso|saco|pago|devuelvo|presento|preparo|renuevo|reservo|confirmo|hago|veo|busco|corro|entreno|deposito|yapeo|imprimo|subo|dejo|traigo|firmo|rindo|expongo|juego|acompano|aviso|pregunto|averiguo|ordeno|riego|plancho|instalo|pinto|cobro|vendo|publico|inscribo|matriculo)(?![a-z])',
);

/// Otro gasto sin repetir el verbo: "la entrada 22 y la canchita 19", "20 en
/// taxi y 15 en almuerzo".
final _otroGasto = RegExp(
  r'^(?:(?:en\s+)?(?:(?:el|la|los|las|un|una|unos|unas)\s+)?(?!en\s|a\s|la\s|el\s|con\s|de\s|para\s|y\s)[a-z]{3,}(?:\s+(?:de\s+|del\s+|para\s+)?(?!a\s|en\s|por\s|y\s)[a-z]{3,}){0,2}\s+(?:a\s+|en\s+|por\s+)?\d[\d.]*(?:\s+soles)?(?=\s*$|\s*[,.]|\s+(?:y|pero|luego|despues|ademas|tambien|aparte)\s)'
  r'|\d[\d.]*\s+(?:soles\s+)?(?:en|del?|por|para)\s+(?:(?:el|la|los|las|un|una)\s+)?[a-z]{3,})',
);
final _unidad = RegExp(
  r'\d\s+(?:kilos?|gramos|litros|vasos?|personas|horas?|minutos|km|kilometros|veces|dias|semanas|meses|anos|paginas|repeticiones|series|de\s+(?:la\s+(?:manana|tarde|noche)|enero|febrero|marzo|abril|mayo|junio|julio|agosto|setiembre|septiembre|octubre|noviembre|diciembre))(?![a-z])',
);

/// Tras esto el verbo sigue la misma idea: "que me costó 30", "para comprar".
const _pegan = {
  'que', 'para', 'por', 'de', 'a', 'al', 'si', 'como', 'cuando', 'porque', //
  'sin', 'donde', 'quien', 'del', 'en', 'con', 'casi', 'ni', 'el', 'la', 'lo',
  'los', 'las', 'un', 'una', 'mi', 'su', 'nunca', 'no', 'me', 'le', 'se', 'cuanto',
  'les', 'nos', 'te', 'tengo', 'hay', 'quiero', 'voy', 'debo', 'necesito', 'puedo',
  'cual', 'he', 'ha', 'mucho',
};
const _unen = {
  'y', 'e', 'pero', 'entonces', 'luego', 'despues', 'ademas', 'tambien', 'ya', //
  'ah', 'ahora', 'bueno', 'asi', 'aparte', 'encima', 'solo', 'recien',
  'yo', 'ahi', 'todavia', 'ahorita',
};

/// Si va antes del día, el día es de lo anterior: "vence el 29", "para el lunes".
const _conDia = {
  'vence', 'vencen', 'es', 'era', 'son', 'para', 'hasta', 'desde', 'del', 'de', 'la', //
  'el', 'antes', 'que', 'seria', 'sera', 'fue', 'cae', 'queda', 'al', 'toda', 'a', 'por', 'este', 'esta', 'cada', 'todos',
};
final _llevaDia = RegExp(
  r'(?<![a-z])(?:vence[n]?|cumpleanos|cita|reunion|examen|parcial|entrega|clase|fiesta)(?:\s+(?!(?:y|e)\s)[a-z]+){0,4}\s*$',
);

bool _esQue(List<Match> ps, int k) =>
    ps[k][0] == 'que' && k > 0 && const {'asi', 'sea'}.contains(ps[k - 1][0]);

/// ¿Hay ya un día dicho para otra cosa a la izquierda de [dia]?
bool _otroDia(String n, TramoTiempo dia, Set<int> cortes, List<TramoTiempo> ts) {
  final desde = cortes.where((c) => c < dia.ini).reduce((a, b) => a > b ? a : b);
  final antes = ts.where((t) => t.dia && t.ini >= desde && t.fin < dia.ini).lastOrNull;
  if (antes == null) return false;
  return RegExp(r'[a-z]{4,}').hasMatch(n.substring(antes.fin, dia.ini));
}

final _motivo = RegExp(
  r'\s+(?:porque|ya\s+que|aunque|a\s+ver\s+si|que\s+ojala|asi\s+que\s+(?:ya\s+)?(?:nada|no)|asi\s+que\s+(?:los|las)|que\s+en\s+la\s+casa\s+ya\s+no|para\s+celebrar|viendo|que\s+ya\s+no|que\s+con\s+(?:el|la|este|esta)|no\s+me\s+puedo\s+olvidar|ya\s+quedo|pero\s+bueno|carisim[oa]|(?:que\s+|un\s+)robo|ya\s+era\s+hora|ya\s+(?:me\s+)?tocaba|imaginate|la\s+verdad|gracias\s+a\s+dios|ojala|caro\s+esta\s+vez|ya\s+no\s+debo\s+nada|estaba[n]?\s+(?:buen[a-z]*|ric[a-z]*|llen[a-z]*|car[a-z]*)|que\s+(?:no\s+quiero|ya\s+se|me\s+lo|se\s+me|esta\s+hech[oa]|me\s+reconcilio)|antes\s+(?:de\s+)?que|sin\s+falta|y\s+salieron|en\s+fin|que\s+dicen|menos\s+mal|pobrecit[oa]|que\s+cocina|estaban?\s+en\s+oferta|la\s+(?:senora|administradora|chica|vendedora|casera)\s+(?:ya\s+|no\s+)?(?:me|tenia)|esta[n]?\s+las\s+calles|con\s+tanta\s+gente|no\s+me\s+quiero|y\s+encima\s+habia|y\s+me\s+tuvo\s+que|y\s+no\s+tengo\s+regalo|nadie\s+recoge|que\s+nadie|y\s+casi\s+(?:me|no)|pobre|y\s+la\s+(?:senora|chica|vendedora|casera)\s+(?:me\s+regalo|no\s+tenia))(?![a-z])',
);

bool _enMotivo(String n, int i, Set<int> cortes) {
  final desde = cortes.where((c) => c < i).reduce((a, b) => a > b ? a : b);
  return _motivo.hasMatch(n.substring(desde, i));
}

/// "comprar zapatillas porque estas ya tienen hueco": lo que se guarda es
/// comprar zapatillas. Si el motivo trae plata o un día, no se corta.
String sinMotivo(String trozo) {
  final n = normFecha(trozo);
  final m = n.length == trozo.length ? _motivo.firstMatch(n) : null;
  if (m == null || n.substring(0, m.start).trim().split(' ').length < 2) return trozo;
  final cola = n.substring(m.start);
  return RegExp(r'\d').hasMatch(cola) || tiemposDe(cola).any((t) => t.dia)
      ? trozo
      : trozo.substring(0, m.start);
}

/// "cambié", "retiré", "escogí": un pasado suyo aunque no esté en la lista.
bool _yoHice(String palabra) {
  final w = palabra.toLowerCase();
  if (!RegExp(r'^[a-zñáéíóú]{3,}[éí]$').hasMatch(w)) return false;
  if (const {
    'café', 'así', 'aquí', 'ahí', 'allí', 'bebé', 'josé', 'rené', 'noé', 'sofí', //
    'maní', 'ají', 'rubí', 'colibrí', 'puré', 'paté', 'bufé', 'chalé', 'comité', 'andré', 'porqué',
    'perú', 'casí', 'también', 'filé', 'tupí', 'esquí', 'consomé', 'canapé', 'peluquí', 'salomé',
  }.contains(w)) {
    return false;
  }
  // "iré", "pagaré": eso todavía no pasó.
  return !RegExp(r'[aei]ré$').hasMatch(w) ||
      const {'retiré', 'tiré', 'miré', 'giré', 'estiré', 'admiré', 'compré', 'preparé', 'reparé', 'separé', 'comparé', 'esperé', 'operé', 'recuperé', 'paré'}
          .contains(w);
}

/// ¿[resto], ya sin tildes, empieza con algo que hizo o va a hacer?
bool empiezaAccion(String resto) =>
    _hice.hasMatch(resto) ||
    _hare.hasMatch(resto) ||
    _empiezan.any((re) => re.hasMatch(resto));

/// ¿Desde [i] viene otro gasto con su monto? Solo si lo de la izquierda ya es
/// un gasto con el suyo: "pan y leche 20" es una sola compra.
bool _esOtroGasto(String n, int i, Set<int> cortes, List<TramoTiempo> tiempos) {
  final m = _otroGasto.firstMatch(n.substring(i));
  if (m == null || _unidad.hasMatch(n.substring(i, (i + m.end + 14).clamp(0, n.length)))) {
    return false;
  }
  final d = i + m[0]!.indexOf(RegExp(r'\d'));
  if (tiempos.any((t) => d >= t.ini && d < t.fin)) return false;
  final desde = cortes.where((c) => c < i).reduce((a, b) => a > b ? a : b);
  final izq = n.substring(desde, i);
  if (montosDichos(izq).isNotEmpty &&
      (_gastoDicho.hasMatch(izq) || _otroGasto.hasMatch(izq))) {
    return true;
  }
  // "la entrada 22 y la canchita 19": dos seguidas con su artículo.
  final sigue = RegExp(r'^\s*,?\s*(?:y\s+)?').firstMatch(n.substring(i + m.end))!;
  final otra = n.substring(i + m.end + sigue.end);
  final art = RegExp(r'^(?:el|la|los|las|un|una)\s');
  return art.hasMatch(n.substring(i)) &&
      art.hasMatch(otra) &&
      _otroGasto.hasMatch(otra);
}

final _gastoDicho = RegExp(
  r'(?<![a-z])(?:gaste|pague|compre|gastamos|pagamos|compramos|costo|costaron|salio|cobro|cobraron|puse|cancele)(?![a-z])',
);

/// Dónde empieza cada acción.
List<String> partirRelato(String dicho, DateTime ahora) {
  final s = acomodar(dicho, ahora);
  final n = normFecha(s);
  if (n.length != s.length) return [s];
  final ps = [for (final m in RegExp(r'[^\s,.;]+').allMatches(n)) m];
  final tiempos = tiemposDe(n);
  bool enTiempo(int p) => tiempos.any((t) => p >= t.ini && p < t.fin);
  final cortes = <int>{0};
  for (var k = 1; k < ps.length; k++) {
    final i = ps[k].start;
    if (enTiempo(i) && tiempos.any((t) => i > t.ini && i < t.fin)) continue;
    final r = n.substring(i);
    final antes = ps[k - 1][0]!;
    final aMi = _aMi.hasMatch(r);
    final otro = _otros.hasMatch(r) || _hice.hasMatch(r) || _yoHice(s.substring(i, ps[k].end));
    final fuerte = _empiezan.any((re) => re.hasMatch(r)) && !r.startsWith('a ');
    // Lo que hay antes, saltando el día: "y el viernes llevar".
    final dia = tiempos
        .where((t) => t.dia && t.ini < i && n.substring(t.fin > i ? i : t.fin, i).trim().isEmpty)
        .firstOrNull;
    final previa = dia == null
        ? antes
        : RegExp(r'([a-z]+)\s+$').firstMatch(n.substring(0, dia.ini))?[1] ?? '';
    final sigue = const {'y', 'e', 'tambien', 'luego', 'despues'}.contains(previa);
    // "a firmar y legalizar la carta": un solo mandado.
    final inf = sigue && _infinitivo.hasMatch(r) && !(k > 1 && _infinitivo.hasMatch(ps[k - 2][0]!));
    final hare =
        (sigue || dia != null && !_pegan.contains(previa)) && _hare.hasMatch(r);
    // "el martes a las 11 hay entrega y el miércoles a las 9 examen": otro
    // día, otra cosa. "lunes y miércoles" es el mismo dato.
    final otroDia =
        dia != null &&
        dia.fin <= i &&
        sigue &&
        !const {'y', 'e', 'a', 'de', 'en', 'por', 'que', 'para', 'hasta', 'no'}.contains(ps[k][0]) &&
        _otroDia(n, dia, cortes, tiempos);
    final coma = RegExp(r',\s*$').hasMatch(n.substring(0, i));
    final gasto =
        (sigue && dia == null || coma || RegExp(r'^\d[\d.]*\s+(?:soles\s+)?(?:en|del?)\s').hasMatch(r)) &&
        !enTiempo(i) &&
        _esOtroGasto(n, i, cortes, tiempos);
    if (!fuerte && !aMi && !otro && !inf && !hare && !gasto && !otroDia) continue;
    // "porque la última vez lo manché": el motivo no es otra cosa.
    if (!coma && !_unen.contains(previa) && !fuerte && dia == null && _enMotivo(n, i, cortes)) continue;
    // "así que tengo que…" sí es otra idea; "me dijo que compré", no.
    if (!aMi && dia == null && _pegan.contains(antes) && !_esQue(ps, k - 1)) continue;
    var j = k;
    // "las pelotas ya las compré": lo que compró va delante.
    if (RegExp(r'^(?:l[ao]s?)\s+[a-z]').hasMatch(r) && otro) {
      final o = RegExp(
        r'(?<![a-z])(?:el|la|los|las)\s+[a-z]+(?:\s+(?:de|del|para)\s+(?:la\s+|el\s+)?[a-z]+)?\s*,?\s+(?:ya\s+)?$',
      ).firstMatch(n.substring(0, i));
      if (o != null) {
        final a = ps.indexWhere((x) => x.start == o.start);
        if (a > 0 && !_pegan.contains(ps[a - 1][0])) j = a;
      }
    }
    if (aMi && (!fuerte || !_unen.contains(antes))) {
      // El sujeto: hasta cuatro palabras hacia atrás.
      var tope = 4;
      while (j > 0 && tope-- > 0) {
        final w = ps[j - 1][0]!;
        if (_unen.contains(w) ||
            // "el almuerzo de hoy me salió 32": ese día es del almuerzo.
            enTiempo(ps[j - 1].start) && !(j > 1 && w == 'hoy' && ps[j - 2][0] == 'de') ||
            RegExp(r'^\d|^(?:que|soles|porque|no|cuando|si)$').hasMatch(w)) {
          break;
        }
        j--;
        if (const {'mi', 'el', 'la', 'los', 'las', 'don', 'dona', 'ella'}.contains(w)) break;
      }
      // "un taxi que me cobró 18": sigue siendo el taxi.
      final w = j == 0 ? '' : ps[j - 1][0]!;
      if (_pegan.contains(w) && !_esQue(ps, j - 1)) continue;
    }
    // "y ayer compré", "pero mañana tengo que": el día va con lo que sigue.
    var cruzo = false;
    while (j > 0) {
      final p = ps[j - 1];
      final t = tiempos.where((t) => p.start >= t.ini && p.start < t.fin).firstOrNull;
      if (t != null) {
        final ini = ps.indexWhere((x) => x.start >= t.ini);
        final w = ini <= 0 ? '' : ps[ini - 1][0]!;
        // "el sábado pruebo el sonido a las 3 y…", "el martes a las 8, después
        // pagué": eso es de lo anterior.
        if (cruzo || !t.dia && !_unen.contains(w)) break;
        // "dormí cinco horas y que hoy a las 8 tengo ensayo".
        final yQue = w == 'que' && ini > 1 && ps[ini - 2][0] == 'y';
        if (!yQue && _conDia.contains(w) || _llevaDia.hasMatch(n.substring(0, t.ini))) break;
        j = yQue ? ini - 1 : ini;
      } else if (_unen.contains(p[0]) || _esQue(ps, j - 1)) {
        cruzo = cruzo || const {'y', 'e', 'luego', 'despues', 'pero', 'entonces'}.contains(p[0]);
        j--;
      } else {
        break;
      }
    }
    cortes.add(ps[j].start);
  }
  final orden = cortes.toList()..sort();
  final trozos = [
    for (final (k, i) in orden.indexed)
      s.substring(i, k + 1 < orden.length ? orden[k + 1] : s.length)
          .replaceFirst(RegExp(r'^[\s,.;]+'), '')
          .replaceFirst(_entrada, '')
          .replaceFirst(_salida, ''),
  ].where((x) => x.isNotEmpty).toList();
  // "hoy en la bodega de la esquina | gasté 26": el lugar solo no dice nada; el
  // día sí, y va con lo que sigue.
  for (var k = trozos.length - 2; k >= 0; k--) {
    // "mañana después del trabajo | tengo que…": solo cuándo.
    final t = normFecha(trozos[k]);
    final u = tiemposDe(t).fold(0, (a, x) => a + x.fin - x.ini);
    if (u > 0 &&
        t.replaceAll(RegExp(r'despues\s+del?\s+(?:trabajo|almuerzo|colegio|gimnasio)|\s'), '').length <=
            u + 1) {
      trozos[k + 1] = '${trozos[k]} ${trozos[k + 1]}';
      trozos.removeAt(k);
      continue;
    }
    final m = _soloLugar.firstMatch(normFecha(trozos[k]));
    if (m == null || !_gastoDicho.hasMatch(normFecha(trozos[k + 1]))) continue;
    final dia = m[1] ?? '';
    trozos[k + 1] = tiemposDe(normFecha(trozos[k + 1])).any((t) => t.dia) || dia.isEmpty
        ? trozos[k + 1]
        : '$dia ${trozos[k + 1]}';
    trozos.removeAt(k);
  }
  return trozos;
}

final _soloLugar = RegExp(
  r'^(?:(hoy|ayer|anoche)\s+)?(?:sali\s+[a-z]+\s+y\s+)?en\s+(?:el|la|los|las|mi|un|una)\s+[a-z]+(?:\s+(?:del?|la|el|los|las|[a-z]{4,})){0,4}\s*$',
);

final _entrada = RegExp(
  r'^(?:(?:y|e|pero|entonces|luego|despu[eé]s|adem[aá]s|ah|bueno|as[ií] que|o sea que|aparte|encima|de paso|(?:de |de regreso )?(?:ah[ií]|all[aá]|aqu[ií])(?: mismo)?|que(?= (?:hoy|ma[nñ]ana|el) )|tambi[eé]n)[\s,]+)+',
  caseSensitive: false,
);
final _salida = RegExp(
  r'(?:[\s,.;]+|\s+(?:y|e|pero|entonces|as[ií] que|con eso|de paso|de regreso|de|(?:de )?(?:ah[ií]|all[aá])(?: mismo)?|ahorita|ah|aparte|tambi[eé]n|luego|despu[eé]s))+$',
  caseSensitive: false,
);

final _pasado = RegExp(
  r'(?<![a-z])(?:ayer|anoche|anteayer|el\s+(?:lunes|martes|miercoles|jueves|viernes|sabado|domingo)\s+pasado)(?![a-z])',
);

/// Ni corta ni larga: leída por partes solo si así queda todo claro y leída de
/// una vez no.
Relato? porPartesClaro(String original, List<Cosa> cosas, DateTime ahora) {
  if (!mejorPorPartes(original, cosas, ahora)) return null;
  final r = leerRelato(original, ahora);
  return r.fuera.isEmpty && r.sueltos.isEmpty && r.cosas.length >= cosas.length ? r : null;
}

Relato leerRelato(String original, DateTime ahora) {
  final dicho = acomodar(original, ahora);
  // Lo que se debe entre varios va entero, no partido por la "y".
  final k = compartidaEn(dicho, ahora);
  if (k != null) {
    final a = k.antes.isEmpty ? null : leerRelato(k.antes, ahora);
    final d = k.despues.isEmpty ? null : leerRelato(k.despues, ahora);
    final antes = [...?a?.cosas, ...k.cosas];
    return Relato(
      [...antes, ...?d?.cosas],
      {...?a?.fuera, for (final i in d?.fuera ?? const <int>{}) i + antes.length},
      [...?a?.sueltos, ...?d?.sueltos],
    );
  }
  final dentro = <Cosa>[], fuera = <int>{}, sueltos = <String>[];
  final hoy = DateTime.utc(ahora.year, ahora.month, ahora.day);
  DateTime? contando;
  final trozos = partirRelato(dicho, ahora);
  // Larga pero ordenada, todo cuadra leída de una vez: va marcado completo.
  final todo = [
    for (final c in entender(dicho, ahora))
      if (!const {TipoCosa.pregunta, TipoCosa.orden, TipoCosa.charla}.contains(c.tipo)) c,
  ];
  if (todo.length > 1 &&
      todo.length >= trozos.length &&
      todo.every((c) => (c.segura || c.inicio != null) && !_tragoOtra(c)) &&
      confianzaDe(dicho, todo, ahora).alta) {
    return Relato(todo, const {}, const []);
  }
  bool soloGasto(String x) {
    final n = normFecha(x);
    return (_otroGasto.firstMatch(n)?.end ?? -1) == n.trimRight().length;
  }

  for (final (t, entero) in trozos.indexed) {
    final trozo = sinMotivo(entero);
    final n = normFecha(trozo);
    final dijo = tiemposDe(n).any((t) => t.dia);
    if (dijo) {
      contando = null;
      // "ayer fui al mercado": nada que anotar, pero ya se sabe el día.
      final p = _pasado.firstMatch(n);
      if (p != null) {
        final d = diaDicho(trozo.substring(p.start, p.end), ahora);
        if (d != null && d.isBefore(hoy)) contando = d;
      }
    }
    // "y la canchita 19", detrás de un gasto: también lo gastó.
    final tras = dentro.isNotEmpty && dentro.last.tipo == TipoCosa.gasto;
    final elidido =
        soloGasto(trozo) &&
        (tras || t + 1 < trozos.length && soloGasto(trozos[t + 1]));
    final cs = _unSoloMandado(trozo, [
      for (final c in entender(elidido ? 'gasté $trozo' : trozo, ahora))
        if (!const {TipoCosa.pregunta, TipoCosa.orden, TipoCosa.charla}.contains(c.tipo)) c,
    ]);
    // Si el trozo entero no cuadra, algo quedó fuera: se ve tal cual.
    // Un trozo largo con una sola cosa casi siempre traía otra.
    // El día y la hora no cuentan: "a las 6 de la tarde" ya quedó en su sitio.
    final enTiempos = [
      for (final x in tiemposDe(n)) n.substring(x.ini, x.fin).trim().split(' ').length,
    ].fold(0, (a, b) => a + b);
    final largo = cs.length == 1 &&
        trozo.split(' ').length - enTiempos - cs.single.titulo.split(' ').length >
            (cs.single.tipo == TipoCosa.pago ? 10 : 7);
    final claras = cs.where((c) => c.segura || c.inicio != null).length;
    final cuadra = cs.isNotEmpty && !largo && confianzaDe(trozo, cs, ahora).sin(_yaMirado(cs)).duda < _topeTrozo;
    var falta = cs.isEmpty;
    for (var c in cs) {
      if (dijo && _pasado.hasMatch(n) && c.dia != null && c.dia!.isBefore(hoy)) contando = c.dia;
      // "ayer fui a la clínica y llevé flores de 38": también fue ayer.
      if (!dijo && contando != null && c.tipo.esPasado && (c.dia == null || c.dia == hoy)) {
        c = c.copyWith(inicio: contando);
      }
      // "y antes tengo que planchar la camisa": el mismo día que lo de antes.
      if (!dijo &&
          c.tipo == TipoCosa.tarea &&
          c.inicio == null &&
          dentro.isNotEmpty &&
          (dentro.last.dia?.isAfter(hoy) ?? false) &&
          RegExp(r'^antes\s+(?:tengo|hay|debo|voy)(?![a-z])').hasMatch(n)) {
        c = c.copyWith(inicio: dentro.last.dia, heredado: true);
      }
      // "vino el gasfitero y me cobró 90": en qué se fue está antes.
      if (c.tipo == TipoCosa.gasto && t > 0 && _sinQue.hasMatch(normFecha(c.titulo).trim())) {
        final q = _enQue(trozos[t - 1]);
        if (q != null) c = c.copyWith(titulo: q);
      }
      // "mi hermana tiene que pagar su tarjeta": es de ella, no suyo.
      final ajena = c.tipo == TipoCosa.tarea && _deOtro.hasMatch(n);
      // "recogí la ropa, que me costó 25": salió plata, no entró.
      if (c.tipo == TipoCosa.ingreso &&
          RegExp(r'(?<![a-z])me\s+(?:costo|costaron|salio|cobro|cobraron)(?![a-z])').hasMatch(n)) {
        c = c.copyWith(tipo: TipoCosa.gasto);
      }
      // "fuimos al cine": ya pasó, no es algo por hacer.
      if (c.tipo == TipoCosa.tarea && _hice.hasMatch(normFecha(c.titulo))) {
        falta = true;
        continue;
      }
      if (!c.segura && c.monto == null && c.inicio == null) {
        falta = true;
        continue;
      }
      // Cada cosa, contra lo suyo: lo de al lado no es una duda de esta.
      final duda = confianzaDe(claras < 2 ? trozo : c.texto, [c], ahora).sin(_yaMirado([c])).duda;
      if (duda >= 1.6) {
        falta = true;
        continue;
      }
      // Dos montos o demasiadas palabras: esta se tragó a la que sigue. Se
      // ofrece sin marcar y se señala el trozo.
      final tragada = _tragoOtra(c);
      if (tragada) falta = true;
      if (duda >= Confianza.tope || !cuadra || tragada || ajena) fuera.add(dentro.length);
      dentro.add(c);
    }
    if ((!cuadra || falta) && traeAlgo(trozo, ahora)) sueltos.add(trozo.trim());
  }
  // La frase entera leída de una vez: lo que ahí sale y en los trozos no, se
  // ofrece sin marcar.
  for (final c in todo) {
    if (!c.segura ||
        dentro.any((x) => _misma(x, c)) ||
        confianzaDe(c.texto, [c], ahora).duda >= Confianza.tope) {
      continue;
    }
    fuera.add(dentro.length);
    dentro.add(c);
  }
  return Relato(dentro, fuera, sueltos);
}

/// "ir a la notaría a firmar y legalizar la carta": un mandado, no dos.
List<Cosa> _unSoloMandado(String trozo, List<Cosa> cs) {
  if (cs.length != 2 || cs.any((c) => c.tipo != TipoCosa.tarea)) return cs;
  final a = cs[0], b = cs[1], n = normFecha(trozo);
  final ta = normFecha(a.titulo), tb = normFecha(b.titulo);
  if (!_dosVerbos.hasMatch(n) ||
      !n.contains('$ta y $tb') ||
      a.dia != null && b.dia != null && a.dia != b.dia) {
    return cs;
  }
  final con = a.inicio != null ? a : b;
  return [
    con.copyWith(
      texto: trozo,
      titulo: '${a.titulo} y ${b.titulo[0].toLowerCase()}${b.titulo.substring(1)}',
    ),
  ];
}

final _dosVerbos = RegExp(r'(?<![a-z])[a-z]{2,}[aei]r\s+y\s+[a-z]{2,}[aei]r(?![a-z])');

final _deOtro = RegExp(
  r'^(?:pero\s+)?mi\s+[a-z]+\s+(?:[a-z]+\s+)?(?:tiene|debe|va|quiere)\s+(?:que\s+|a\s+)?[a-z]+[aei]r(?![a-z])',
);

/// Un título de puro monto: "me cobró 90 soles", "44 soles por todo".
final _sinQue = RegExp(
  r'^(?:(?:me|nos)\s+(?:cobro|cobraron|salio|costo)\s+|le\s+di\s+|fueron\s+)?\d[\d.]*(?:\s+soles)?(?:\s+(?:por\s+todo|en\s+total|todo))?$',
);

/// "fui a la lavandería con…" → "Lavandería"; "vino el gasfitero" → "Gasfitero".
String? _enQue(String trozo) {
  final n = normFecha(trozo);
  if (n.length != trozo.length || RegExp(r'\d').hasMatch(n) && montosDichos(n).isNotEmpty) return null;
  final m = RegExp(
    r'(?<![a-z])(?:fui|fuimos|pase|lleve\s+[a-z ]+?|vino|vinieron|llame)\s+(?:a\s+|al\s+|por\s+)?(?:(?:el|la|los|las|un|una)\s+)?((?!a\s|al\s|mi\s|ver\s)[a-z]{4,}(?:\s+del?\s+(?:la\s+)?[a-z]{3,})?)',
  ).firstMatch(n);
  if (m == null) return null;
  final a = n.indexOf(m[1]!, m.start);
  final q = trozo.substring(a, a + m[1]!.length);
  return '${q[0].toUpperCase()}${q.substring(1)}';
}

/// En un trozo ya separado, un título largo no es duda por sí solo: si se
/// tragó otra cosa lo dice [_tragoOtra].
Set<String> _yaMirado(List<Cosa> cs) =>
    cs.any(_tragoOtra) ? const {} : const {'largo'};

/// ¿Esta cosa se quedó también con la que sigue?
bool _tragoOtra(Cosa c) {
  final n = normFecha(c.texto);
  final montos = montosDichos(n).length, palabras = c.texto.split(' ').length -
      tiemposDe(n).fold(0, (a, t) => a + n.substring(t.ini, t.fin).trim().split(' ').length);
  final cita = c.conHora && (c.tipo == TipoCosa.evento || c.tipo == TipoCosa.tarea);
  return palabras > (c.tipo.esPlata ? 16 : cita ? 24 : 18) ||
      montos > 1 ||
      // "una cuerda en 18 y salté 20 minutos", "me salió 198, me los tienen
      // que devolver": ahí hay algo más que un gasto.
      c.tipo.esPlata &&
          RegExp(
            r'(?<!por\s)(?<!\d)\d+\s+(?:minutos|horas|km|kilometros|vueltas)(?![a-z])|(?<![a-z])(?:tienen?\s+que\s+(?:devolver|pagar|dar)|me\s+deben?)(?![a-z])',
          ).hasMatch(n) ||
      // Una cita o una tarea con plata dentro: ahí había un gasto.
      (c.tipo == TipoCosa.evento || c.tipo == TipoCosa.tarea) &&
          (montos > 0 || _precioDicho.hasMatch(n)) ||
      _variosTiempos(n);
}

final _precioDicho = RegExp(r'(?<![a-z])(?:esta|estaba|costaba|cuesta|vale|valia)n?\s+(?:a\s+|en\s+)?\d{2,}(?!\s*(?:de|minutos|horas))');

/// Dos días o dos horas en una sola cosa: una de las dos es de otra.
bool _variosTiempos(String n) {
  // "hace una semana", "el plan del otro año": no es cuándo.
  final ts = [
    for (final t in tiemposDe(n))
      if (!RegExp(r'^(?:hace|desde)\s|otro\s+ano').hasMatch(n.substring(t.ini, t.fin)) &&
          !RegExp(r'hace\s*$').hasMatch(n.substring(0, t.ini)))
        t,
  ];
  return ts.where((t) => t.dia).length > 1 || ts.where((t) => t.hora).length > 1;
}

bool _misma(Cosa a, Cosa b) {
  if (a.monto != null && a.monto == b.monto) return true;
  Set<String> w(Cosa c) => {
    for (final m in RegExp('[a-z]{4,}').allMatches(normFecha(c.titulo))) m[0]!,
  };
  final x = w(a), y = w(b);
  if (x.isEmpty || y.isEmpty) return a.tipo == b.tipo;
  return x.intersection(y).length * 2 >= (x.length < y.length ? x : y).length;
}

/// Entre [Confianza.tope] y esto se ofrece sin marcar, pero se entiende.
const _topeTrozo = 1.0;

/// Lo que trae algo pero no se entiende: tal cual, para verlo después.
Cosa cosaPorRevisar(String dicho) => Cosa(
  tipo: TipoCosa.apunte,
  texto: dicho.trim(),
  titulo: 'Por revisar: ${dicho.trim()}',
);
