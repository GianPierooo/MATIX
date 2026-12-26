/// Parte lo dicho en cosas por SIGNIFICADO, no solo por comas: mira si en ese
/// punto empieza algo que se entiende solo (un gasto, una cita, un pendiente)
/// y si lo de atrás ya estaba completo. El dictado casi nunca trae comas.
///
/// Puro. No pierde nada: los trozos juntos son la frase entera menos los
/// conectores ("y", "luego", "ah").
library;

import '../../../core/comandos/fechas_es.dart' show normFecha;
import 'tiempo.dart';
import '../nlu/tema_pregunta.dart' show esPreguntaSuelta;
import '../../finanzas/domain/deudas.dart' show hablaDeDeuda;
import 'vocabulario.dart';

/// Lo que une dos cosas y no es parte de ninguna.
final _conector = RegExp(
  r'^(?:[\s,;.]+|(?:y|e|ah|ay|uy|luego|despues|tambien|ademas|asi\s+que|entonces|pero|mejor(?=\s+(?:ponme|pon|recuerdame|anota|agenda))|antes(?!\s+(?:del?|que)\b)|primero|finalmente|por\s+ultimo|aparte|de\s+ahi|encima)(?![a-z]))+',
);
final _conectorFin = RegExp(
  r'(?:(?:^|[\s,;.])(?:y|e|ah|ay|uy|luego|despues|tambien|ademas|asi\s+que|entonces|pero|y\s+mejor|(?<!dias?\s)antes|primero|finalmente|por\s+ultimo|aparte|de\s+ahi|encima)|[,;.])[\s,;.]*$',
);
final _secuencia = RegExp(r'(?:^|\s)(?:luego|despues|por\s+ultimo)[\s,]*$');

/// Palabras que dejan la frase abierta: tras ellas no empieza otra cosa.
final _abierta = RegExp(
  r'(?:^|\s)(?:a|al|de|del|en|para|por|con|sin|que|q|lo|la|el|los|las|un|una|mi|mis|su|tu|si|no|ni|o|como|donde|cuando|cuanto|quien|se|me|le|'
  r'quiere|quieren|pide|prefiere|tengo|hay|voy|vamos|debo|debe|quiero|quisiera|necesito|falta|toca|puedo|puede|puedes|poder|hasta|desde|entre|sobre|hacia|segun|muy|mas|este|esta|ese|esa|todos|todas|cada|durante|maximo|minimo|toco|antes\s+del?)$',
);

/// Que solo deja abierta la frase si lo que sigue es un infinitivo.
final _soloPedido = RegExp(
  r'^(?:(?:recuerdame|avisame|anotame|anota|apuntame|apunta|agendame|agenda|ponme|pon|agregame|agrega|despiertame|levantame|registra|urgente|importante|'
  r'que|de|para|tengo|hay|debo|necesito|quiero|voy|a|me|falta|toca|y|luego|despues|oye|matix|bueno|ya|hoy|como|pendiente|tarea|una|un|la|el|alarma|cosas|dos|tres|varias|yo|ahora|solo|tambien|\d+)\s*)*$',
);

bool _letra(String c) => RegExp(r'[a-z0-9]').hasMatch(c);

class Trozo {
  const Trozo(this.texto, {this.conector = ''});
  final String texto;

  /// Lo que lo unía al anterior ("y", "luego").
  final String conector;
}

final _alInicioHoy = RegExp(
  r'^(?:ya|hoy|ayer|anoche|ahora|solo|tambien|yo)\s+',
);
final _apunteLibre = RegExp(
  r'^(?:(?:(?:anota(?:me)?|apunta(?:me)?|guarda(?:me)?)\s+(?:una?\s+)?)?(?:apunte|idea|nota)(?![a-z])|(?:anota|apunta)(?:me)?\s*:)',
);
const _tarea =
    r'(?:\s+(?:(?:la|una|mi|otra)\s+)?(?:nueva\s+)?(?:tarea|cita|clase|evento|recordatorio|pendiente))?(?:\s+(?:de|que|llamada))?';
final _pedidoSinQue = RegExp(
  '^(?:(?:por\\s+favor|porfa|oye|matix)\\s+)*(?:(?:crea|crear|agrega|agregar|anade|nueva|completa|completar|termina|marca|desmarca|tacha|borra|borrar|elimina|quita|cancela|mueve|mover|pasa|pasar|cambia|cambiar|posterga|pospon|aplaza|reprograma|reabre|restaura|recupera|adelanta|atrasa)(?:me|la|lo)?$_tarea|(?:saca|recupera|quita)(?:\\s+de\\s+(?:la\\s+papelera|(?:mi|la)\\s+lista))?(?:\\s+la\\s+tarea)?)\$',
);
final _ordenDelante = RegExp(
  r'^(?:completa|marca|desmarca|tacha|borra|elimina|quita|cancela|mueve|posterga|pospon|aplaza|reprograma|reabre|restaura|recupera|adelanta|atrasa|(?:pasa|cambia|termina)\s+la\s+(?:tarea|cita|reunion|clase)|saca\s+de\s+la\s+papelera|(?:saca|quita|borra)\s+de\s+(?:mi|la)\s+lista)\s',
);
final _alarma = RegExp(
  r'^(?:pasado\s+)?(?:manana\s+)?(?:despiertame|levantame|(?:(?:pon|ponme|activa|activame|programa|programame|prende|crea)\s+)?(?:(?:la|una|el|mi)\s+)?(?:alarma|despertador)\b)',
);

