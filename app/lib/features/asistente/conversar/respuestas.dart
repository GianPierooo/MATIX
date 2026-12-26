/// Lee lo que contesta Gian a una pregunta de Matix, tocado o dicho con sus
/// palabras. Si no calza con nada lo dice (`noEntendi`): nunca adivina. Puro.
library;

import '../../../core/comandos/fechas_es.dart' show normFecha;
import '../entender/dicho.dart' show prepararDicho;
import '../entender/entender.dart';
import '../entender/restriccion.dart';
import '../nlu/normalizar.dart' show prepararFrase;

enum Pregunta {
  /// "¿7 de la mañana o de la noche?"
  mitad,
  cuando,
  limite,
  cita,
  hora,
  papeles,
  duracion,
  hueco,
  pasos,
  paso,
  lugar,
  tope,
  repite,
  lista;

  bool get esFecha =>
      this == cuando ||
      this == limite ||
      this == cita ||
      this == hora ||
      this == mitad ||
      this == hueco;
  bool get esSiNo => this == papeles || this == repite || this == lista;

  static Pregunta? de(String? s) =>
      values.where((p) => p.name == s).firstOrNull;
}

enum Que { dato, noSe, corte, salto, cancelar, otraCosa, noEntendi }

class Respuesta {
  const Respuesta(
    this.que, {
    this.dia,
    this.inicio,
    this.alternativa,
    this.franja,
    this.noAntes,
    this.minutos,
    this.si,
    this.monto,
    this.texto,
    this.dudoso = false,
  });
  final Que que;
  final DateTime? dia;

  /// Día y hora de pared, si dijo la hora.
  final DateTime? inicio;

  /// Un lugar que no me suena: se guarda, pero se muestra para quitarlo.
  final bool dudoso;

  /// La otra mitad del día, si no dijo cuál.
  final DateTime? alternativa;
  final String? franja;
  final DateTime? noAntes;
  final int? minutos;
  final bool? si;
  final double? monto;
  final String? texto;

  @override
  String toString() =>
      'Respuesta(${que.name} dia:$dia ini:$inicio $franja noAntes:$noAntes $minutos $si $monto $texto)';
}

const _relleno =
    r'(?:(?:eh+|mmm*|u+f+|sabes\s+que|mira|la\s+firme|normal|este|bueno|pues|pucha|uy|ay|ya|ah|oe|oye|matix|a\s+ver|creo\s+que|yo\s+creo\s+que|supongo\s+que|la\s+verdad|la\s+verdad\s+que|de\s+repente|tal\s+vez|quizas?|seria|que\s+sea|ponle|pon(?:lo)?|digamos|mejor)[\s,]+)*';

RegExp _r(String s) => RegExp(
  '^$_relleno(?:$s)(?:[\\s,]+(?:pe|pes|pues|nomas|matix|gracias|por\\s+favor|porfa|la\\s+verdad))*\$',
);

final _cancelar = [
  _r(
    r'(?:(?:no[\s,]+)?(?:borra|elimina|cancela|quita|olvida|anula|tacha|descarta)(?:l[oa]|te|me)?(?:\s+(?:de\s+)?(?:eso|esa|ese|todo|la\s+tarea|esa\s+tarea|nomas|mejor|de\s+la\s+lista|por\s+completo))?)',
  ),
  _r(r'(?:olvidate|olvidalo)(?:\s.*)?'),
  _r(
    r'(?:mejor\s+)?(?:ya\s+)?no\s+(?:va|va\s+a\s+ir|lo\s+(?:voy\s+a\s+hacer|hare|hago|necesito|quiero)|la\s+(?:voy\s+a\s+hacer|hare|necesito|quiero)|voy\s+a\s+(?:hacerl[oa]|ir)|hace\s+falta\s+(?:hacerl[oa]|que\s+l[oa]\s+(?:haga|anotes))|quiero\s+(?:hacerl[oa]|ir))(?:\s+(?:eso|nada|al\s+final))?(?:[\s,]+(?:borral[oa]|cancelal[oa]|quital[oa]|eliminal[oa]))?',
  ),
  _r(
    r'(?:al\s+final|mejor|ya)\s+(?:ya\s+)?no(?:\s+(?:va|voy|l[oa]\s+(?:hago|hare|voy\s+a\s+hacer)))?(?:[\s,]+.*(?:borra|elimina|cancela|quita|olvida)\w*)?',
  ),
  RegExp(
    r'\b(?:ya\s+no\s+(?:va|quiero|necesito|voy|l[oa]\s+(?:hago|hare|necesito|quiero|voy\s+a\s+hacer))|al\s+final\s+no|me\s+arrepenti|cambie\s+de\s+(?:idea|opinion))\b.*\b(?:borra|elimina|cancela|quita|saca|olvida)\w*\b|\b(?:borra|elimina|cancela|quita|saca)l[oa]\b.*\b(?:ya\s+no|al\s+final|me\s+arrepenti|no\s+va)\b',
  ),
  _r(r'(?:me\s+arrepenti|cambie\s+de\s+(?:idea|opinion))(?:\s.*)?'),
];

