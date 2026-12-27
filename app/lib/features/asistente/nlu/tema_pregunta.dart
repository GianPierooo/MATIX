import '../../../core/comandos/fechas_es.dart' show normFecha;

/// Preguntas entendidas por su TEMA y no por su forma: de qué habla (agenda,
/// plata, sueño…), de cuándo y qué quiere saber. Así "en qué se me está
/// yendo la plata" y "dónde gasto más" llegan a la misma respuesta. Es el
/// último recurso, después de las formas exactas.

/// Preguntas que no empiezan como pregunta: "ya no me queda nada para hoy, ¿o
/// sí?", "si divido 260 entre 4 a cuánto nos toca". [n] sin tildes.
bool esPreguntaSuelta(String n) =>
    n.trimRight().endsWith('?') || _suelta.hasMatch(n);

final _suelta = RegExp(
  r'\bo\s+(?:no|si|todavia(?:\s+no)?|que|aun\s+no)\s*$|'
  r'(?<!\bla\s)\b(?:verdad|cierto)\s*$|'
  r'^(?:y\s+)?(?:con|a|de)\s+quien(?:es)?\b|^(?:a|hasta|desde|por|para)\s+(?:cuanto|cuando|donde)\b|'
  r'^si\s+(?:divido|reparto|sumo|resto|multiplico|dividimos|repartimos)\b|\ba\s+cuanto\s+(?:nos|me|les)?\s*(?:toca|sale)\b|'
  r'^(?:puedo|podria|podre)\s+(?:darme|permitirme|gastar|gastarme|comprar|comprarme|salir)\b|^(?:me|nos)\s+(?:da|daria|alcanza|alcanzaria)\s+(?:para|la\s+plata)|'
  r'^(?:ya\s+)?(?:llegue|cumpli|pase|supere)\s+(?:a|con|de)?\s*(?:mi|mis|la|el)\s+(?:meta|metas|proteina|calorias|limite|tope|presupuesto|objetivo)\b|'
  r'^(?:ya\s+)?(?:gaste|dormi|comi|entrene|tome|ahorre|gane|ingrese|cobre)\s+(?:mas|menos|igual)\b.*\bque\b|'
  r'\blo\s+suficiente\b|'
  r'\b(?:como|que|cuanto)\s+(?:la\s+|lo\s+)?(?:tengo|voy|ando|pinta|viene|me\s+toca|me\s+falta|me\s+queda)\s*$|'
  r'\b(?:que|en\s+que)\s+dia\b.*\bcae\s*$|'
  r'^(?:leeme|lee|repiteme|recuerdame\s+que\s+(?:tengo|tenia|habia)|pasame|muestrame|ensename)\s+(?:mi|mis|la|las|los|el|que)\b|'
  r'^(?:mira|fijate|revisa|chequea|averigua|dime)\s+si\s+(?:tengo|estoy|hay|me|puedo|ya)\b|^quiero\s+saber\b|'
  r'^(?:sigo|estoy)\s+(?:dentro|pasad[oa]|bien|mal)\s+(?:del?|con|en)\s+(?:mi\s+|el\s+|la\s+)?(?:presupuesto|plata|gastos|tope|agua|calorias|proteina|metas?)\b|'
  r'^(?:ya\s+)?son\s+las\s+[a-z0-9]+\s+o\b',
);