/// ¿Aquí empieza algo que ya pasó o un pedido claro?
bool _anclaFuerte(String d) {
  var n = d;
  final h = _alInicioHoy.firstMatch(n);
  if (h != null) n = n.substring(h.end);
  if (_empiezaDeuda.hasMatch(n)) return true;
  // "comprar pan y Luis me pagó": sin monto, pero es otra cosa.
  if (RegExp(
    r'^(?:(?:mi|el|la|don|dona)\s+)?(?!y\s|que\s|si\s|no\s|cuando\s|ya\s)[a-z]+\s+(?:ya\s+)?me\s+(?:pago|yapeo|plineo|deposito|devolvio)(?:\s+(?:hoy|ayer|la\s+plata))?$',
  ).hasMatch(n)) {
    return true;
  }
  if (reGasto.hasMatch(n) ||
      reIngreso.hasMatch(n) ||
      reTransfer.hasMatch(n) ||
      reComida.hasMatch(n) ||
      rePeso.hasMatch(n) ||
      reSueno.hasMatch(n) ||
      cocino(n) ||
      reEntreno.hasMatch(n)) {
    return true;
  }
  if (reAlarma.hasMatch(n) || reAgendar.hasMatch(n)) return true;
  if (RegExp(
    r'^(?:recuerdame|avisame|apunta(?:me)?|anota(?:me)?|registra|agregame|agrega|ponme|borra|elimina|tacha|marca|mueve|posterga|dime|pon\s+[a-z]+[aei]r|anade(?:me)?|saca\s+(?:lo|la)|idea\s+para|apunte|quiero\s+saber|no\s+he\s+(?:tomado|comido|desayunado|almorzado|cenado|entrenado|gastado)|no\s+(?:desayune|almorce|cene|puedo|tome|dormi|entrene)|alarma|desembolse|separe|reserve|olvide)(?![a-z])',
  ).hasMatch(n)) {
    return true;
  }
  return RegExp(
    r'^(?:falta|faltan)\s|^(?:me|le|les|nos)\s+(?:deben?|debo|debemos)\s+(?:todavia\s+|aun\s+)?\d|^toca\s+[a-z]+[aei]r\s|^(?:tengo|tenemos|hay)\s+(?:que|q)\s|^(?:tengo|tenemos)\s+[a-z]|^debo\s+[a-z]+[aei]r|^necesito\s|^hay\s+que\s|'
    r'^me\s+(?:falta|faltan|quedan?|toca)\s|^(?:quede\s+con|quedamos|nos\s+(?:juntamos|vemos|reunimos)|viajo|empiezo)\s|^voy\s+a\s',
  ).hasMatch(n);
}

/// "mi hermano me prestó 100", "debo 40 a Andrés", "a Ana le presté 50".
final _empiezaDeuda = RegExp(
  r'^(?:(?:a\s+)?(?:(?:mis?|el|la|los|las|don|dona)\s+)?(?!y\s|que\s|luego\s|despues\s|para\s|tambien\s|ya\s)[a-z]+\s+)?'
  r'(?:ya\s+)?(?:(?:me|le|les)\s+)?(?:presto|prestaron|preste|fio|fiaron|fie|devolvi|debo|deben?|(?:quede|quedo|estoy)\s+debiendo|pedi\s+prestado|(?<=me\s)(?:pago|pagaron|devolvio|devolvieron|abono))\s+(?:(?:como|todavia|aun)\s+)*(?:(?:s/\s*)?\d|todo(?![a-z]))',
);