final _corte = [
  _r(
    r'(?:asi\s+(?:esta|estamos|queda)?\s*(?:bien|nomas|no\s+mas|ok|perfecto)?|asi\s+nomas(?:\s.*)?|(?:esta|estamos|todo)\s+bien\s+asi|(?:deja|guarda|anota|queda)(?:l[oa]|te)?\s+(?:asi|ya|no\s*mas|nomas|tal\s+cual|ahi(?:\s+nomas)?|con\s+eso|como\s+esta|de\s+una(?:\s+vez)?)(?:\s.*)?|guardal[oa]|listo|ya\s+esta(?:\s+bien)?|nada\s+mas|eso\s+(?:es\s+todo|nomas|no\s+mas|nada\s+mas)|es\s+todo|(?:con\s+eso|eso)\s+(?:basta|alcanza|es\s+suficiente|ya\s+esta)|suficiente|basta|hasta\s+ahi(?:\s+nomas)?|ahi\s+(?:nomas|no\s+mas|queda|esta\s+bien|muere|la\s+dejamos)|terminemos|termina|fin|chau|ya\s+fue|ok\s+asi|listo[\s,]+(?:nada\s+mas|asi|eso|ya|gracias|guarda).*|(?:ya\s+esta|ya|listo|ok)[\s,]+(?:guardal[oa]|anotal[oa]|dejal[oa]|asi|nomas).*)',
  ),
  RegExp(
    r'\b(?:no\s+(?:me\s+)?(?:preguntes|hagas)\s+(?:mas|tantas?)|deja\s+de\s+preguntar|sin\s+(?:mas\s+)?preguntas|muchas\s+preguntas|ya\s+no\s+(?:me\s+)?preguntes|solo\s+(?:guardal[oa]|anotal[oa])|(?:guardal[oa]|anotal[oa]|dejal[oa])\s+(?:asi|nomas|ya|y\s+(?:ya|listo|punto))|asi\s+(?:nomas|no\s+mas|esta\s+bien|dejal[oa]|guardal[oa]))\b',
  ),
];

final _noSe = [
  _r(
    r'(?:(?:la\s+verdad\s+)?(?:todavia\s+|aun\s+)?no\s+(?:l[oa]\s+)?(?:se|tengo\s+(?:idea|claro|definido|ni\s+idea)|estoy\s+segur[oa]|he\s+(?:pensado|decidido|visto)|sabria\s+decirte|me\s+acuerdo|recuerdo)|nose|ni\s+idea|sabe\s+dios|quien\s+sabe|depende|por\s+definir|esta\s+por\s+verse|falta\s+(?:definir|confirmar|ver)|tengo\s+que\s+(?:ver|pensarl[oa]|confirmar|preguntar|averiguar)|ya\s+(?:vere|veremos|te\s+(?:digo|aviso|cuento))|(?:despues|luego|mas\s+tarde|otro\s+dia|mas\s+adelante)\s+(?:l[oa]\s+)?(?:veo|vemos|te\s+(?:digo|aviso)|defino|decido|vere)|(?:l[oa]\s+)?(?:veo|vemos|defino|decido)\s+(?:despues|luego|mas\s+adelante|mas\s+tarde)|(?:dejame|dame\s+tiempo\s+para)\s+(?:ver|pensar(?:l[oa])?|confirmar)|cuando\s+(?:pueda|tenga\s+tiempo)|en\s+algun\s+momento|un\s+dia\s+de\s+estos)(?:[\s,]+(?:todavia|aun|bien|exactamente|la\s+hora|el\s+dia|cuando|donde|cuanto|que|si|depende|despues|luego|ni\s+idea|ya|te|fijo|pero|de|tengo|l[oa]|lo|no|la|el|con|cuando|a|segun|del|mi|veo|vere|aviso|digo).*)?',
  ),
  RegExp(
    r'\b(?:no\s+(?:l[oa]\s+)?se\s+(?:todavia|aun|bien|exactamente)|todavia\s+no\s+(?:l[oa]\s+)?(?:se|tengo\s+(?:idea|claro|definid[oa]|fecha))|aun\s+no\s+(?:l[oa]\s+)?(?:se|tengo\s+(?:idea|claro|definid[oa]|fecha))|ni\s+(?:idea|me\s+acuerdo)|quien\s+sabe|sabe\s+dios|falta\s+que\s+(?:me|nos)\s+[a-z]+|no\s+(?:me|nos|le)\s+han\s+[a-z]+(?:ado|ido|icho)|no\s+(?:me|nos)\s+(?:dijeron|avisaron|confirmaron|pasaron)|no\s+(?:l[oa]\s+)?se\s+(?:por|que|cuando|cuanto|donde|como|a\s+que|en\s+que)|no\s+sabria(?:\s+decir(?:te|lo))?|(?:todavia|aun)\s+no\s+(?:l[oa]\s+|hemos\s+|nos\s+|me\s+)?(?:quedamos|quedado|definimos|definido|decidimos|decidido|decido|defino|coordinamos|coordinado|fijamos|vemos|visto|acordamos|pienso|pensado)|no\s+hemos\s+(?:quedado|definido|decidido|coordinado)|no\s+tengo\s+(?:idea|ni\s+idea|la\s+menor\s+idea)|no\s+estoy\s+segur[oa]|(?:todavia|aun)\s+no\s+(?:me|nos)\s+(?:dicen|avisan|confirman|dan|han\s+(?:dicho|avisado|confirmado|dado))|no\s+(?:me|nos)\s+han\s+(?:dicho|avisado|confirmado|dado)|(?:tengo|falta|hay)\s+que\s+(?:preguntar|confirmar|averiguar|coordinar|consultar|ver)(?:l[oa]|le|les|selo)?)\b',
  ),
];