/// La pregunta dicha como ya la sabe contestar un área, o null si no se sabe
/// de qué habla.
String? preguntaPorTema(String frase) {
  final n = normFecha(frase)
      .replaceAll(RegExp(r'[¿?¡!.,;]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  bool t(String re) => RegExp('\\b(?:$re)\\b').hasMatch(n);
  final cuando = _cuandoDe(n);
  String con(String base, [String si = '']) =>
      '$base ${cuando ?? si}'.trim();

  // Reloj, calendario, cuentas y clima.
  if (t(r'que\s+hora|(?:ya\s+)?son\s+las\s+\w+\s+o|la\s+hora')) {
    return 'qué hora es';
  }
  final cae = RegExp(
    r'(?:(.+?)\s+)?(?:en\s+)?que\s+dia(?:\s+de\s+la\s+semana)?\s+(?:cae|caera|toca|es|sera)(?:\s+(.+))?$',
  ).firstMatch(n);
  if (cae != null && t('cae|caera')) {
    final x = (cae[2] ?? cae[1] ?? '').trim();
    if (x.isNotEmpty) return 'qué día cae $x';
  }
  final faltan = RegExp(
    r'\b(?:cuant[oa]s?|que\s+tanto)\s+(?:dias?\s+|tiempo\s+|semanas\s+)?(?:me\s+)?(?:faltan?|quedan?)\s+(?:para|pa|hasta)\s+(?:que\s+(?:sea|llegue|acabe|termine|empiece)\s+)?(.+)$',
  ).firstMatch(n);
  if (faltan != null &&
      !t(r'plata|soles|juntar|ahorrar|meta|agua|proteina|calorias|pagar')) {
    var x = faltan[1]!;
    if (RegExp(r'^(?:(?:el|fin\s+de)\s+)?ano$').hasMatch(x)) {
      x = 'el 31 de diciembre';
    }
    // "para mi viaje": no es una fecha, se busca en su agenda.
    if (!RegExp(
      '\\d|$_dias|manana|navidad|nochebuena|ano|fiestas|verano|semana|mes|finde|halloween|enero|febrero|marzo|abril|mayo|junio|julio|agosto|setiembre|septiembre|octubre|noviembre|diciembre',
    ).hasMatch(x)) {
      return 'cuándo es $x';
    }
    return 'cuántos días faltan para $x';
  }
  final num = RegExp(r'\d+(?:[.,]\d+)?').allMatches(n).toList();
  if (num.length == 2 && t('divid[a-z]*|repart[a-z]*|entre')) {
    return 'cuánto es ${num[0][0]} entre ${num[1][0]}';
  }
  if (t(
    r'llov[a-z]*|llueve|lluvia|clima|temperatura|paraguas|casaca|abrig[a-z]*|(?:hace|hara|va\s+a\s+hacer)\s+(?:mucho\s+)?(?:frio|calor|sol)',
  )) {
    final d = n.contains('pasado manana') || !t('manana') ? '' : ' mañana';
    return t('llov[a-z]*|llueve|lluvia|paraguas')
        ? 'va a llover$d'
        : 'clima$d';
  }

  // Cuerpo.
  if (t(
    r'dormi|dormido|duermo|durmiendo|sueno|acoste|acostado|desperte|desvel[a-z]*|me\s+levante|me\s+dormi',
  )) {
    return cuando != null && _pasado(cuando) && cuando != 'ayer'
        ? 'cómo dormí $cuando'
        : 'cuánto dormí anoche';
  }
  if (t(
    r'agua|calorias?|kcal|proteinas?|carbo[a-z]*|comi|comido|comiendo|dieta|nutricion|almorce|desayune|cene|lonche|vasos?|macros',
  )) {
    // Lo que comió otro día, o qué fue en una comida de hoy.
    if (cuando != null && _pasado(cuando) ||
        t(r'que') && t('almorce|desayune|cene|lonche')) {
      final c = RegExp(r'\b(almorce|desayune|cene|lonche)\b').firstMatch(n)?[1];
      final verbo = switch (c) {
        'almorce' => 'almorcé',
        'desayune' => 'desayuné',
        'cene' => 'cené',
        'lonche' => 'lonché',
        _ => 'comí',
      };
      return 'qué $verbo ${cuando ?? 'hoy'}';
    }
    return 'cuánto llevo hoy';
  }
  if (t(
    r'entren[a-z]*|gym|gimnasio|ejercicios?|rutina|corri|corrido|sentadillas?|press|pesas|levante|series|trote|nade',
  )) {
    return t('toca|tocaba|tengo|hoy|manana') &&
            !t(r'entrene|fui|hice|ultim[oa]|cuant[a-z]*')
        ? con('qué tengo', 'hoy')
        : t('mes')
        ? 'cuánto entrené este mes'
        : t('hoy')
        ? 'entrené hoy'
        : 'cuánto entrené esta semana';
  }
  if (t(r'peso|pese|pesaba|kilos?|balanza|adelgace|engorde|(?:baje|subi)do?\s+de\s+peso')) {
    return 'cuánto peso';
  }

  // Metas: "juntar para el viaje" antes que Plata.
  final meta = RegExp(
    r'\b(?:juntar|completar|llegar\s+a|ahorrar)\s+(?:para\s+|lo\s+)?(?:del?\s+)?(?:el\s+|la\s+|mi\s+)?([a-z ]{3,})$|\bmeta\s+(?:de\s+|del\s+)?([a-z ]{3,})$',
  ).firstMatch(n);
  if (meta != null && !t(r'fin\s+de\s+mes')) {
    return 'cómo voy con mi meta ${(meta[1] ?? meta[2])!.trim()}';
  }
  if (t('metas?|objetivos?|ahorrando')) return 'cómo voy con mis metas';

  // Pendientes por su nombre, antes que Plata ("qué tenía que pagar").
  if (t(r'tareas?|pendientes?|por\s+hacer|atrasad[oa]s?|vencid[oa]s?|se\s+me\s+(?:paso|pasaron|olvido|esta\s+pasando)|urgentes?|importantes?|prioridad|lista')) {
    if (t(r'atrasad[oa]s?|vencid[oa]s?|se\s+me\s+(?:paso|pasaron|olvido)')) {
      return 'qué tareas tengo vencidas';
    }
    return con('qué tareas tengo');
  }

  // Plata.
  if (t(
    r'gast[a-z]*|plata|dinero|soles|saldo|cuentas?|tarjetas?|deb[eo]n?|debia|pagar|pago|pagos|pagad[oa]|depositado|yapeado|recibos?|cobr[a-z]*|ingres[a-z]*|gane|presupuesto|efectivo|yape|plin|bolsillo|billetera|fin\s+de\s+mes|alcanza|permitirme|gusto|tope|ahorr[a-z]*|prest[a-z]*',
  )) {
    final per = _periodoPlata(n);
    if (t(r'me\s+deben?|quien(?:es)?\s+me')) return 'quién me debe';
    if (t(r'debo|debia|prestaron') && !t('tarjetas?|banco')) {
      return 'a quién le debo';
    }
    if (t(
          r'puedo|podria|podre|alcanza|alcanzaria|permitirme|gusto|disponible|libre|tope|presupuesto|fin\s+de\s+mes|me\s+da',
        ) &&
        !t(r'gaste|he\s+gastado')) {
      return 'cuánto puedo gastar hoy';
    }
    if (t(
      r'(?:toca|tengo\s+que|falta|por|debo|vencen?|hay\s+que)\s+(?:de\s+)?pagar|vencen?|recibos?|tarjetas?|pagos',
    )) {
      return 'qué me toca pagar';
    }
    if (t(r'gane|ingres[a-z]*|cobre|entro|entraron|entrado|recibi|pagaron|(?:han|ha)\s+(?:pagado|depositado|yapeado)')) {
      return 'cuánto gané $per';
    }
    if (t(r'(?:mas|menos)\s+(?:este\s+mes\s+|esta\s+semana\s+)?que')) {
      return 'cuánto gasté $per';
    }
    if (t(r'(?:en\s+que|donde|a\s+donde)') || t(r'mas\s+grande|mayor(?:es)?')) {
      return 'en qué gasté más $per';
    }
    if (t(r'gast[a-z]*|yendo|fue|fueron|ido')) {
      final en = RegExp(
        r'\b(?:gast[a-z]*|ido|fue|yendo)\s+(?:mas\s+)?(?:en|por)\s+(?:el\s+|la\s+|los\s+|las\s+|mi\s+)?([a-z]+)(?:\s|$)',
      ).firstMatch(n);
      final cat = en == null || RegExp(r'^(?:este|esta|total|estos)$').hasMatch(en[1]!)
          ? ''
          : 'en ${en[1]} ';
      return 'cuánto gasté $cat$per';
    }
    if (t(r'como|resumen|balance')) return 'mi balance $per';
    final cuenta = RegExp(
      r'\b(yape|plin|bcp|bbva|interbank|scotiabank|efectivo|ahorros)\b',
    ).firstMatch(n);
    return cuenta == null ? 'cuánto tengo' : 'cuánto tengo en ${cuenta[1]}';
  }

  // Agenda.
  if (t(
    r'libre|hueco|espacio|tiempo|ocupad[oa]|disponible|chance|se\s+(?:me\s+)?cruza[n]?',
  )) {
    final f = RegExp(r'\b(?:en|por|a)\s+la\s+(manana|tarde|noche)\b').firstMatch(n);
    final dia = cuando ?? 'hoy';
    return 'estoy libre $dia${f == null ? '' : ' en la ${f[1] == 'manana' ? 'mañana' : f[1]}'}'
        '${_horaDe(n)}';
  }
  if (t(
        r'siguiente|proxim[oa]|que\s+sigue|que\s+viene\s+(?:ahora|despues|luego)|lo\s+que\s+sigue|despues\s+de\s+esto',
      ) &&
      !t(r'(?:proxim[oa]|siguiente)\s+(?:semana|mes|ano|lunes|martes|miercoles|jueves|viernes|sabado|domingo)')) {
    return 'qué sigue';
  }
  if (cuando != null ||
      t(
        r'agenda|agendad[oa]s?|calendario|eventos?|reunion(?:es)?|reuno|junto|veo|citas?|clases?|plan(?:es)?|compromisos?|hago|hacer|viene|toca|quedo|queda|comprar|tenia\s+que',
      )) {
    if (t(r'tenia\s+que|falta\s+(?:hacer|comprar)|comprar|por\s+comprar|olvid[a-z]*')) {
      return con('qué tareas tengo');
    }
    return con('qué tengo', 'hoy');
  }
  return null;
}

const _dias = 'lunes|martes|miercoles|jueves|viernes|sabado|domingo';

/// El día del que se habla, como lo lee la agenda.
String? _cuandoDe(String n) {
  final m = RegExp(
    r'\b(pasado\s+manana|antes\s+de\s+ayer|anteayer|anoche|ayer|hoy|'
    r'(?:la\s+)?(?:proxima|siguiente)\s+semana|(?:la\s+)?semana\s+que\s+viene|esta\s+semana|(?:en\s+)?la\s+semana|mi\s+semana|'
    r'(?:este\s+|el\s+)?(?:finde|fin\s+de\s+semana)|(?:(?:el|este|proximo)\s+)?(?:' +
        _dias +
        r')(?:\s+que\s+viene)?|el\s+\d{1,2}(?:\s+de\s+[a-z]+)?)\b',
  ).firstMatch(n);
  if (m == null) {
    // "mañana" sola; "en la mañana" es otra cosa.
    if (RegExp(r'(?<!(?:la|una)\s)\bmanana\b').hasMatch(n)) return 'mañana';
    return RegExp(r'\b(?:ahorita|ahora|esta\s+(?:tarde|noche|manana))\b')
            .hasMatch(n)
        ? 'hoy'
        : null;
  }
  final x = m[1]!;
  if (x.startsWith('pasado')) return 'pasado mañana';
  if (x.startsWith('ante')) return 'anteayer';
  if (x == 'anoche') return 'ayer';
  if (RegExp(r'proxima|siguiente|que\s+viene$').hasMatch(x) &&
      x.contains('semana')) {
    return 'la próxima semana';
  }
  if (x.contains('fin')) return 'el finde';
  if (x.contains('semana')) return 'esta semana';
  final d = RegExp(_dias).firstMatch(x);
  return d == null ? x : 'el ${d[0]}';
}

bool _pasado(String c) => c == 'ayer' || c == 'anteayer' || c.startsWith('el ');

String _horaDe(String n) {
  final m = RegExp(
    r'\ba\s+las?\s+(\d{1,2}(?::\d{2})?(?:\s*(?:am|pm))?)\b',
  ).firstMatch(n);
  return m == null ? '' : ' a las ${m[1]}';
}

String _periodoPlata(String n) {
  bool t(String re) => RegExp('\\b(?:$re)\\b').hasMatch(n);
  if (t('ayer|anoche')) return 'ayer';
  if (t('hoy|ahorita')) return 'hoy';
  if (t('semana')) return 'esta semana';
  // "más este mes que el pasado": el que se pregunta es este.
  if (t(r'mes\s+pasado') && !t(r'este\s+mes')) return 'el mes pasado';
  if (t('ano')) return 'este año';
  return 'este mes';
}