bool _hayContenido(String n) {
  var r = n;
  for (final t in tiemposDe(n).reversed) {
    r = r.replaceRange(t.ini, t.fin, ' ');
  }
  r = r
      .replaceAll(RegExp(r'[^a-z0-9 ]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  return !_soloPedido.hasMatch(r);
}

final _gasto = RegExp(
  r'(?:^|\s)(?:gaste|pague|compre|costo|cobre|gane|vendi|pagaron|yapearon|yapeo|yapee)\s',
);

/// "crear un curso y venderlo", "recoger el terno y lo plancho": el segundo
/// verbo habla de lo mismo, así que es una sola cosa. Tiene que concordar
/// ("pagar la luz y llamarlo a Luis" son dos) y no traer otro día.
bool _hablaDeLoMismo(String izq, String der) {
  final r = _hastaConector(der);
  final m = RegExp(
    r'^(?:(?:despues|luego|de\s+ahi|poder|ir\s+a|a|para)\s+)*[a-z]*[aei]r(?:me|te|se|nos)?(lo|la|los|las)(?![a-z])|^(?:(?:se|me|te)\s+)?(lo|la|los|las)\s+(?!que\b|de\b|del\b)[a-z]+(?:o|oy|amos|emos|imos)(?![a-z])',
  ).firstMatch(r);
  if (m == null) return false;
  final cola = r.substring(m.end).trim();
  // "llamarla a Rosa": dice quién es, y no es lo de antes. "Llevarla a la
  // oficina" y "dársela a mi hermana" sí siguen hablando de lo mismo.
  if (RegExp(
        r'^(?:llamar|ver|visitar|buscar|saludar|felicitar|esperar|acompanar|invitar)l[oa]s?\s+a\s',
      ).hasMatch(r) ||
      reGasto.hasMatch(cola)) {
    return false;
  }
  final antes = izq
      .replaceFirst(_soloPedidoIni, '')
      .replaceAll(RegExp(r'[^a-z ]'), ' ')
      .split(RegExp(r'\s+'))
      .where((x) => x.isNotEmpty)
      .toList();
  if (antes.length < 2 || !RegExp(r'[aei]r(?:me|le|les|se)?$').hasMatch(antes.first)) {
    return false;
  }
  if (tiemposDe(r).any((t) => t.dia) && tiemposDe(izq).any((t) => t.dia)) {
    return false;
  }
  final pron = m[1] ?? m[2]!;
  final fem = pron.startsWith('la');
  for (var k = 1; k < antes.length; k++) {
    final x = antes[k];
    if (x.length < 3 || _noNombre.hasMatch(x)) continue;
    final art = antes[k - 1];
    final f = RegExp(r'^(?:la|las|una|unas|esa|esta|esas|estas)$').hasMatch(art)
        ? true
        : RegExp(r'^(?:el|los|un|unos|ese|este|esos|estos|al|del)$').hasMatch(art)
        ? false
        : RegExp(r'(?:as?|ion|iones|dad|dades|ud)$').hasMatch(x) &&
              !RegExp(r'(?:ema|oma)s?$').hasMatch(x)
        ? true
        : RegExp(r'os?$').hasMatch(x)
        ? false
        : null;
    if (f == null || f == fem) return true;
  }
  return false;
}

final _soloPedidoIni = RegExp(
  r'^(?:(?:hoy|manana|luego|recuerdame|anota(?:me)?|apunta(?:me)?|agrega(?:me)?|que|tengo|hay|debo|necesito|quiero|quisiera|voy|vamos|a|me\s+(?:falta|toca)|toca|ya|tambien|y|el\s+(?:lunes|martes|miercoles|jueves|viernes|sabado|domingo)|pendiente|tarea|:)\s+)+',
);
final _noNombre = RegExp(
  r'^(?:el|la|los|las|un|una|unos|unas|mi|mis|su|sus|con|para|por|del|que|muy|mas|hoy|manana|lunes|martes|miercoles|jueves|viernes|sabado|domingo|tarde|noche)$',
);

/// ¿Se corta en [p]? [n] es la frase normalizada; el trozo actual va desde
/// [ini]. [tiempo] es el tramo de tiempo que empieza en [p], si hay.
bool _corta(String n, int ini, int p, TramoTiempo? tiempo) {
  var izq = n.substring(ini, p);
  final der = n.substring(p);
  if (_conector.hasMatch(der)) return false;
  final con = _conectorFin.firstMatch(izq);
  final secuencia = _secuencia.hasMatch(izq);
  if (con != null) izq = izq.substring(0, con.start);
  izq = izq.trim();
  final limpio = izq.replaceFirst(_conector, '').trim();
  if (limpio.isEmpty) return false;
  final hayCon = con != null;
  // "antes que me la corten": hasta cuándo, no otra cosa.
  if (hayCon &&
      RegExp(r'(?:^|\s)antes$').hasMatch(con.group(0)!.trim()) &&
      RegExp(r'^(?:de\s+)?que\s').hasMatch(der)) {
    return false;
  }
  if (!hayCon &&
      RegExp(r'\bantes\s+(?:de\s+)?que(?:\s+[a-z]+){0,4}$').hasMatch(limpio) &&
      !reGasto.hasMatch(der) &&
      !RegExp(r'^(?:recuerdame|anota|apunta|agenda|tengo\s+que|hay\s+que)').hasMatch(der)) {
    return false;
  }
  if (hayCon && !_alarma.hasMatch(limpio) && _hablaDeLoMismo(limpio, der)) {
    return false;
  }
  // "tomar lonche con mis tías": un plan, no lo que comió.
  if (!hayCon &&
      RegExp(
        r'(?:^|\s)(?:tomar|ir\s+a|hacer|tener|preparar|organizar|invitar\s+(?:a\s+)?|para\s+el|ese|un|el)$',
      ).hasMatch(limpio) &&
      RegExp(
        r'^(?:desayuno|almuerzo|lonche|cena|brunch|cafe|cafecito)\s+(?:con|en|donde)\s+(?:mi|mis|el|la|los|las|un|unos)\s',
      ).hasMatch(der)) {
    return false;
  }
  // "renovar mi licencia, se me vence": el motivo.
  if (hayCon &&
      !RegExp(r'\by\s*$').hasMatch(con.group(0)!) &&
      reInfFuerte.hasMatch(limpio.replaceFirst(_soloPedidoIni, '')) &&
      RegExp(
        r'^(?:(?:ya|que|pues|es\s+que|porque)\s+)*(?:(?:se|me)\s+)?(?:me|le|nos|la|lo)\s+(?:vence|vencen|vencio|acaba|acabo|acabaron|malogro|rompio|perdio|quemo|cierran|cortan|cobran|urge|piden|pidieron|toca\s+ya)(?![a-z])',
      ).hasMatch(der)) {
    return false;
  }
  // "..., así que para marzo": solo dice cuándo.
  if (hayCon &&
      RegExp(r'asi\s+que\s*$').hasMatch(con.group(0)!) &&
      RegExp(
        r'^(?:para|antes\s+de|a\s+mas\s+tardar|hasta|maximo|tiene\s+que\s+ser|debe\s+ser|seria)\s',
      ).hasMatch(der) &&
      !reInfFuerte.hasMatch(_sinTiempoInicial(der))) {
    return false;
  }
  // "completa | comprar pan", "crea tarea | llamar": el pedido sin su qué.
  if (_pedidoSinQue.hasMatch(limpio)) return false;
  // "mueve la tarea pagar la luz para el lunes": el título es de la orden.
  if (!hayCon &&
      _ordenDelante.hasMatch(limpio) &&
      !_ordenDelante.hasMatch(der)) {
    return RegExp(
          r'^(?:recuerdame|avisame|gaste|pague|agendame)\s',
        ).hasMatch(der) &&
        _hayContenido(limpio.replaceFirst(_ordenDelante, ''));
  }
  // "Hugo | me debe 70": quién no es una cosa aparte.
  if (!hayCon && _empiezaDeuda.hasMatch(der)) {
    final junto = '$limpio $der'.replaceFirst(
      RegExp(r'^recuerdame\s+(?:que\s+)?'),
      '',
    );
    if (RegExp(
          r'^(?:(?:hoy|ayer|anoche|anteayer|ya|yo|tambien|oye|que|(?:anota|apunta|recuerda)(?:me)?(?:\s+que)?)\s*)*(?:a\s+)?(?:(?:mis?|el|la|los|las|don|dona)\s+)?(?:[a-z]+(?:\s+de\s+(?:la\s+)?[a-z]+)?)?$',
        ).hasMatch(limpio) &&
        hablaDeDeuda(_hastaConector(junto))) {
      return false;
    }
  }
  final apunte = _apunteLibre.hasMatch(limpio);
  // "hola", "gracias": lo que sigue ya es otra cosa.
  if (RegExp(
    r'^(?:hola|gracias(?:\s+oe)?|buen[oa]s?\s+(?:dias|tardes|noches))$',
  ).hasMatch(limpio)) {
    return !RegExp(
      r'^(?:buen|matix|por\b|(?:causa|bro|hermano|amigo|broder|pata)\b)',
    ).hasMatch(der);
  }
  // "cuántas horas dormí anoche" es una sola pregunta.
  if (!hayCon && (rePregunta.hasMatch(limpio) || esPreguntaSuelta(limpio))) {
    return false;
  }
  // "el chicle me costó 1", "lo de la impresora comprarle tinta".
  if (!hayCon &&
      (RegExp(r'^(?:me\s+cost|costo|costaron|me\s+salio)').hasMatch(der) &&
              RegExp(r'^(?:el|la|los|las|mi|un|una)\s').hasMatch(limpio) ||
          RegExp(r'^(?:recuerdame\s+)?lo\s+de(?:l)?\s').hasMatch(limpio) &&
              !_anclaFuerte(der))) {
    return false;
  }
  final alarmaLista =
      _alarma.hasMatch(limpio) && tiemposDe(limpio).any((t) => t.hora);
  // "mi tío | me regaló 50", "en la bodega | vendí 340", "a media mañana |
  // comí": quién, dónde o cuándo no es una cosa aparte.
  if (!hayCon) {
    final sujeto = RegExp(
      r'^(?:(?:el|la|los|las|mi|mis|un|una|don|dona|senor|senora)\s+)?[a-z]+(?:\s+[a-z]+)?(?:\s+de(?:l|\s+la|\s+el|\s+mi)?\s+[a-z]+)?$',
    ).hasMatch(limpio);
    if (sujeto &&
        RegExp(
          r'^(?:me|nos|le|les|ya\s+me)\s+[a-z]+(?:o|aron|ieron)(?:\s|$)',
        ).hasMatch(der) &&
        !_anclaFuerte(limpio))
      return false;
    // "imprimir la tesis | salió 34": es lo que costó hacerlo.
    if ((reInfFuerte.hasMatch(limpio) || reInfDebil.hasMatch(limpio)) &&
        !RegExp(r'\d').hasMatch(limpio) &&
        _costoDe.hasMatch(der)) {
      return false;
    }
    if (sujeto &&
        RegExp(
          r'^(?:(?:me|nos)\s+)?(?:costo|costaron|salio|salieron|cobro|vino|estuvo)\s+(?:a\s+)?\d',
        ).hasMatch(der))
      return false;
    if (limpio.endsWith('balanza')) return false;
    if (RegExp(
          r'^(?:(?:hoy|ayer|anoche|recien|apenas|casi)\s*)*(?:(?:en|por|con|para|a|de)\s+[a-z0-9 ]+|recien|apenas|casi)?$',
        ).hasMatch(limpio) &&
        !_numericas(limpio, tiemposDe(limpio)) &&
        !_anclaFuerte(_sinTiempoInicial(limpio)) &&
        !RegExp(r'[aei]r(?:me|lo|la|le|se)?\b').hasMatch(limpio)) {
      return false;
    }
    if (RegExp(
          r'^(?:le|les)?\s*(?:prometi|pedi|ofreci|encargue)\s',
        ).hasMatch(limpio) &&
        !reGasto.hasMatch(der))
      return false;
  }
  // "cada quincena | pagar la junta": cuándo, no una cosa aparte.
  if (!hayCon && RegExp(r'^cada\s+[a-z0-9]+(?:\s+[a-z]+)?$').hasMatch(limpio)) {
    return false;
  }
  if (RegExp(r'^(?:subi|baje|fui|vine|sali)$').hasMatch(limpio)) return false;
  final completa =
      alarmaLista ||
      rePregunta.hasMatch(limpio) && hayCon ||
      _hayContenido(limpio) && (hayCon || !_abierta.hasMatch(limpio));
  if (!completa) return false;

  // Lo que viene tras "y que ..." / "que tengo vuelo".
  final q = RegExp(r'^que\s+').firstMatch(der);
  if (q != null) {
    final resto = der.substring(q.end);
    if (hayCon) return true;
    return (_alarma.hasMatch(limpio) || reAlarma.hasMatch(limpio)) &&
        RegExp(r'^(?:tengo|hay|viajo|salgo)\s').hasMatch(resto);
  }

  if (tiempo != null && tiempo.ini == p) {
    final resto = n.substring(tiempo.fin).replaceFirst(RegExp(r'^[\s,]+'), '');
    final tRest =
        resto.isEmpty ||
        _conector.hasMatch(resto) ||
        RegExp(
          r'^(?:con|en|de|del|para|por|al?|si|que|donde)\s',
        ).hasMatch(resto);
    final previos = tiemposDe(limpio);
    // "el 8 de enero a las 4": solo es otra cosa si detrás hay contenido.
    if (tRest) return false;
    if (apunte &&
        !_anclaFuerte(resto) &&
        !(hayCon && tiempo.dia && reInfFuerte.hasMatch(resto)))
      return false;
    if (hayCon) return true;
    final fuerte = _anclaFuerte(resto);
    final pasado =
        _gasto.hasMatch(' $limpio ') ||
        _anclaFuerte(limpio) &&
            !RegExp(
              r'^(?:tengo|hay|debo|necesito|recuerdame|voy|me\s+(?:falta|toca|queda)|toca|falta|quede|quedamos|nos\s|viajo|empiezo|agenda|anota|apunta|pon)',
            ).hasMatch(limpio);
    if (tiempo.pasado) return fuerte && previos.any((t) => t.dia);
    final yaTiene = tiempo.dia
        ? previos.any((t) => t.dia)
        : previos.any((t) => t.hora);
    if (yaTiene) {
      return fuerte ||
          reInfDebil.hasMatch(resto) ||
          reSustEvento.hasMatch(resto) ||
          tiempo.dia;
    }
    return pasado &&
        tiempo.dia &&
        (fuerte ||
            reInfFuerte.hasMatch(resto) ||
            reSustEvento.hasMatch(resto)) &&
        !RegExp(
          r'^(?:hoy)$',
        ).hasMatch(n.substring(tiempo.ini, tiempo.fin).trim());
  }

  // "…40 en el grifo cuánto llevo gastado hoy": la pregunta va aparte.
  if (!hayCon &&
      !apunte &&
      RegExp(
        r'^(?:cuanto\s+(?:llevo|he|tengo|gaste|me\s+queda|puedo)|que\s+(?:tengo|me\s+toca|me\s+falta)|a\s+que\s+hora)\s',
      ).hasMatch('$der ') &&
      (_anclaFuerte(_sinTiempoInicial(limpio)) ||
          reInfFuerte.hasMatch(limpio)) &&
      !RegExp(
        r'\b(?:preguntar(?:le|les)?|ver|averiguar|saber|revisar|calcular|decir(?:le|les)?|dime|sumar|contar)\b|(?:^|\s)(?:de|en|a|por|con|para|que|y|lo)$',
      ).hasMatch(limpio)) {
    return true;
  }

  if (_anclaFuerte(der)) {
    if (apunte &&
        !hayCon &&
        !RegExp(r'^(?:recuerdame|tengo\s+que|hay\s+que)').hasMatch(der)) {
      return false;
    }
    if (hayCon) return true;
    // "la ropa que compre", "lo que tengo": relativo, no otra cosa.
    return !RegExp(
      r'(?:^|\s)(?:que|lo|como|cuando|donde|si|cuanto|no|ya)$',
    ).hasMatch(limpio);
  }

  final inf =
      !reSustEvento.hasMatch(der) &&
      (reInfFuerte.hasMatch(der) || hayCon && reInfDebil.hasMatch(der));
  if (inf) {
    if (apunte) return false;
    // "gaste 20 en comer": infinitivo tras preposición ya quedó fuera.
    // "ir al medico y comprar": sí. "me ayudas a", "sirve para" no llegan.
    if (!hayCon &&
        RegExp(
          r'(?:^|\s)(?:pude|hizo|hice|dejo|deja|manda|mando|hacer|dejar|saber)$',
        ).hasMatch(limpio))
      return false;
    return true;
  }

  // "me salió 45 a Huancayo salgo el 23 a las 10".
  final ida = RegExp(r'^(?:salgo|regreso|vuelvo|viajo)\s+').firstMatch(der);
  if (ida != null) {
    final t = tiempoAl(der, ida.end);
    if (t != null &&
        t.dia &&
        (tiemposDe(limpio).any((x) => x.dia) ||
            reGasto.hasMatch(limpio) ||
            RegExp(r'\bme\s+(?:salio|costo)\s').hasMatch(limpio)))
      return true;
  }
  if (!hayCon &&
      _esDeAntes(limpio) &&
      RegExp(r'\d').hasMatch(limpio) &&
      reSustEvento.hasMatch(der) &&
      suyosFuturos(_hastaConector(der))) {
    return true;
  }
  if (!hayCon) {
    // "mis lentes salgo a las 6" no; "reunion ... es la practica" no.
    return false;
  }
  if (apunte) return false;

  final conY = RegExp(r'\by\s*$').hasMatch(con.group(0)!);
  // "compré huevos, leche y pan 22 soles": un solo precio por todo.
  if (RegExp(
        r'^(?:(?:hoy|ayer|anoche|ya)\s+)*(?:compre|compramos)\s+[a-zñ, ]+$',
      ).hasMatch(limpio) &&
      RegExp(
        r'^(?!(?:un\s+|el\s+)?(?:taxi|uber|didi|pasajes?|almuerzo|menu|cena|recarga|corte|cine|entradas?)\s)[a-zñ, ]+?(?:\s+(?:a|por|en))?\s+\d+(?:[.,]\d+)?(?:\s+soles)?$',
      ).hasMatch(der) &&
      !_anclaFuerte(der)) {
    return false;
  }
  // "… y se rompió el foco", "… y me llamó Ana": otra oración. Va aparte
  // aunque no se entienda, nunca dentro del título o la nota de otra cosa.
  if (conY &&
      RegExp(
        r'^(?:(?:se|me|le|les|nos)\s+)(?!hizo|dormi|levante|acoste|desperte|costo|salio|cobraron|dejaron|quede|quedo|fue|fui|dio|toco)[a-z]+(?:o|aron|eron|e|i)\s',
      ).hasMatch('$der ')) {
    return true;
  }
  // "gasté 20 en taxi y Ana quiere 40": los 40 no son otro gasto.
  if (conY &&
      RegExp(
        r'^(?:(?:el|la|mi|don|dona)\s+)?(?!que\s|se\s|lo\s|quien\s|no\s)[a-z]+\s+(?:me\s+|nos\s+)?(?:quiere|necesita|pide|pidio|dice|dijo|trae|lleva|manda|mando|cumple|vende|ofrece|pregunto)\s',
      ).hasMatch('$der ')) {
    return true;
  }
  // "dentista mañana 5pm y Ana quiere 40": el plan ya estaba completo.
  final ultimo = tiemposDe(limpio).lastOrNull;
  if (conY &&
      ultimo != null &&
      !ultimo.pasado &&
      ultimo.fin >= limpio.trimRight().length &&
      limpio.substring(0, ultimo.ini).trim().isNotEmpty &&
      tiempoAl(der) == null &&
      RegExp(r'^(?!(?:media|cuarto|pico|\d|con|sin|para|por|en|de|del|a|al|hasta|desde|tambien|termina|termino|acaba|dura|salgo|regreso|vuelvo|es|son|sera|que|si|no|luego|despues)\b)[a-z]+\s+[a-z0-9]')
          .hasMatch(der)) {
    return true;
  }
  // "pagué la luz y mi hermano 100": los 100 no son del recibo. "La luz y el
  // agua 120" sí es un solo pago.
  if (conY &&
      RegExp('^(?:(?:hoy|ayer|ya)\\s+)*(?:pague|pagamos|cancele)\\s+$_recibo\$').hasMatch(limpio.trim()) &&
      RegExp(r'\d').hasMatch(_hastaConector(der)) &&
      !RegExp('^$_recibo(?![a-z])').hasMatch(der)) {
    return true;
  }

  // Con conector basta algo más débil.
  if (esImperativo(der) && _pideAlgo(limpio)) return true;
  // "me fui en bici y de regreso taxi 13 soles": algo con su precio.
  if (RegExp(
        r'^(?!con\s|de\s+\d)[a-z ]+\s\d+(?:[.,]\d+)?\s+soles$',
      ).hasMatch(_hastaConector(der)) &&
      !RegExp(r'\bsoles\b').hasMatch(limpio) &&
      !_conPrecio(limpio)) {
    return true;
  }
  if (RegExp(r'^(?:pendientes?|la\s+balanza)\s').hasMatch(der)) return true;
  // "salí a montar bicicleta y voy por el segundo vaso de agua".
  if (reAgua.hasMatch(_hastaConector(der)) &&
      !reAgua.hasMatch(limpio) &&
      !reComida.hasMatch(limpio) &&
      !reGasto.hasMatch(limpio) &&
      !reInfDebil.hasMatch(limpio)) {
    return true;
  }
  if (RegExp(
        r'^(?:el|ella|ellos|ellas)\s+(?:regresa|viene|llega|vuelve|pasa|sale)n?\s',
      ).hasMatch(der) &&
      tiemposDe(_hastaConector(der)).isNotEmpty) {
    return true;
  }
  if (RegExp(
    r'^(?:salgo|regreso|vuelvo|termino|termina|dura|acaba)\s',
  ).hasMatch(der))
    return false;
  if (rePregunta.hasMatch(der) && rePregunta.hasMatch(limpio)) return true;
  if (RegExp(
        r'^(?:cuanto|cuando|a\s+que\s+hora|que\s+(?:tengo|hago|hay)|como\s+va)\b',
      ).hasMatch(der) &&
      !RegExp(
        r'\b(?:preguntar(?:le|les)?|ver|averiguar|saber)\b',
      ).hasMatch(limpio)) {
    return true;
  }
  final hastaOtro = _hastaConector(der);
  if (RegExp(
    r'^(?:el|la|los|las|mi|un|una)\s+[a-z ]{2,30}?\s+(?:me\s+)?(?:costo|costaron|salio|salieron|cobro|vino)\s+(?:a\s+)?\d',
  ).hasMatch(der))
    return true;
  if (reComida.hasMatch(limpio) &&
      RegExp(r'^\d+(?:[.,]\d+)?\s+soles\b').hasMatch(der))
    return true;
  if (RegExp(
    r'^(?:(?:me|le|nos)\s+)?(?:faltan?|quiero|quisiera|toca)\s+[a-z]',
  ).hasMatch(der))
    return true;
  if (con.group(0)!.contains(',') &&
      RegExp(
        r'^(?:comida|desayuno|almuerzo|cena|lonche|gasto|ingreso|agua|peso)\s*:?\s+(?:un|una|dos|\d|[a-z]+\s+(?:con|y)\s)',
      ).hasMatch(der))
    return true;
  // Cada lado con su propia hora o su propio día: son dos cosas.
  final suyos = tiemposDe(hastaOtro), otros = tiemposDe(limpio);
  if (!RegExp(
        r'^(?:entro|empieza|empiezo|trabajo)\s|\s(?:entro|empieza)\s',
      ).hasMatch(limpio) &&
      !RegExp(
        r'^(?:salgo|regreso|vuelvo|termino|termina|acaba)\s',
      ).hasMatch(der) &&
      (_numericas(hastaOtro, suyos) && _numericas(limpio, otros) ||
          suyos.any((t) => t.dia) && otros.any((t) => t.dia))) {
    return true;
  }
  if (reSustEvento.hasMatch(der) &&
      // "gasté 20 en almuerzo y cena" es un gasto; "..., reunión el viernes
      // 4pm" ya no.
      (!_esDeAntes(limpio) || suyosFuturos(hastaOtro)) &&
      (tiemposDe(hastaOtro).isNotEmpty || tiemposDe(limpio).isNotEmpty) &&
      (tiemposDe(hastaOtro).any((t) => t.hora) ||
          reSustEvento.hasMatch(_sinTiempoInicial(limpio)))) {
    return true;
  }
  // "el intercambio es el martes a las 6".
  if (RegExp(
        r'^(?:el|la|los|las|mi)\s+(?:[a-z]+\s+){1,4}(?:es|son|sera)\s',
      ).hasMatch(der) &&
      tiemposDe(hastaOtro).isNotEmpty) {
    return true;
  }
  if (secuencia &&
      RegExp(r'^(?:el|la|los|las|mi|mis)\s+[a-z]').hasMatch(der) &&
      reInfFuerte.hasMatch(limpio)) {
    return true;
  }
  if (rePlanPresente.hasMatch(der) && tiemposDe(hastaOtro).isNotEmpty)
    return true;
  if (reTareaPresente.hasMatch(der)) return true;
  if (reIngreso.hasMatch(der)) return true;
  return reOrdenAlFinal.matchAsPrefix(der) == null && reOrden.hasMatch(der);
}

const _recibo =
    r'(?:(?:el|la|los|mi)\s+)?(?:recibo\s+(?:de\s+(?:la\s+|el\s+)?|del\s+))?(?:luz|agua|internet|cable|celular|telefono|gas|alquiler|renta|netflix|spotify|gimnasio|gym|pension|mantenimiento|seguro)';

final _costoDe = RegExp(
  r'^(?:me\s+|nos\s+)?(?:costo|costaron|salio|salieron)\s+(?:a\s+|en\s+)?\d',
);

/// El trozo ya es un pedido: "pídele la factura", "tengo que lavar".
bool _pideAlgo(String n) =>
    esImperativo(n) ||
    reInfFuerte.hasMatch(n) ||
    reDeber.hasMatch(n) ||
    reRecordar.hasMatch(n);

/// Ya trae un precio sin "soles", tras un verbo de plata ("gasté 20 en…").
bool _conPrecio(String n) =>
    (reGasto.hasMatch(n) || reIngreso.hasMatch(n)) &&
    RegExp(r'\d').hasMatch(n);

bool suyosFuturos(String n) => tiemposDe(n).any(
  (t) =>
      !t.pasado &&
      (t.dia && n.substring(t.ini, t.fin).trim() != 'hoy' || t.hora),
);

bool _numericas(String n, List<TramoTiempo> ts) => ts.any(
  (t) => t.hora && RegExp(r'\d|mediodia').hasMatch(n.substring(t.ini, t.fin)),
);

String _sinTiempoInicial(String n) {
  final t = tiempoAl(n);
  return (t == null ? n : n.substring(t.fin)).trim().replaceFirst(reTengo, '');
}

bool _esDeAntes(String izq) => RegExp(
  r'^(?:hoy\s+|ayer\s+)?(?:gaste|pague|compre|cobre|gane|comi|cene|almorce|desayune)',
).hasMatch(izq);

String _hastaConector(String n) {
  final m = RegExp(r'\s(?:y|luego|despues)\s|[,;]').firstMatch(n);
  return m == null ? n : n.substring(0, m.start);
}

/// Parte [texto] (ya pasado por `prepararDicho`) en trozos.
List<Trozo> separarTrozos(String texto) {
  final n = normFecha(texto);
  if (n.length != texto.length) return [Trozo(texto)];
  final tiempos = {for (final t in tiemposDe(n)) t.ini: t};
  final cortes = <int>[0];
  var i = 1;
  if (tiempos[0] != null) i = tiempos[0]!.fin;
  while (i < n.length) {
    final inicioPalabra =
        _letra(n[i]) && !_letra(n[i - 1]) && n[i - 1] != '.' && n[i - 1] != ':';
    if (!inicioPalabra) {
      i++;
      continue;
    }
    var t = tiempos[i];
    // "el viernes reunión a las 6 el sábado limpiar": las 6 son del viernes.
    if (t != null &&
        t.partes.length > 1 &&
        t.partes.first.hora &&
        !t.partes[1].hora) {
      final previos = tiemposDe(n.substring(cortes.last, i));
      if (previos.any((x) => x.dia) && !previos.any((x) => x.hora)) {
        final p = t.partes.first;
        tiempos[t.partes[1].ini] = TramoTiempo(
          t.partes[1].ini,
          t.fin,
          dia: true,
          hora: t.partes.skip(1).any((x) => x.hora),
          pasado: t.pasado,
          partes: t.partes.sublist(1),
        );
        t = TramoTiempo(
          p.ini,
          p.fin,
          dia: false,
          hora: true,
          pasado: false,
          partes: [p],
        );
      }
    }
    if (_corta(n, cortes.last, i, t)) cortes.add(i);
    i = t != null ? t.fin : i + 1;
  }
  final out = <Trozo>[];
  for (var k = 0; k < cortes.length; k++) {
    final a = cortes[k], b = k + 1 < cortes.length ? cortes[k + 1] : n.length;
    var ini = a, fin = b;
    final c = _conector.firstMatch(n.substring(ini, fin));
    if (c != null) ini += c.end;
    final f = _conectorFin.firstMatch(n.substring(ini, fin));
    var con = k == 0
        ? ''
        : _conectorFin.firstMatch(n.substring(0, a))?.group(0) ?? '';
    if (f != null) fin = ini + f.start;
    var s = texto.substring(ini, fin).trim();
    // "pagué la luz y un taxi 15".
    if (k > 0 &&
        RegExp(r'^una?\s+[a-z ]+\s\d+(?:[.,]\d+)?(?:\s+soles)?$').hasMatch(normFecha(s)) &&
        reSustGasto.hasMatch(normFecha(s).replaceFirst(RegExp(r'^una?\s+'), ''))) {
      s = 'gasté $s';
    }
    if (s.isNotEmpty) out.add(Trozo(s, conector: con.trim()));
  }
  return [for (final t in out) ..._montos(_verboDelante(t))];
}

/// "en la feria dejé 38 en verduras" → "dejé 38 en verduras en la feria".
Trozo _verboDelante(Trozo t) {
  final n = normFecha(t.texto);
  final m = RegExp(
    r'^((?:hoy|ayer|anoche)\s+)?((?:en|por|con)\s+(?:(?:el|la|los|las|mi|mis|un|una)\s+)?[a-z]+(?:\s+[a-z]+)?)\s+(?=(?:le\s+|me\s+)?[a-z]+\s+(?:como\s+)?\d)',
  ).firstMatch(n);
  if (m == null) return t;
  final resto = n.substring(m.end);
  if (!reGasto.hasMatch(resto) && !reIngreso.hasMatch(resto)) return t;
  final antes = m[1]?.length ?? 0;
  // "en el grifo dejé 90 y en la llantería 15": el lugar va con su monto.
  final montos = RegExp(
    r'(?<![\d.,:])\d+(?:[.,]\d+)?(?:\s+soles)?',
  ).allMatches(resto).toList();
  if (montos.length > 1) {
    final p = m.end + montos.first.end;
    return Trozo(
      '${t.texto.substring(0, antes)}${t.texto.substring(m.end, p)} ${t.texto.substring(antes, antes + m[2]!.length)}${t.texto.substring(p)}',
      conector: t.conector,
    );
  }
  return Trozo(
    '${t.texto.substring(0, antes)}${t.texto.substring(m.end)} ${t.texto.substring(antes, antes + m[2]!.length)}',
    conector: t.conector,
  );
}

// ── Varios montos en un mismo gasto ────────────────────────────────────────

final _cabezaPlata = RegExp(
  r'^(?:(?:hoy|ayer|ya|yo|anteayer|el\s+(?:lunes|martes|miercoles|jueves|viernes|sabado|domingo)|tambien)\s+)*(?:(?:me|le|les|nos)\s+)?(?:gaste|gastamos|pague|pagamos|compre|yapee|plinee|cobre|gane|vendi|pagaron|pago|yapearon|yapeo|depositaron|deposito|dieron|dio|transfirieron|desembolse|solte|puse|eche|inverti|deje|vendimos|recibi|fueron|gasto\s+de|ingreso\s+de)\s+(?:como\s+|hoy\s+|ayer\s+)?',
);

final _monto = RegExp(
  r'(?<![a-z0-9.,:/])(?:s/\.?\s*)?\d+(?:[.,]\d{1,3})*(?![\d])(?:\s*(?:sol(?:es)?|dolares))?'
  r'(?:(?<=soles)(?=\s+[a-z]+\s+\d)|(?=\s*(?:$|,|y\s|mas\s+(?:de|en|por)\s|otro\s|otra\s|en\s|de\s+(?!la\s+(?:manana|tarde|noche)|enero|febrero|marzo|abril|mayo|junio|julio|agosto|se|octubre|noviembre|diciembre)|del\s|por\s|para\s|al?\s|con\s|el\s|la\s|los\s|las\s|hoy|ayer|\d|[a-z]+\s+(?:por|a|en)\s+\d)))',
);

/// Varios precios sin un verbo claro delante: "cine 44 soles y canchita 19",
/// "20 soles de recarga y 8 de un café", "la consulta 100 soles, las medicinas
/// 46". Se corta entre un precio y lo siguiente que trae el suyo.
List<Trozo> _sinVerbo(Trozo t, String n) {
  if (RegExp(
        r'^(?:recuerdame|tengo|hay|debo|que|cuanto|comi|hice|corri|agendame|idea)\b',
      ).hasMatch(n) ||
      reInfFuerte.hasMatch(n) ||
      reEntreno.hasMatch(n) ||
      reAgua.hasMatch(n) ||
      reOrden.hasMatch(n)) {
    return [t];
  }
  final tiempos = tiemposDe(n);
  if (tiempos.any((x) => !x.pasado && n.substring(x.ini, x.fin) != 'hoy'))
    return [t];
  final ms = [
    for (final m in RegExp(
      r'(?<![a-z0-9.,:/])\d+(?:[.,]\d{1,2})?(?!\d|\s*(?:kilos?|kg|minutos?|horas?|km|kilometros?|galones?|litros?|vasos?|ml|cajas?|carreras?|trabajos?|dias?|semanas?|x)\b)(?:\s+soles)?',
    ).allMatches(n))
      if (!tiempos.any((x) => m.start >= x.ini && m.start < x.fin)) m,
  ];
  // "entradas al estadio 60 y la chela 12": cada cosa con su precio al final.
  final enLista =
      reSustGasto.hasMatch(n) &&
      RegExp(
        r'^(?:(?:y\s+|,\s*)?(?:(?:el|la|los|las|un|una)\s+)?[a-z][a-z ]*?\s\d+(?:[.,]\d+)?(?:\s+soles)?(?:\s+|,\s*|$)){2,}$',
      ).hasMatch(n);
  if (ms.length < 2 ||
      !n.contains('soles') &&
          !enLista &&
          !RegExp(r'\ba\s+\d').hasMatch(n))
    return [t];
  final entro = RegExp(
    r'\b(?:vendi|cobre|gane|yapearon|pagaron|dieron|recibi|depositaron)\b',
  ).hasMatch(n.substring(0, ms.first.start));
  final cabeza = entro ? 'me pagaron' : 'gasté';
  final cortes = <int>[];
  for (var k = 0; k + 1 < ms.length; k++) {
    final medio = n.substring(ms[k].end, ms[k + 1].start);
    // "8 de un café" → el nombre va después; "canchita 19" → va antes.
    final despues =
        RegExp(
          r'^\s*(?:mas\s+)?(?:en|de|por|del)\s',
        ).hasMatch(n.substring(ms[k + 1].end)) &&
        RegExp(r'(?:,|\sy)\s*$').hasMatch(medio);
    if (despues) {
      cortes.add(ms[k + 1].start);
      continue;
    }
    final y = RegExp(r'\s+y\s+|\s*,\s*').allMatches(medio).lastOrNull;
    if (y != null) {
      cortes.add(ms[k].end + y.end);
    } else if (RegExp(r'^\s+(?:el|la|los|las|mi)\s').hasMatch(medio)) {
      // "100 soles la consulta 46 las medicinas".
      cortes.add(ms[k].end + medio.length);
    } else if ((ms.every((m) => m[0]!.endsWith('soles')) ||
            RegExp(
              r'^\s+(?!(?:de|en|por|para|con|a|al|y|mas|menos)\s)[a-z][a-z ]*$',
            ).hasMatch(medio)) &&
        n.substring(0, ms.first.start).trim().isNotEmpty &&
        n.substring(ms.last.end).trim().isEmpty) {
      // "taxi 11 soles pan 3 soles", "pasaje 3 soles menú 12 y café 5".
      cortes.add(ms[k].end);
    } else {
      return [t];
    }
  }
  final out = <Trozo>[];
  var ini = 0;
  for (final c in [...cortes, n.length]) {
    final s = t.texto
        .substring(ini, c)
        .replaceAll(RegExp(r'^(?:[\s,]|y\s)+|(?:[\s,]|\sy)+$'), '');
    out.add(
      ini == 0
          ? Trozo(s, conector: t.conector)
          : Trozo('$cabeza $s', conector: 'y'),
    );
    ini = c;
  }
  return out;
}

List<Trozo> _montos(Trozo t) {
  final n = normFecha(t.texto);
  // "gastos de hoy 12 pasajes 9 desayuno y 2 chicles".
  if (n.startsWith('gaste hoy ')) {
    final xs = RegExp(
      r'(?<![\d.,:])\d+(?:[.,]\d+)?(?:\s+soles)?\s+(?:en\s+|de\s+)?[a-z]+',
    ).allMatches(n).toList();
    if (xs.length > 1 && xs.first.start == 10) {
      return [
        for (var i = 0; i < xs.length; i++)
          Trozo(
            'gasté hoy ${t.texto.substring(xs[i].start, i + 1 < xs.length ? xs[i + 1].start : n.length).replaceAll(RegExp(r'(?:[\s,]|\sy)+$'), '')}',
            conector: 'y',
          ),
      ];
    }
  }
  final cab = _cabezaPlata.firstMatch(n);
  if (cab == null) return _sinVerbo(t, n);
  final tiempos = tiemposDe(n);
  final ms = [
    for (final m in _monto.allMatches(n, cab.end))
      if (!tiempos.any((x) => m.start >= x.ini && m.start < x.fin) &&
          !RegExp(
            r'(?:^|\s)(?:las?|numero|capitulo|talla|maximo|dia)\s*$',
          ).hasMatch(n.substring(0, m.start)))
        m,
  ];
  // "vendí 2 tortas en 70": el 2 es cuántas, no plata.
  if (ms.length > 1 &&
      RegExp(r'(?:compre|vendi|vendimos)\s*$').hasMatch(n.substring(0, cab.end)) &&
      RegExp(
        r'^\s*\d{1,2}\s+(?!soles)[a-z]+s\s+(?:por|a|en)\s+\d',
      ).hasMatch(n.substring(cab.end))) {
    ms.removeAt(0);
  }
  if (ms.length < 2) return [t];
  // La cabeza sin el tiempo ni "le": "le pagué 70 al pintor y 130 en pintura".
  var cabeza = t.texto.substring(0, cab.end).trim();
  cabeza = cabeza
      .replaceFirst(RegExp(r'\s+(?:hoy|ayer)$', caseSensitive: false), '')
      .replaceFirst(
        RegExp(
          r'^(?:(?:hoy|ayer|ya|yo|tambien|también)\s+)*(?:(?:le|les)\s+)?',
          caseSensitive: false,
        ),
        '',
      )
      .replaceFirst(RegExp(r'\s+como$'), '');
  // "ayer gasté 60 en gasolina y 7 en el peaje": los dos fueron ayer.
  final deCabeza = RegExp(
    r'\b(?:ayer|anteayer)\b',
  ).firstMatch(n.substring(0, cab.end))?[0];
  final montoPrimero = n.substring(cab.end, ms.first.start).trim().isEmpty;
  final cortes = <int>[];
  if (montoPrimero) {
    for (final m in ms.skip(1)) {
      final previo = n.substring(0, m.start);
      // Dos números pegados sin nada en medio: no se entiende, no se parte.
      if (RegExp(r'\d\s*$').hasMatch(previo)) return [t];
      // "y hoy 14 en el lavado": el día va con lo que sigue.
      final dia = RegExp(
        r'(?:\sy|,)\s+((?:hoy|ayer|anteayer|otros?|otras?)\s+)$',
      ).firstMatch(previo);
      // "…y en la llantería 15": nada sigue al monto, lo suyo va delante.
      final delante =
          RegExp(r'^(?:\s+soles)?\s*(?:$|,|y\s)').hasMatch(n.substring(m.end))
          ? RegExp(
              r'(?:\sy|,)\s+((?:en|por|de|el|la|los|las|un|una)\s+[a-z][a-z ]*\s)$',
            ).firstMatch(previo)
          : null;
      cortes.add(m.start - ((dia ?? delante)?.group(1)!.length ?? 0));
    }
  } else {
    // "la luz 85 el agua 32", "en gaseosa 5 soles en galletas 3": cada cosa
    // va delante de su monto.
    for (final m in ms.take(ms.length - 1)) {
      // "a Ana 30 por la pizza y a Luis 20": lo que sigue hasta "y" es suyo.
      final resto = n.substring(m.end);
      if (RegExp(r'^\s*(?:por|de|para)\s').hasMatch(resto)) {
        final y = RegExp(r'\s+y\s+|,\s*').firstMatch(resto);
        if (y == null) return [t];
        cortes.add(m.end + y.end);
      } else {
        cortes.add(m.end);
      }
    }
  }
  final out = <Trozo>[];
  var ini = 0;
  for (final c in [...cortes, n.length]) {
    var s = t.texto.substring(ini, c).trim();
    s = s.replaceAll(
      RegExp(
        r'^(?:[\s,]|y\s|otros?\s|otras?\s)+|(?:[\s,]|\sy)+$',
        caseSensitive: false,
      ),
      '',
    );
    if (s.isNotEmpty) {
      out.add(
        ini == 0
            ? Trozo(s, conector: t.conector)
            : Trozo(
                deCabeza == null || tiemposDe(normFecha(s)).any((x) => x.dia)
                    ? '$cabeza $s'
                    : '${cabeza.replaceFirst(RegExp('^anteayer\\s+', caseSensitive: false), '')} $s $deCabeza',
                conector: 'y',
              ),
      );
    }
    ini = c;
  }
  return out;
}