final _salto = [
  _r(
    r'(?:(?:esa|esta|eso)\s+(?:salta(?:l[oa]|tel[oa])|pasal[oa])|pasa(?:l[oa])?(?=\s+(?:esa|esta|eso)|$)|salta(?:r|l[oa]|te(?:l[oa])?)?(?:\s+(?:esa|esta|eso|pregunta|esa\s+pregunta))?|paso|(?:la\s+)?siguiente(?:\s+pregunta)?|otra\s+pregunta|(?:eso|esa|esta)\s+no\s+(?:hace\s+falta|es\s+necesario|corresponde)|pasa\s+a\s+(?:otra|la\s+siguiente|la\s+otra)|(?:eso\s+)?(?:no\s+aplica|no\s+importa|da\s+igual|me\s+da\s+igual|da\s+lo\s+mismo|es\s+lo\s+de\s+menos|no\s+(?:viene|va)\s+al\s+caso|no\s+es\s+(?:necesario|importante|relevante))|no[\s,]+gracias|eso\s+no(?:\s+(?:importa|va|aplica))?|no\s+(?:quiero\s+(?:decir(?:lo|te)?|responder|contestar)|hace\s+falta|corresponde|te\s+(?:lo\s+)?(?:digo|dire)|hay\s+necesidad|es\s+necesario)|sin\s+(?:tope|limite|lugar|hora|fecha)|lo\s+que\s+(?:sea|cueste|salga)|cualquiera|no\s+tengo\s+(?:tope|limite)|prefiero\s+no\s+(?:decir(?:lo|te)?|responder|contestar))(?:[\s,]+(?:esa|eso|esta|pregunta|para|en|aca|aqui|aun|todavia|ahora|en\s+realidad|la|con).*)?',
  ),
  RegExp(
    r'\b(?:no\s+aplica|salta(?:te)?\s+(?:esa|esta|eso)|(?:esa|esta|eso)\s+(?:pregunta\s+)?(?:saltala|pasala|no\s+(?:aplica|importa|va|viene\s+al\s+caso))|pasa\s+(?:a\s+la\s+)?(?:siguiente|otra)|siguiente\s+pregunta|prefiero\s+no\s+(?:decir|responder|contestar))\b',
  ),
];

final _si = _r(
  r'(?:si+p?|claro(?:\s+que\s+si)?|dale|obvio|por\s+supuesto|aja|correcto|asi\s+es|exacto|de\s+todas\s+maneras|ok(?:ay|ey)?|bueno|perfecto|hazl[oa]|armal[oa]|de\s+ley|afirmativo|porfa|por\s+favor|me\s+(?:sirve|parece|ayudaria|gustaria)|todo\s+(?:listo|completo|ok)|(?:ya\s+)?(?:l[oa]\s+)?tengo(?:\s+tod[oa]s?)?|completo|tod[oa]s?|creo\s+que\s+si|yo\s+creo|genial|va|vamos|manda|ya)(?:[\s,]+.*)?',
);
final _no = _r(
  r'(?:no+p?|nada|nones|negativo|para\s+nada|tampoco|todavia(?:\s+no)?|aun\s+no|me\s+faltan?(?:\s+.*)?|faltan?(?:\s+.*)?|(?:es\s+)?(?:solo|solamente|unica|una\s+sola|solo\s+por)\s+(?:esta\s+|una\s+)?(?:vez|unica\s+vez|ahora|este\s+mes).*|(?:es\s+)?(?:pago\s+)?unic[oa]|una\s+sola\s+vez|es\s+de\s+una\s+(?:sola\s+)?vez|no\s+tengo.*|casi(?:\s.*)?)(?:[\s,]+.*)?',
);

/// Palabras de una respuesta de fecha que no son otra cosa por hacer.
final _soloFecha = RegExp(
  r'^(?:(?:el|la|los|las|a|al|en|de|del|para|por|como|tipo|mas|o|menos|que|es|seria|sera|creo|puede|ser|podria|puedo|poder|quiero|quisiera|me|toca|tocaria|hacerl[oa]|hago|hare|l[oa]|voy|iria|ir|ya|si|no|pero|y|bien|temprano|tempranito|mismo|misma|dia|hora|horas|antes|despues|maximo|tarde|noche|manana|semana|proxima|esa|ese|este|esta|eso|hasta|vence|entrego|entregar|entregarl[oa]|presento|presentarl[oa]|seria|bueno|ponle|ponl[oa]|digamos|quizas?|tal|vez|de\s*repente|supongo|hay|tengo|tiempo|plazo|limite|fecha|maso|menos|nomas|recien|mejor|porfa|favor|pues|pe|creo|supuestamente|segun|se|supone|clase|clases|salir|salgo|chamba|trabajo|almuerzo|almorzar|luego|cena|libre|estoy|nos|vemos|quedamos|quedo|cita|con|calma|punto|rato|ahi|entonces|osea|todo|listo|debe|estar|tiene|sin|falta|desocupo|me|dan|dieron|nomas|ahorita|pagar|pago|cae|toma|tomo|empiezo|arranco|salgo|viajo|sali?mos|dijeron|dijo|profe|profesor|me\s+dijo|idealmente|ideal|fijo|sip|okay|ok|uy|ay|ah|eh|mmm|pucha|hacer|voy|podemos|podamos|avanzo|pongo|encargo|dedico|le|doy|entro|sale|salgo|arranco|puedo|alcanzo|creeria|calculo|firme|termino|terminar|acabar|quede|quedar|tener|tenerl[oa]|lista|cuando|apenas|x)(?:[\s,.!]+|$))*$',
);

final _otraCosaFuerte = RegExp(
  r'^(?:(?:ah|oye|esperate|espera|otra\s+cosita|me\s+olvid(?:aba|e)|se\s+me\s+olvidaba|ya\s+que\s+estamos|por\s+cierto|de\s+paso|a\s+proposito|y|tambien|ay|uy|pucha|no|antes|bueno|matix|un\s+toque|una\s+cosa|otra\s+cosa|me\s+acorde|me\s+acabo\s+de\s+acordar|acabo\s+de\s+acordarme|que|ya|cierto|verdad|aprovecho|aprovechando|de\s+una\s+vez|hablando\s+de\s+eso|mientras|ahorita)[\s,:]+)*'
  r'(?:recuerdame|acuerdame|hazme\s+acordar|no\s+me\s+dejes|tengo\s+que|hay\s+que|debo|anota(?:me)?|apunta(?:me)?|agrega(?:me)?|agenda(?:me)?|crea(?:me)?|ponme|registra|gaste|pague|compre|me\s+(?:pagaron|yapearon|depositaron|falta\s+(?:comprar|pagar|llamar)|comi|tome)|comi|almorce|desayune|cene|tome|dormi|hice|corri|peso|cobre|vendi|necesito\s+(?:comprar|llamar|pagar|ir)|que\s+(?:tengo|hay|tareas)|cuanto|cuando|despiertame|avisame)\b',
);

final _borralo = _r(
  r'(?:mejor\s+)?(?:borra|elimina|cancela|quita|olvida|descarta|saca|bota|tacha|anula)(?:l[oa]|\s+(?:eso|esa|ese|todo|la\s+tarea|esa\s+tarea))(?:\s+(?:nomas|mejor|de\s+la\s+lista|todo))?',
);
final _yaNoVa = _r(
  r'(?:(?:al\s+final|mejor|ya)\s+)+no\s+(?:va(?:\s+a\s+ir)?|voy(?:\s+a\s+(?:hacerl[oa]|ir))?|viajo|hago|quiero|necesito|l[oa]\s+(?:hago|hare|necesito|quiero|voy\s+a\s+hacer|compro))(?:\s+(?:nada|eso|al\s+final))?|(?:ya\s+)?se\s+(?:cancelo|suspendio|cayo)|l[oa]\s+cancelaron|(?:ya\s+)?desisti(?:\s.*)?|(?:ya\s+)?no\s+quiero\s+(?:hacer(?:l[oa])?|nada)(?:\s+(?:eso|nada))?',
);

final _entrada = RegExp(
  r'^(?:(?:ah|oye|espera|por\s+cierto|de\s+paso|a\s+proposito|ay|uy|uf|pucha|antes|matix|un\s+toque|una\s+cosa|otra\s+cosa|esperate|otra\s+cosita|ya\s+que\s+estamos|me\s+(?:acabo\s+de\s+)?(?:acorde|me\s+olvidaba|acordar|olvide|olvidaba)|acabo\s+de\s+acordarme|cierto|verdad|aprovecho|aprovechando|de\s+una\s+vez|hablando\s+de\s+eso|mientras|y|que|tambien)[\s,:]+)+',
);

/// Sin el "ah, espera, me acordé que" de delante.
String sinEntrada(String texto) {
  final t = texto.trim();
  final n = normFecha(t);
  final m = _entrada.firstMatch(n);
  if (m == null || m.end >= n.length || n.length != t.length) return t;
  // "qué tengo mañana" es una pregunta, no una entrada.
  if (RegExp(r'^que\s+(?:tengo(?!\s+que)|hay|tareas)').hasMatch(n)) return t;
  return t.substring(m.end);
}

/// Lee [texto] como respuesta a [p]. [diaYa] es el día que la cosa ya tenía,
/// para completar "a las 4".
Respuesta leerRespuesta(
  Pregunta p,
  String texto,
  DateTime ahora, {
  DateTime? diaYa,
  DateTime? horaYa,
}) {
  final n = normFecha(texto)
      .replaceAll(RegExp(r'[¿?¡!.;:]+(?=\s|$)'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  if (n.isEmpty) return const Respuesta(Que.noEntendi);
  bool alguna(List<RegExp> l) => l.any((re) => re.hasMatch(n));

  final siNo = p.esSiNo || p == Pregunta.pasos;
  final partes = n.split(RegExp(r'\s*,\s*(?:y\s+)?|\s+y\s+(?=ya\b)'));
  if (partes.any((x) => _borralo.hasMatch(x) || _yaNoVa.hasMatch(x))) {
    return const Respuesta(Que.cancelar);
  }
  if (_yaNoVa.hasMatch(n)) return const Respuesta(Que.cancelar);
  if (p == Pregunta.papeles &&
      RegExp(
        r'\bno\s+(?:me\s+)?(?:piden|pide|necesita|requiere|lleva|hay\s+que\s+llevar)\b',
      ).hasMatch(n)) {
    return const Respuesta(Que.salto);
  }
  if (siNo &&
      RegExp(
        r'^(?:no[\s,]+)?(?:no\s+(?:hace\s+falta|es\s+necesario|gracias)|no[\s,]+gracias)\b',
      ).hasMatch(n)) {
    return const Respuesta(Que.dato, si: false);
  }
  if (alguna(_cancelar) &&
      !(siNo && RegExp(r'^(?:mejor\s+)?no$').hasMatch(n))) {
    return const Respuesta(Que.cancelar);
  }
  final fuerte =
      _otraCosaFuerte.hasMatch(n) &&
      _esOtraCosa(p, sinEntrada(texto), normFecha(sinEntrada(texto)), ahora);
  if (fuerte) return const Respuesta(Que.otraCosa);
  if (siNo &&
      RegExp(r'^(?:si\s+)?(?:ya\s+esta|listo|todo\s+listo|ya)$').hasMatch(n)) {
    return const Respuesta(Que.dato, si: true);
  }
  if (alguna(_corte) ||
      partes.length > 1 &&
          partes.any((x) => _corte.first.hasMatch(x)) &&
          partes.every(
            (x) =>
                _corte.first.hasMatch(x) ||
                RegExp(
                  r'^(?:ya|ok|okay|listo|no|si|bueno|dale|gracias)$',
                ).hasMatch(x),
          ) ||
      partes.any(
        (x) => RegExp(
          r'^(?:(?:guarda|graba|anota|deja)(?:l[oa])?(?:\s+(?:nomas|asi|ya|asi\s+nomas))?|con\s+eso\s+(?:ya\s+)?(?:esta|basta|queda)(?:\s+bien)?|(?:guarda|anota)\s+y\s+(?:listo|ya)|(?:ya\s+)?no\s+mas\s+preguntas.*|(?:ya\s+)?(?:para|deja)(?:\s+de\s+preguntar)?)$',
        ).hasMatch(x),
      )) {
    return const Respuesta(Que.corte);
  }
  if ((alguna(_salto) ||
          RegExp(
            r'^(?:esa|esta|eso)\s+paso$|\bno\s+(?:la|lo|te)\s+voy\s+a\s+(?:contestar|responder|decir)\b|\b(?:la\s+que\s+sigue|en\s+blanco|next|otra\s+pregunta|la\s+siguiente|sigue\s+(?:nomas|con)|pasa\s+nomas)\b',
          ).hasMatch(n)) &&
      !(p == Pregunta.repite && n.startsWith('no'))) {
    return const Respuesta(Que.salto);
  }
  if (!(siNo && RegExp(r'^(?:todavia|aun)\s+no$').hasMatch(n))) {
    // "no sé, el viernes": sí dijo algo.
    if (alguna(_noSe)) {
      final coma = texto.indexOf(',');
      if (coma > 0) {
        final d = leerRespuesta(
          p,
          texto.substring(coma + 1),
          ahora,
          diaYa: diaYa,
        );
        if (d.que == Que.dato && p != Pregunta.paso && p != Pregunta.lugar) {
          return d;
        }
      }
      return const Respuesta(Que.noSe);
    }
  }

  Respuesta? r;
  switch (p) {
    case Pregunta.mitad:
      r = _mitad(texto, n, ahora, horaYa);
    case Pregunta.cuando ||
        Pregunta.limite ||
        Pregunta.cita ||
        Pregunta.hora ||
        Pregunta.hueco:
      r = _fecha(p, texto, n, ahora, diaYa);
    case Pregunta.papeles || Pregunta.repite || Pregunta.lista:
      r = _siNo(p, texto, n);
    case Pregunta.pasos:
      r = _siNo(p, texto, n) ?? _libre(texto, n, ahora, verbo: true);
    case Pregunta.duracion:
      final m = minutosDichos(texto);
      r = m == null ? null : Respuesta(Que.dato, minutos: m);
    case Pregunta.tope:
      r = _monto(texto, n, ahora);
    case Pregunta.paso:
      r = _libre(texto, n, ahora, verbo: true);
    case Pregunta.lugar:
      r = _libre(texto, n, ahora, verbo: false);
  }
  if (r != null) return r;
  return Respuesta(
    _esOtraCosa(p, texto, n, ahora) ? Que.otraCosa : Que.noEntendi,
  );
}

bool _esOtraCosa(Pregunta p, String texto, String n, DateTime ahora) {
  // "regar el jardín el sábado" tras "otra cosita:" ya se anuncia solo.
  final cs = entender(texto, ahora);
  if (cs.isEmpty) return false;
  final c = cs.first;
  if (c.tipo == TipoCosa.charla) return false;
  if (c.tipo.esPasado ||
      c.tipo == TipoCosa.apunte ||
      c.tipo == TipoCosa.alarma) {
    // "50 soles" como tope no es un gasto.
    return c.segura &&
        !(c.tipo.esPlata &&
            p == Pregunta.tope &&
            !RegExp(r'\b(?:gaste|pague|compre|cobre)\b').hasMatch(n));
  }
  if (c.tipo == TipoCosa.pregunta || c.tipo == TipoCosa.orden) {
    return c.tipo == TipoCosa.pregunta || n.split(' ').length >= 3;
  }
  // Una tarea o un plan con su propio título: "llamar a mi tía mañana".
  final titulo = normFecha(c.titulo).trim();
  if (_soloFecha.hasMatch('$titulo ')) return false;
  return c.segura &&
      titulo.split(' ').length >= 2 &&
      (RegExp(
            r'^[a-z]+[aei]r(?:me|le|les|lo|la|los|las|nos)?\s',
          ).hasMatch(titulo) ||
          c.tipo == TipoCosa.evento ||
          cs.length > 1);
}

Respuesta? _fecha(
  Pregunta p,
  String texto,
  String n,
  DateTime ahora,
  DateTime? diaYa,
) {
  final rest = leerRestriccion(
    prepararDicho(texto, ahora),
    ahora,
    respuesta: true,
  );
  if (rest != null) return Respuesta(Que.dato, noAntes: rest.desde);
  // "como a las 4", "tipo 4 y media", "4 pm": el número es una hora.
  var t = texto
      .trim()
      .replaceFirst(RegExp(r'[.!]+$'), '')
      .replaceAll(RegExp(r'\s+nom[aá]s\b', caseSensitive: false), '');
  final solo = RegExp(
    r'^(?:el\s+|para\s+el\s+|dia\s+)?(\d{1,2})$',
  ).firstMatch(n);
  if (solo != null) {
    final k = int.parse(solo[1]!);
    t = (p == Pregunta.hora || diaYa != null && p == Pregunta.cita) && k <= 12
        ? 'a las $k'
        : 'el $k';
  }
  var l = leerCuando(t, ahora);
  if (l.dia == null) {
    // Con palabras delante ("creo que el viernes", "sería el 5").
    final corto = t.replaceFirst(
      RegExp('^$_relleno', caseSensitive: false),
      '',
    );
    if (corto != t && corto.isNotEmpty) l = leerCuando(corto, ahora);
  }
  if (l.dia == null) return null;
  final resto = normFecha(l.resto).replaceAll(RegExp(r'[,.]+'), ' ').trim();
  if (!_soloFecha.hasMatch(resto.isEmpty ? '' : '$resto ') &&
      !_esCola(resto, () => _esOtraCosa(p, texto, n, ahora))) {
    // "es para mañana, estoy frito": lo de después es un comentario.
    final coma = texto.indexOf(',');
    if (coma <= 0 ||
        RegExp(
          r'^(?:y\s+)?(?:[a-z]+[aei]r(?:l[oa]|me|le)?\s|tengo\s+que|hay\s+que|recuerdame|anota)',
        ).hasMatch(normFecha(texto.substring(coma + 1)).trim())) {
      return null;
    }
    final antes = texto.substring(0, coma);
    return _fecha(p, antes, normFecha(antes).trim(), ahora, diaYa);
  }
  final prep = normFecha(prepararDicho(t, ahora));
  final dijoDia = RegExp(
    r'\b(?:hoy|manana(?!\s*$)|pasado|lunes|martes|miercoles|jueves|viernes|sabado|domingo|enero|febrero|marzo|abril|mayo|junio|julio|agosto|setiembre|septiembre|octubre|noviembre|diciembre|semana|finde|mes|ano|dias?|quincena)\b|\bel\s+\d|^manana$|(?<!la\s)\bmanana\b|\besta\s',
  ).hasMatch(prep);
  var inicio = l.inicio;
  var dia = l.dia!;
  if (!dijoDia && diaYa != null) {
    dia = diaYa;
    if (inicio != null) {
      inicio = DateTime.utc(
        dia.year,
        dia.month,
        dia.day,
        inicio.hour,
        inicio.minute,
      );
    }
  }
  final otra = l.alternativa;
  return Respuesta(
    Que.dato,
    dia: dia,
    inicio: inicio,
    franja:
        l.franja ??
        // "en la tarde" a secas, "mejor en la noche".
        (inicio != null
            ? null
            : switch (RegExp(
                r'\b(?:(?:en|por|de)\s+la|esta)\s+(manana|tarde|noche)\b',
              ).firstMatch(n)?.group(1)) {
                'manana' => 'mañana',
                final f => f,
              }),
    alternativa: inicio == null || otra == null || otra.hour == inicio.hour
        ? null
        : inicio.add(Duration(hours: inicio.hour < 12 ? 12 : -12)),
  );
}

/// "de la noche", "am", "la segunda", "no, a las 8 pm".
Respuesta? _mitad(String texto, String n, DateTime ahora, DateTime? ya) {
  if (ya == null) return null;
  final dia = DateTime.utc(ya.year, ya.month, ya.day);
  final prep = normFecha(
    prepararDicho(texto, ahora),
  );
  final s = prep.replaceAllMapped(
    RegExp(r'(?<![a-z])([ap])\s?\.?\s?m\b\.?'),
    (m) => ' ${m[1]}m',
  );
  // "de la mañana no, de la noche": lo negado no cuenta.
  final limpio = s
      .replaceAll(
        RegExp(
          r'\b(?:de|en|por)\s+la\s+(?:manana|tarde|noche)\s+no\b|\bno\s+(?:es\s+|seria\s+)(?:de|en|por)\s+la\s+(?:manana|tarde|noche)\b',
        ),
        ' ',
      )
      .trim();
  final am = RegExp(
    r'\bam\b|\d\s?am\b|\bmananas?\b|\bmadrugada\b|\btemprano\b|\bprimera\b|\bde\s+dia\b',
  ).hasMatch(limpio);
  final pm = RegExp(
    r'\bpm\b|\d\s?pm\b|\btarde(?:cito)?\b|\bnoches?\b|\bnochecita\b|\bsegunda\b',
  ).hasMatch(limpio);
  final num = RegExp(r'(?<![\d:])(\d{1,2})(?::(\d{2}))?').firstMatch(limpio);
  var h = ya.hour % 12, mm = ya.minute;
  if (num != null) {
    final k = int.parse(num[1]!);
    if (k > 23) return null;
    if (k > 12) {
      return Respuesta(
        Que.dato,
        dia: dia,
        inicio: dia.add(Duration(hours: k, minutes: int.parse(num[2] ?? '0'))),
      );
    }
    h = k % 12;
    mm = num[2] == null ? (k % 12 == ya.hour % 12 ? ya.minute : 0) : int.parse(num[2]!);
  }
  if (am == pm) return null;
  // "las dos", un comentario largo: no contestó esto.
  if (limpio.split(' ').length > 9) return null;
  return Respuesta(
    Que.dato,
    dia: dia,
    inicio: dia.add(Duration(hours: h + (pm ? 12 : 0), minutes: mm)),
  );
}

/// "el 23 [me doy un tiempo]", "[me citaron] el martes": dice el día y un
/// comentario corto, no otra cosa por hacer.
bool _esCola(String resto, bool Function() otraCosa) =>
    resto.split(' ').length <= 6 &&
    !RegExp(
      r'\d|\b[a-z]{2,}[aei]r(?:me|le|les|lo|la|los|las|nos)?\b|\b(?:reunion|cita|gaste|pague|compre)\b',
    ).hasMatch(resto) &&
    !otraCosa();

Respuesta? _siNo(Pregunta p, String texto, String n) {
  if (p == Pregunta.repite) {
    if (RegExp(
          r'\b(?:todos\s+los\s+meses|cada\s+mes|mensual(?:mente)?|siempre|mes\s+a\s+mes)\b',
        ).hasMatch(n) &&
        !n.startsWith('no')) {
      return const Respuesta(Que.dato, si: true);
    }
    if (RegExp(
      r'\b(?:una\s+sola\s+vez|solo\s+(?:esta|por\s+esta|este|una)|unica\s+vez|pago\s+unico|esta\s+vez\s+nomas)\b',
    ).hasMatch(n)) {
      return const Respuesta(Que.dato, si: false);
    }
  }
  if (p == Pregunta.papeles) {
    final f = RegExp(
      r'\b(?:me\s+)?faltan?\s+(?:sacar\s+|conseguir\s+|solo\s+|todavia\s+|nomas\s+)*(?!algo|algunas?|cosas?|varias?|tod[oa]s?|mas|poco|nada)(.+)$',
    ).firstMatch(n);
    if (f != null) {
      final prep = texto.trim().replaceFirst(RegExp(r'[.!]+$'), '');
      return Respuesta(
        Que.dato,
        si: false,
        texto: prep.length >= f[1]!.length
            ? prep.substring(prep.length - f[1]!.length)
            : f[1],
      );
    }
    if (RegExp(
      r'\b(?:me\s+faltan?|no\s+tengo|todavia\s+no|aun\s+no|no\s+todo|casi)\b',
    ).hasMatch(n)) {
      return const Respuesta(Que.dato, si: false);
    }
    if (RegExp(
      r'\b(?:tengo\s+todo|todo\s+listo|no\s+(?:me\s+)?falta\s+nada|ya\s+(?:l[oa]\s+)?tengo|esta\s+todo|tengo\s+los\s+(?:papeles|documentos))\b',
    ).hasMatch(n)) {
      return const Respuesta(Que.dato, si: true);
    }
  }
  if (_no.hasMatch(n)) return const Respuesta(Que.dato, si: false);
  if (_si.hasMatch(n) && !(p == Pregunta.pasos && n.split(' ').length > 5)) {
    return const Respuesta(Que.dato, si: true);
  }
  return null;
}

Respuesta? _monto(String texto, String n, DateTime ahora) {
  final prep = normFecha(prepararDicho(texto, ahora));
  final xs = RegExp(
    r'(?<![\d.,])(\d{1,3}(?:,\d{3})+|\d+)(?:[.,](\d{1,2}))?(?!\d)(\s*(?:mil|k|lucas?|soles|sol|dolares))?',
  ).allMatches(prep).toList();
  if (xs.isEmpty) {
    const p = {
      'cien': 100.0,
      'doscientos': 200.0,
      'quinientos': 500.0,
      'mil': 1000.0,
    };
    for (final e in p.entries) {
      if (RegExp('\\b${e.key}\\b').hasMatch(prep)) {
        return Respuesta(Que.dato, monto: e.value);
      }
    }
    return null;
  }
  // "entre 100 y 150": el tope es el mayor.
  double de(RegExpMatch m) {
    final v = double.parse('${m[1]!.replaceAll(',', '')}.${m[2] ?? '0'}');
    return RegExp(r'mil|k$').hasMatch(m[3]?.trim() ?? '') ? v * 1000 : v;
  }

  return Respuesta(Que.dato, monto: xs.map(de).reduce((a, b) => a > b ? a : b));
}

/// "hora y media", "unas dos horitas", "todo el día": en minutos.
int? minutosDichos(String texto) {
  final n = normFecha(prepararFrase(texto))
      .replaceAll(RegExp(r'\bhoritas?\b'), 'horas')
      .replaceAll(RegExp(r'\bminutitos?\b'), 'minutos')
      .replaceAll(RegExp(r'[.!]+$'), '');
  int num(String s) => switch (s) {
    'un' || 'una' || 'uno' => 1,
    'dos' || 'par' || 'un par de' => 2,
    'tres' => 3,
    'cuatro' => 4,
    'cinco' => 5,
    'seis' => 6,
    'ocho' => 8,
    'diez' => 10,
    _ => int.tryParse(s) ?? 0,
  };
  const c = r'(\d+|un\s+par\s+de|una?|dos|tres|cuatro|cinco|seis|ocho|diez)';
  if (RegExp(
    r'\btres\s+cuartos\s+de\s+hora\b|\b3\s+cuartos\s+de\s+hora\b',
  ).hasMatch(n))
    return 45;
  if (RegExp(r'\b(?:un\s+)?cuarto\s+de\s+hora\b').hasMatch(n)) return 15;
  if (RegExp(r'\bhora\s+y\s+cuarto\b').hasMatch(n)) return 75;
  var m = RegExp(
    '\\b$c\\s*(?:horas?|hrs?|h)\\b(?:\\s+(?:y|con)\\s+(media|cuarto|\\d+)(?:\\s*(?:minutos?|min))?)?',
  ).allMatches(n).lastOrNull;
  if (m != null) {
    final h = num(m[1]!.replaceAll(RegExp(r'\s+'), ' '));
    final extra = m[2] == 'media'
        ? 30
        : m[2] == 'cuarto'
        ? 15
        : int.tryParse(m[2] ?? '') ?? 0;
    if (h > 0) return h * 60 + extra;
  }
  final dec = RegExp(r'(\d+)[.,]5\s*(?:horas?|h)\b').firstMatch(n);
  if (dec != null) return int.parse(dec[1]!) * 60 + 30;
  if (RegExp(r'\bhora\s+y\s+media\b').hasMatch(n)) return 90;
  if (RegExp(r'\bmedia\s+hora\b').hasMatch(n)) return 30;
  m = RegExp('\\b$c\\s*(?:minutos?|mins?)\\b').allMatches(n).lastOrNull;
  if (m != null) return num(m[1]!);
  if (RegExp(
    r'\bmedio\s+dia\b|\bmediodia\b|\btoda\s+(?:la|una)\s+(?:manana|tarde|noche)\b|\bla\s+(?:manana|tarde)\s+entera\b',
  ).hasMatch(n))
    return 240;
  if (RegExp(r'\b(?:todo\s+(?:el|un)\s+dia|el\s+dia\s+entero)\b').hasMatch(n))
    return 480;
  m = RegExp('\\b$c\\s+(dias?|semanas?|mes(?:es)?)\\b').firstMatch(n);
  if (m != null) {
    return num(m[1]!) *
        480 *
        (m[2]!.startsWith('d')
            ? 1
            : m[2]!.startsWith('s')
            ? 5
            : 20);
  }
  if (RegExp(
    r'\b(?:rapid[oa]|rapidit[oa]|al\s+toque|un\s+ratito|un\s+toque|poquito|cinco\s+minutos)\b',
  ).hasMatch(n))
    return 15;
  if (RegExp(r'\bhora\b').hasMatch(n)) return 60;
  final suelto = RegExp(
    r'^(?:unos\s+|como\s+|unas\s+)?(\d{1,3})$',
  ).firstMatch(n);
  if (suelto != null) {
    final k = int.parse(suelto[1]!);
    return k <= 0
        ? null
        : k <= 8
        ? k * 60
        : k;
  }
  return null;
}

/// Un lugar o un primer paso, con sus palabras.
/// Teclas al azar, sílabas repetidas, risas: no es ningún sitio.
final _sinSentido = RegExp(
  r'qwert|asdf|zxcv|\b[b-df-hj-np-tv-z]{4,}\b|([a-z]{2})[a-z]{0,2}\1\1|^(?:(?:bla|ble|bli|blo|blu|ja|je|ji|la|na|ta)+\s*){2,}$',
);

final _sitio = RegExp(
  r'\b(?:casa|depa|departamento|cuarto|sala|oficina|trabajo|chamba|local|taller|tienda|bodega|mercado|mall|centro|cc|plaza|parque|playa|piscina|club|cancha|estadio|gym|gimnasio|uni|universidad|facultad|instituto|colegio|academia|nido|aula|salon|auditorio|biblioteca|laboratorio|clinica|hospital|posta|consultorio|farmacia|banco|agencia|notaria|municipalidad|muni|comisaria|embajada|iglesia|parroquia|capilla|cementerio|hotel|hostal|restaurante?|resto|cafe|cafeteria|bar|chifa|polleria|cevicheria|pizzeria|panaderia|discoteca|cine|teatro|museo|terminal|aeropuerto|estacion|paradero|metro|puente|ovalo|esquina|cruce|puerta|entrada|piso|edificio|torre|condominio|sede|sucursal|campus|barrio|distrito|jiron|jr|av|avenida|calle|pasaje|malecon|urbanizacion|km|carretera|virtual|online|zoom|meet|teams|skype|whatsapp|videollamada|llamada|telefono|internet|link|remoto|starbucks|tambo|kfc|bembos|larcomar|jockey|plazavea|tottus|metro|real\s+plaza|open\s+plaza|lima|miraflores|barranco|surco|surquillo|san\s+[a-z]+|santa\s+[a-z]+|la\s+molina|lince|brena|jesus\s+maria|magdalena|pueblo\s+libre|callao|chorrillos|comas|los\s+olivos|independencia|ate|rimac|la\s+victoria|chosica|lurin|villa\s+[a-z]+|cusco|arequipa|trujillo|piura|chiclayo|ica|huancayo|tacna|[a-z]{3,}eria)\b',
);

/// ¿Suena a un sitio? "en el depa", "donde Luis", "Av. Arequipa 1200", "la
/// Bisteca" (con mayúscula). Lo demás se guarda, pero se avisa.
bool pareceLugar(String dicho, String t) =>
    _sitio.hasMatch(normFecha(t)) ||
    RegExp(
      r'^(?:donde|frente|cerca|al\s+(?:frente|lado|costado)|afuera|adentro|alla\s+en|(?:queda|quedamos|es|sera|seria|nos\s+vemos)?\s*en)\s',
    ).hasMatch(normFecha(dicho)) ||
    RegExp(r'\s[A-ZÁÉÍÓÚÑ][a-záéíóúñ]{2,}|\s\d{2,}').hasMatch(t);

Respuesta? _libre(
  String texto,
  String n,
  DateTime ahora, {
  required bool verbo,
}) {
  var t = texto.trim().replaceFirst(RegExp(r'[.!]+$'), '');
  final corte = verbo
      ? RegExp(
          r'^(?:(?:eh+|mmm*|bueno|creo\s+que|pues|empiezo(?=\s+[a-z]+ndo\s)|yo\s+creo\s+que|supongo\s+que|primero|lo\s+primero\s+(?:es|seria)|voy\s+a|empiezo\s+(?:por|con)|empezar[ií]a\s+(?:por|con)|empezar\s+(?:por|con)|por|con|ser[ií]a|tengo\s+que|quiero|hay\s+que|arranco\s+(?:por|con))[\s,]+)*',
          caseSensitive: false,
        )
      : RegExp(
          r'^(?:(?:eh+|mmm*|bueno|creo\s+que|pues|es|ser[ií]a|va\s+a\s+ser|nos\s+vemos|quedamos|queda|en|por|all[aá]|ah[ií])[\s,]+)*',
          caseSensitive: false,
        );
  t = t.replaceFirst(corte, '').trim();
  final k = normFecha(t);
  if (k.length < 3 || !RegExp(r'[a-z]{3}').hasMatch(k)) return null;
  if (RegExp(
        r'^(?:ja|je|ji|asd|bla)+[a-z]*$|^(?:jaja|jeje|xd|lol|asdf)',
      ).hasMatch(k) ||
      !verbo && _sinSentido.hasMatch(k)) {
    return null;
  }
  if (verbo) {
    final ok =
        RegExp(
          r'^[a-z]+[aei]r(?:me|le|les|lo|la|los|las|nos)?(?:\s|$)',
        ).hasMatch(k) ||
        RegExp(r'^(?:el|la|los|las|una|un|mi)\s+[a-z]{3,}').hasMatch(k) ||
        RegExp(r'^[a-z]+(?:ando|iendo)\s+[a-z]').hasMatch(k) ||
        RegExp(
          r'^(?:(?:me|le|les|lo|la)\s+)?(?!no\s|yo\s|como\s|ajo\s|todo\s|solo\s)[a-z]{3,}o\s+(?:el|la|los|las|un|una|unos|unas|mi|mis|con|por|a|al|en|todo|que)\s',
        ).hasMatch(k);
    if (!ok) return null;
  } else {
    if (k.split(' ').length > 8 ||
        RegExp(r'^(?:no|se|esa|ese|sin|que|para)\s').hasMatch(k)) {
      return null;
    }
    final f = leerCuando(t, ahora);
    if (f.dia != null) return null;
    if (minutosDichos(t) != null ||
        RegExp(
          r'^(?:si|no|claro|azul|rojo|verde|nada|hola|gracias)$',
        ).hasMatch(k))
      return null;
    // "comprar pan" no es un lugar.
    if (RegExp(r'^[a-z]+[aei]r(?:me|le|les)?\s').hasMatch(k) &&
        !RegExp(r'^(?:bar|lugar|taller|hogar|mar)\b').hasMatch(k))
      return null;
  }
  return Respuesta(
    Que.dato,
    texto: t[0].toUpperCase() + t.substring(1),
    dudoso: !verbo && !pareceLugar(texto.trim(), t),
  );
}
