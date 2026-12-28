/// Las palabras que distinguen un área de otra. Todo sin tildes (texto de
/// `normFecha`). Solo datos y regex: la lógica está en `separar.dart` y
/// `clasificar.dart`.
library;

const montoRe =
    r'(?:s/\.?\s*)?\d+(?:[.,]\d{1,3})*(?:\s*(?:sol(?:es)?|dolares|usd))?';

// ── Ya pasó ────────────────────────────────────────────────────────────────

/// Gasto dicho en pasado.
final reGasto = RegExp(
  r'^(?:yo\s+)?(?:ya\s+)?(?:(?:me|le|les|nos|lo|la)\s+)?(?:gaste|gastamos|pague|pagamos|compre|'
  r'compramos|yapee|plinee|deposite|transferi|done|invite|abone|gastado|gastando|desembolse|invert[ií]|adquiri|aporte\s+\d|colabore\s+con|apoye\s+con|llene\s+(?:el\s+|mi\s+|la\s+)?(?:tanque|balon|moto|carro)\s+(?:con\s+|por\s+|a\s+)?\d|'
  r'(?:puse|meti|eche|solte|bote|deje)\s+(?:unos\s+|como\s+)?(?:s/\s*)?\d+(?!.*(?:cuenta|ahorro|alcancia|bcp|bbva|interbank|yape|plin))|(?:me\s+)?(?:engancharon\s+con|sablearon|descontaron|desconto|quitaron|multaron|clavaron|robaron|sacaron)\s+(?:unos\s+)?\d|'
  r'(?:me\s+)?costo|costaron|salio\s+(?:a|en)?\s*\d+(?!.*kilos)|(?:(?:le|les)\s+)?di\s+\d+(?!\d|\s*(?:minutos?|min|horas?|vueltas))|(?:fueron|fue|son)\s+\d+(?:\s+soles)?(?=\s+(?:en|de|por)\s)|deje\s+en\s+.*\s\d+(?=\s*$)|'
  r'(?:se\s+)?me\s+(?:fueron|fue|cobraron|cobro|salio)|me\s+toco\s+pagar|'
  r'gasto\s+(?:de\s+)?(?:s/)?\s*\d)(?![a-z])',
);

/// Le entró plata.
final reIngreso = RegExp(
  r'^(?:ya\s+)?(?:(?:me|nos)\s+(?:pagaron|pago|yapearon|yapeo|plinearon|plineo|'
  r'depositaron|deposito|transfirieron|transfirio|dieron\s+\d|dio\s+\d|entro\s+\d|llego\s+\d|entraron\s+\d|ingreso\s+\d|llegaron\s+\d|devolvieron|'
  r'devolvio|mandaron\s+\d|mando\s+\d|enviaron\s+\d|envio\s+\d|regalaron\s+\d|regalo\s+\d|'
  r'cayeron|cayo|(?:llego|llegaron|entro|entraron|salio|toco|dieron|pagaron|dio)\s+(?:(?:el|la|los|las|mi|un|una)\s+)?(?:sueldo|pago|bono|quincena|gratificacion|grati|aguinaldo|cts|utilidades|deposito|reembolso|devolucion|premio|comision|adelanto|liquidacion|propina)|reembolsaron|ingresaron|ingreso\s+\d|reembolso|reintegraron|giraron|giro\s+\d|yapio|yapiaron|prestaron\s+\d|dejaron\s+\d+\s+de\s+propina|abonaron|abono|gane\s+\d)|cobre|(?:(?:le|lo|la|les|los|las)\s+)?vendi|vendimos|gane|ganamos|recibi|recibimos|facture|facturamos|recaude|junte\s+\d|(?:cayo|entro|llego|ingreso|salio)\s+(?:(?:el|la|los|las|mi|un|una)\s+)?(?:sueldo|pago|plata|dinero|bono|quincena|gratificacion|grati|aguinaldo|cts|utilidades|deposito|reembolso|devolucion|comision|adelanto|liquidacion)|'
  r'saque\s+\d+(?:\s+soles)?\s+(?:vendiendo|en\s+total|limpios?|de\s+ganancia)|ingreso\s+(?:de\s+)?(?:s/)?\s*\d)(?![a-z])|^(?:ya\s+)?hice\s+(?:unos\s+|como\s+)?(?:s/\s*)?\d+(?:[.,]\d+)?(?!\d|\s*(?:minutos?|min|horas?|km|kilometros?|series|repeticiones|reps|abdominales|flexiones|sentadillas|planchas|burpees|largos|vueltas|[a-z]+\s+de\s+(?:pecho|pierna|ejercicio)))\s*(?:soles\s+)?(?=$|en\s|con\s|de\s|haciendo\s|manejando\s|y\s|,)',
);

/// Plata que cambia de cuenta.
final reTransfer = RegExp(
  '^(?:ya\\s+)?(?:'
  '(?:pase|meti|movi|transferi|mande|deposite|pasame|pasa|puse|guarde|separe|aparte)\\s+$montoRe\\s+'
  '(?:(?:de|desde|del|a|al|en|para)\\s+)?(?:mi\\s+|la\\s+|el\\s+|mis\\s+)?.*(?:cuenta|ahorros?|bcp|interbank|bbva|'
  'scotiabank|yape|plin|efectivo|banco|billetera|alcancia)'
  '|(?:saque|retire)\\s+$montoRe\\s+(?:del?\\s+(?!ganancia)|en\\s+efectivo|para\\s|en\\s+(?:el|un|una|la)\\s+(?:agente|cajero|ventanilla|banco))|retire\\s+$montoRe\$)',
);

final reComida = RegExp(
  r'^(?:(?:hoy|ya|solo|recien|anoche|ayer|tambien)\s+|a\s+media\s+(?:manana|tarde|noche)\s+|(?:al\s+)?mediodia\s+)*(?:me\s+(?:sople|empuje|meti|clave|zampe|mande|bajee?|eche|jame|devore|avente|toco)\s+(?:un|una|unos|unas|dos|tres|medio|media|el|la|su|mi|\d|[a-z]+\s+(?:de|con)(?=\s))|(?:me\s+)?(?:pique|piquee|probe|jame|jamee|devore|merende|manye|trague|comimos|almorzamos|cenamos|desayunamos|almorse|sene|desallune|comi|desayune|almorce|cene|lonche|lonchee|merende|bebi|tome|baje\s+(?:un|una|dos|tres|\d))|'
  r'acabo\s+de\s+(?:comer|desayunar|almorzar|cenar|tomar|lonchar)|(?:de|en\s+el)\s+(?:desayuno|almuerzo|lonche|cena)\s+(?!con)|'
  r'a\s+media\s+(?:manana|tarde)\s+(?:un|una|dos|\d)|mi\s+(?:desayuno|almuerzo|cena|lonche|comida)(?:\s+de\s+hoy)?\s+(?:fue|consistio\s+en)(?:ron)?)(?![a-z])',
);

final reAgua = RegExp(
  r'\b(?:vasos?|litros?|botellas?|botellitas?|tazas?|jarras?|tomatodos?|ml|mililitros)\b.*\bagua\b|\bagua\b.*\b(?:vasos?|vasitos?|litros?|botellas?|botellitas?|tazas?|jarras?|tomatodos?)\b|\b(?:vasitos?|tragos?|litritos?)\b.*\bagua\b|^(?:tome\s+|bebi\s+)?agua\b(?:\s+\d+)?(?:\s+ml)?$|\bagua\b.*\b\d+\s*(?:ml|litros?|vasos?)\b',
);

final rePeso = RegExp(
  r'^(?:hoy\s+|ya\s+|esta\s+manana\s+|ayer\s+)*(?:(?:me\s+)?pese,?|me\s+pes[eo]\s+y\s+(?:sale|salio|marca|marco|dice|da)|peso|mi\s+peso(?:\s+es)?|(?:ya\s+)?(?:baje|subi|llegue)\s+a|(?:ahora\s+|ya\s+)*(?:estoy|ando|sigo|amaneci|voy)\s+(?:en|pesando|con)|amaneci\s+(?:en|con|pesando))\s+(?:de\s+|los\s+)?\d{2,3}(?:[.,]\d+)?(?!\d|\s*(?:soles|dolares))',
);
final reBalanza = RegExp(r'\bbalanza\b.*?\b(\d{2,3})\b');

final reSueno = RegExp(
  r'^(?:por\s+[a-z ]+?\s+(?=recien|apenas|pude|dormi))?(?:hoy\s+|anoche\s+|ya\s+|ayer\s+|solo\s+)*(?:(?:no|apenas|recien|casi|por\s+fin)\s+)*(?:(?:pude|logre|alcance\s+a)\s+dormir|dormi|no\s+dormi|no\s+pegue\s+(?:el|un)\s+ojo|pegue\s+(?:el|un)\s+ojo|jatee|jatie|jateé|tuve\s+insomnio|concilie\s+el\s+sueno|me\s+(?:acoste|dormi|eche|tumbe|tire\s+a\s+dormir|fui\s+a\s+(?:dormir|la\s+cama|acostar)|quede\s+(?:dormid[oa]|sec[oa]|jato|privad[oa])|desperte|levante|pare\s+a\s+las)|cai\s+(?:rendid[oa]|sec[oa]|muert[oa])|desperte|'
  r'(?:hice|tome|dormi|me\s+(?:tome|eche|tire|mande))\s+(?:una\s+|mi\s+)?(?:siesta|siestita|pestanita))(?![a-z])',
);

const _ejercicio =
    r'pecho|pierna|piernas|espalda|hombros?|biceps|triceps|gluteos?|abdomen|abdominales|abs|core|brazos?|'
    r'yoga|pilates|cardio|sentadillas?|lagartijas?|flexiones|planchas?|burpees?|dominadas?|pesas?|pichanga|fulbito|futbol|futsal|voley|basket|basquet|tenis|padel|fronton|crossfit|'
    r'spinning|eliptica|caminadora|trotadora|bici|bicicleta|natacion|boxeo|zumba|aerobicos?|estiramientos?|'
    r'calistenia|remo|soga|escaleras?|escaladora|jumping|karate|judo|taekwondo|jiu\s+jitsu|muay\s+thai|kickboxing|capoeira|tai\s+chi|baile|ballet|marinera|trekking|caminata|senderismo|mancuernas?|kettlebell|antebrazos?|pantorrillas?|cuadriceps|femoral|trapecio|dorsales|lumbares|tren\s+(?:superior|inferior)|patines|patinaje|surf|skate|escalada|step|trote|entrenamiento|entreno|peso\s+muerto|press|full\s+body|rutina|ejercicios?|gimnasio|gym|funcional|hiit|fondos|zancadas';

final reEjercicio = RegExp('\\b(?:$_ejercicio)\\b');

final reEntreno = RegExp(
  '^(?:hoy\\s+|ya\\s+|ayer\\s+|solo\\s+)*(?:corri|entrene|entrenamos|nade|trote|camine|caminamos|corrimos|pedalee|boxee|escale|baile\\s+\\d|patine|surfee|estire|ejercite|remé|reme|'
  'me\\s+fui\\s+(?:en\\s+bici|corriendo|caminando|a\\s+(?:correr|nadar|trotar|entrenar)|al\\s+(?:gym|gimnasio))|(?:subi|baje)\\s+(?:y\\s+baje\\s+)?(?:las\\s+)?(?:escaleras|gradas|(?:el\\s+|al\\s+)?(?:cerro|morro))|sali\\s+a\\s+(?:correr|trotar|caminar|nadar|montar|pedalear|manejar\\s+bici)|'
  'fui\\s+(?:al?|a\\s+la)\\s+(?:gym|gimnasio|gimnacio|piscina|yoga|crossfit|nadar|correr|spinning|box|entrenar)|fui\\s+a(?:l|\\s+la|\\s+mi|\\s+clase\\s+de)?\\s+(?:$_ejercicio)|'
  '(?:jugue|jugamos)\\s+(?:un\\s+)?(?:partido|futbol|pichanga|fulbito|futsal|voley|basket|basquet|tenis|padel|fronton|pelota)|'
  '(?:monte|maneje|sali\\s+en)\\s+(?:en\\s+)?(?:la\\s+)?(?:bici|bicicleta)|'
  'levante\\s+(?:pesas|\\d)|'
  '(?:hice|hicimos|termine|acabe|toco|practique|practicamos|fue\\s+dia\\s+de|meti|le\\s+di|di|salte|machuque|chanque|reventee?|destrui|trabaje|acabo\\s+de\\s+(?:terminar|hacer|acabar|completar)|me\\s+(?:tire|mande|meti|avente|eche))\\s+(?:[a-z0-9:]+\\s+){0,5}?(?:$_ejercicio)'
  ')(?![a-z])',
);

/// "press banca 3 series de 10": ejercicio sin verbo.
final reSeries = RegExp(
  r'\b\d+\s+(?:series|repeticiones|reps)\b|\b\d+\s*(?:x|por)\s*\d+\b',
);

// ── Pedidos ────────────────────────────────────────────────────────────────

final reAlarma = RegExp(
  r'^(?:y\s+)?(?:despiertame|levantame|despertarme|despertame|(?:necesito\s+|quiero\s+)?que\s+me\s+(?:despiertes|levantes|despierte|levante)|que\s+(?:me\s+)?(?:suene|toque)\s+(?:la\s+|una\s+|mi\s+)?(?:alarma|despertador)|me\s+(?:despiertas|levantas)|necesito\s+(?:despertarme|levantarme|una\s+alarma)|(?:pon(?:me|er)?|activa(?:me)?|crea(?:me)?|programa(?:me)?|toca(?:me)?|prende(?:me)?|configura(?:me)?)\s+(?:el\s+|una\s+|la\s+|mi\s+)?(?:alarma|despertador)|'
  r'alarma|despertador|quiero\s+(?:despertarme|levantarme)|'
  // "mañana me levanto a las 5:30" pide la alarma; "siempre me levanto a las 7" no.
  r'me\s+(?:despierto|levanto)(?=\s+a\s+las?\s+\d)(?!.*\b(?:siempre|normalmente|todos\s+los\s+dias)\b))(?![a-z])',
);

/// "tengo alarma para mañana": pregunta por la que hay, no pone otra.
final rePreguntaAlarma = RegExp(
  r'^(?:oye\s+|matix\s+|y\s+)*(?:(?:ya\s+)?tengo\s+(?:(?:una|alguna|la|mi)\s+)?(?:alarma|despertador)\b|a\s+que\s+hora\s+(?:suena|esta|es|puse|tengo)\s+(?:puesta\s+)?(?:(?:la|mi)\s+)?(?:alarma|despertador)\b)',
);

/// Lo que se le pide a la voz, no algo por anotar: tiene que ser toda la frase.
enum Control { repetir, bajar, subir, despacio, parar, seguir, dormir }

final _controles = {
  Control.repetir: r'(?:repite(?:lo|melo)?|que\s+(?:me\s+)?dijiste|otra\s+vez)',
  Control.bajar: r'(?:(?:habla(?:me)?\s+)?(?:un\s+poco\s+)?mas\s+(?:bajo|bajito|suave|suavecito)|baja\s+(?:la\s+voz|el\s+volumen))',
  Control.subir: r'(?:(?:habla(?:me)?\s+)?(?:un\s+poco\s+)?mas\s+(?:alto|fuerte)|sube\s+(?:la\s+voz|el\s+volumen)|no\s+te\s+escucho)',
  Control.despacio: r'(?:habla(?:me)?\s+)?(?:un\s+poco\s+)?mas\s+(?:despacio|lento)',
  Control.parar: r'(?:para|parale|callate|silencio|(?:ya\s+)?basta)',
  Control.seguir: r'(?:sigue|continua)',
  Control.dormir: r'(?:me\s+duermo|me\s+voy\s+a\s+(?:dormir|acostar))',
}.map(
  (k, v) => MapEntry(
    k,
    RegExp('^(?:(?:oye|matix|ya|a\\s+ver|chau)[,\\s]+)*$v(?:[,\\s]+(?:eso|matix|porfa|por\\s+favor|pe|causa|nomas))*[.!?\\s]*\$'),
  ),
);

Control? controlDicho(String n) {
  final s = n.replaceAll(RegExp(r'[¿¡]'), '').trim();
  for (final e in _controles.entries) {
    if (e.value.hasMatch(s)) return e.key;
  }
  return null;
}

final reRecordar = RegExp(
  r'^(?:recuerdame|avisame|recuerda)(?:\s+(?:que|de|para))?(?![a-z])\s*',
);

/// "tengo que", "hay que"... lo que sigue es una tarea.
final reDeber = RegExp(
  r'^(?:(?:(?:tambien|ahora|luego|aun|todavia|ya|solo)\s+)*(?:tengo|tenemos|tendria|tendre)\s+(?:que|q)|hay\s+que|debo(?:\s+de)?|deberia|(?:ahora|luego|tambien|despues)\s+(?:me\s+toca|toca|debo|voy\s+a|quiero|necesito)|'
  r'me\s+(?:faltan?|toca|queda|quedan\s+pendientes?)(?:\s+por)?|necesito|necesitamos|quiero|quisiera|voy\s+a|vamos\s+a|'
  r'me\s+comprometi\s+a|quede\s+en|quedamos\s+en|prometi|(?:le|les)\s+prometi\s+(?:a\s+(?:mi\s+|la\s+|el\s+)?[a-z]+\s+)?(?:que\s+)?|hace\s+falta|urge|toca|a\s+ver\s+si|falta|a(?=\s+[a-z]+[aei]r\b))(?![a-z])\s*',
);

/// "agrega a mis tareas", "ponme como pendiente", "crea la tarea".
final reCreaTarea = RegExp(
  // "la tarea de inglés es para el lunes" es la tarea, no un pedido.
  r'^(?!(?:la|una|mi)\s+tareas?\s+de\s+(?![a-z]*[aei]r(?:me|lo|la|le|se)?(?![a-z])))(?:(?:crea|creame|crear|agrega|agregame|agregar|anade|anademe|pon|ponme|anota|anotame|apunta|apuntame|nueva|nuevo|mete|sumame)\s+)?'
  r'(?:(?:como\s+|en\s+|a\s+)?(?:(?:una|la|un|el|mis?|los)\s+)?(?:nueva\s+)?(?:tareas?|pendientes?)(?:\s*:|\s+(?:de|que|para))?'
  r'|(?:una|otra)\s+(?:de|para)(?=\s+[a-z]+[aei]r(?:me|lo|la|le|se|les|los|las)?\b))(?![a-z])\s*:?\s*',
);

final reAgendar = RegExp(
  r'^(?:(?:pon|ponle|ponme|mete|agrega)\s+a\s+(?:mi|la)\s+(?:agenda|calendario)|agendame|agenda|agendar|programame|programa|pon(?:me)?\s+en\s+(?:mi|la|el)\s+(?:agenda|calendario)|'
  r'anota(?:me)?\s+en\s+(?:mi|la|el)\s+(?:agenda|calendario)|(?:crea|creame|nuevo)\s+(?:un\s+)?evento(?:\s+de)?)(?![a-z])\s*:?\s*(?:que\s+)?(?:tengo\s+)?',
);

final reAnotar = RegExp(
  r'^(?!anotar\s+a\s+(?:mi|la)\s+(?!lista|agenda))(?:anotame|anota|anotar|apuntame|apunta|apuntar|registra|registrame|agregame|agrega|agregar|ponme|pon|guarda|guardame|escribe|suma|sumame|anade)(?![a-z])\s*:?\s*'
  r'(?:(?:que|esto|eso|(?:dos|tres|cuatro|varias|unas|\d)\s+cosas?)\s*:?\s+)?',
);

final reApunte = RegExp(
  r'^(?:(?:anota(?:me)?|apunta(?:me)?|guarda(?:me)?|toma|escribe)\s+)?(?:(?:una?|esta|este|la|mi)\s+)?(?:nueva\s+)?(?:apunte|nota|idea|dato)(?![a-z])\s*(?::|,|de\s+que\s+|que\s+)?\s*',
);

final reOrden = RegExp(
  // Borrar fotos o correos es algo por hacer fuera de Matix.
  r'^(?!(?:borrar|eliminar|editar|actualizar)\s+(?:(?:las|los|mis|unas|unos|el|la|mi)\s+)?(?:fotos?|videos?|archivos?|apps?|aplicaci\w+|correos?|mensajes?|chats?|contactos?|historial|cache|cuenta|cv|curriculum|portafolio|perfil|compu|laptop|windows)(?![a-z]))(?:'
  r'(?:me\s+equivoque\b(?=.*\d)|no\s+suenes|(?:saca|quita|borra)\s+de\s+(?:mi|la)\s+lista|ya\s+quedo|ya\s+esta\s+(?:list[oa]|hech[oa])|deja(?=\s+(?:lo|la|el|mi)\s.*\s(?:para|a)\s)|(?:suspender|suspende|anular|anula)\s+(?:la|el|mi)|corrige|corrigelo|corrigela|arregla\s+el\s+(?:gasto|monto)|(?:posterga|pospon|adelanta|mueve|cambia|pasa|completa|marca|corre)me(?!\s+\d)|modifica|edita|actualiza\s+(?:la|el)|apaga\s+(?:la\s+|mi\s+)?alarma|desactiva|(?:dale|dalo|doy|da)\s+por\s+(?:hech[oa]|terminad[oa])|ya\s+no\s+(?:va|voy|hay|vamos|sera|es)|olvida\s+(?:la|el|lo)|deshaz|descarta|borra|borrar|borrame|elimina|eliminar|cancela|cancelame|quita|quitame|tacha|completa|marca|desmarca|reabre|restaura|recupera|posterga|pospon|aplaza|reprograma|mueve|muevela|muevelo|muevelas|borralo|borrala|eliminalo|cancelalo|adelanta|atrasa)(?![a-z])'
  r'|(?:pasa|cambia|corre)\s+(?:lo|la|el|mi)\s|saca\s+(?:lo|la|el|mi)\s+(?:de\s|tarea|cita|reunion|evento|clase|recordatorio|gasto)'
  r'|(?:mover|pasar|cambiar|postergar|reprogramar|cancelar)\s+(?:la|el|mi)\s+(?:cita|reunion|clase|tarea|evento|recordatorio)\b'
  r'|ya\s+(?:complete|termine|acabe|hice|entregue|llame|mande|envie|lave|limpie|saque|recogi|revise|arregle|lei|estudie|reserve)\b'
  r')',
);

/// "ya pagué la luz, táchala", "la clase cámbiala a las 7".
final reOrdenAlFinal = RegExp(
  r'\b(?:tachala|tachalo|borrala|borralo|marcala|marcalo|eliminala|eliminalo|cambiala|cambialo|muevela|muevelo|pasala|pasalo|cancelala|cancelalo|sacala|sacalo|actualizala|actualizalo|corrigela|corrigelo|pasamela|pasamelo|se\s+(?:corrio|movio|paso|postergo|cancelo|suspendio|adelanto|reprogramo)\s+(?:para|al|a)|quitala|quitalo|reprogramala|reprogramalo|reabrela|reabrelo|posponla|posponlo|arreglalo|arreglala|(?:cambia|actualiza|corrige|mueve)le\s+la\s+(?:hora|fecha))\b',
);

final rePregunta = RegExp(
  r'^(?:[¿?]\s*)?(?:y\s+)?(?:'
  r'cuant[oa]s?|cuando|cual|cuales|quien|quienes|donde|como\s+(?!yo)|a\s+que|en\s+que|para\s+que|de\s+que|por\s+que|'
  r'que\s+(?!el\b|la\b|los\b|las\b|un\b|una\b|mi\b|tengo\s+que\b(?!\s+hacer\b)|hay\s+que\b|puedes\b|vuelva\b|buen|bien|lindo|chevere|rico|feo|tal\s+estas)|'
  r'(?:dime|dame|muestrame|ensename|cuentame(?!\s+(?:un|otro)\s+(?:chiste|cuento))|quiero\s+(?:saber|ver(?!\s+(?:(?:la|el|una?|al|a)\s+)?(?:pelicula|serie|partido|final|concierto|obra|novela|capitulo|doctor|medico|dentista)))|me\s+dices|sabes)\s+|'
  r'(?:tengo|hay)\s+(?:algo|clases?\s+(?:hoy|manana)$|tiempo|espacio|hueco|pendientes$)|(?:tengo|hay)\s+(?:tareas|pendientes|cosas)\s+(?:vencid|atrasad|pendient|para\s+(?:hoy|manana))[a-z]*$|va\s+a\s+(?:llover|hacer)|llueve|'
  r'(?:estoy|estare)\s+(?:libre|ocupad)|mis\s+(?:tareas|pendientes|gastos|metas|eventos)|mi\s+(?:agenda|saldo|balance|dia)(?:\s|$)|'
  r'(?:me|nos)\s+alcanza|se\s+me\s+(?:cruza|cruzan|junta|juntan)|he\s+(?:dormido|gastado|entrenado|comido|ahorrado|tomado|bajado|subido)\b|(?:ya\s+)?(?:pague|gaste|entrene|cobre)\s+.*\bo\s+no$|(?:hay|tengo|queda|quedan)\s+(?:algun|alguna|alguien)|puedo\s+(?:gastar|comprar(?:me)?)|llego\s+a\s+fin\s+de\s+mes|(?:lista|listame|resumen|resumeme)\b|convierte|calcula|\d+\s*(?:mas|menos|por|entre|x)\s*\d+$)',
);

final reCharla = RegExp(
  r'^(?:hola|holi|buen[oa]s?\s+(?:dias|tardes|noches)|buenas|buen\s+dia|gracias|muchas\s+gracias|mil\s+gracias|(?:bacan|chevere|buenazo|excelente|genial|perfecto)\s+(?:te\s+pasaste|gracias|matix)|te\s+pasaste|jaja|jeje|(?:ya\s+|bueno\s+|ok\s+)?(?:chau|chao|adios|bye)|nos\s+vemos(?:\s+(?:luego|pronto|manana|despues))?$|(?:eres|sos)\s+(?:lo|un|una|el|la|muy|bien)|(?:hoy\s+)?no\s+(?:trabajo|estudio|hay\s+(?:clases|trabajo))|(?:cuentame|dime)\s+(?:un|otro|algun)\s+(?:chiste|cuento)|1000\s+gracias|(?:buenazo|excelente|bacan|chevere|crack|maestro)$|hasta\s+(?:manana|luego)|que\s+(?:buen|bien|lindo|chevere|rico|feo|tal)|como\s+(?:estas|te\s+va|vas\b$|andas)|'
  r'(?:anoche\s+|ayer\s+)?(?:sone|me\s+sone)\s+(?:que|con|feo|bonito|algo)|que\s+puedes\s+hacer|(?:en\s+)?que\s+me\s+(?:puedes\s+)?ayudas?|ayuda$|quien\s+eres|ok$|okey$|dale$|listo$|perfecto$|genial$|'
  r'(?:hoy\s+|ya\s+|me\s+|no\s+)*(?:estoy|ando|siento|siento\s+que|me\s+siento|estuve)\s+(?:muy\s+|re\s+|super\s+|medio\s+|bien\s+|un\s+poco\s+|tan\s+|mas\s+)*(?!en\b|con\b|de\b|por\b|a\b|libre|ocupad|pesando)[a-z]+|'
  r'tengo\s+(?:mucho\s+|mucha\s+|un\s+)?(?:dolor|sueno|hambre|sed|frio|calor|miedo|pereza|flojera|ganas|pena|estres|ansiedad|fiebre|gripe)|'
  r'(?:hoy\s+)?no\s+(?:desayune|almorce|cene|comi|dormi\s+nada|entrene|gaste|puedo|quiero|tengo\s+ganas)|me\s+duele|fue\s+un\s+(?:dia|mal)|(?:que\s+)?(?:mal|feo|triste|bonito)\s+dia|te\s+(?:quiero|extrane))(?![a-z])',
);

// ── Planes ─────────────────────────────────────────────────────────────────

const _persona =
    r'dentista|doctora?|medico|oculista|oftalmolog[oa]|cardiolog[oa]|dermatolog[oa]|traumatolog[oa]|psicolog[oa]|pediatra|'
    r'ginecolog[oa]|nutricionista|odontolog[oa]|neurolog[oa]|urolog[oa]|otorrino|fisioterapeuta|psiquiatra|gastroenterolog[oa]|endocrinolog[oa]|podolog[oa]|ortodoncista';
final reEspecialista = RegExp('\\b(?:$_persona)\\b');

/// Sustantivos que por sí solos son una cita, clase o salida.
final reSustEvento = RegExp(
  '^(?:(?:la|el|un|una|mi|mis|otra|otro|primera?|segunda|ultima|gran)\\s+)*(?:$_persona|cita|citas|reunion|reu|junta|clase|clases|examen|examenes|parcial|final|practica|practicas|exposicion|sustentacion|'
  'almuerzo|cena|desayuno|lonche|cafe|cafecito|chelas?|cumple|cumpleanos|aniversario|fiesta|parrilla(?=\\s+(?:donde|en|con|de|el)\\s)|matrimonio|boda|bautizo|graduacion|baby\\s+shower|quinceanero|'
  'partido|partidito|pichanga|fulbito|torneo|campeonato|concierto|obra|cine|teatro|pelicula|viaje|vuelo|paseo|excursion|campamento|misa|velorio|entierro|retiro|'
  'entrevista|audiencia|charla|conferencia|taller|curso|seminario|webinar|congreso|capacitacion|induccion|ensayo|sesion|terapia|control|chequeo|analisis|resonancia|ecografia|radiografia|operacion|cirugia|vacuna|'
  'turno|visita|llamada|videollamada|zoom|meet|simulacro|actuacion|feriado|parrillada|asado|polleria|reencuentro|intercambio|entrega|asesoria|tutoria|mentoria|feria|marcha|asamblea|votacion|elecciones|'
  'gym|gimnasio|yoga|natacion|entrenamiento|entreno|spinning|crossfit|futbol|peluqueria|barberia|masaje|spa|manicure|veterinario|checkup|mudanza|evento|programa|show|festival|kermesse|bingo|brindis|despedida|bienvenida|presentacion|repaso|cambio|semifinal|estreno|inauguracion|compromiso|carrera|maraton|guardia|tramite|firma|cierre|lanzamiento|demo|daily|standup|kickoff|sustentaciones|pedida|bajada|tono|entrebista|interconsulta|consulta|ecografias?|endodoncia|limpieza\\s+dental|corte\\s+de\\s+(?:pelo|cabello)|navidad|nochebuena|ano\\s+nuevo|quincea?nos|velada|convivencia|juerga|previa)(?![a-z])',
);

/// Verbos en presente que anuncian un plan.
final rePlanPresente = RegExp(
  r'^(?:(?:me\s+(?:mudo|caso|graduo|espera|esperan|voy\s+de\s+viaje)|nos\s+(?:mudamos|casamos)|viajo|vuelo|salgo\s+de\s+viaje|nos\s+(?:juntamos|vemos|reunimos|encontramos)|me\s+(?:junto|veo|reuno|encuentro)|quede\s+(?:con|en)|quedamos|'
  r'ceno|almuerzo\s+con|desayuno\s+con|entro\s+a\s+(?:trabajar|clases?)|empiezo|empezamos|empieza|arranca|viene|vienen|llega|llegan|expongo|sustento|juega|jugamos|juego|se\s+casa|hay|toca|es|son|sera|(?:estoy|estare|estamos)\s+de\s+(?:guardia|viaje|turno|vacaciones|servicio)|me\s+(?:sacan|operan|hacen|atienden|ponen|entrevistan|dieron\s+(?:cita|turno))|(?:nos|la|lo|las|los)\s+(?:pasamos|celebramos|festejamos)|sale\s+(?:mi|el)\s+(?:vuelo|bus|avion))(?![a-z]))',
);

final reTengo = RegExp(
  r'^(?:(?:tambien|ya|luego|ahi)\s+)*(?:tengo|tenemos|me\s+toca|nos\s+toca|hay|toca|habra)\s+(?!que\b|q\b)',
);

/// Presente que es tarea: "entrego el informe".
final reTareaPresente = RegExp(
  r'^(?:entrego|mando|pago|vence|vencen|se\s+vence|envio|devuelvo|recojo|compro|llevo|presento|caduca|se\s+me\s+(?:acabo|termino|malogro|rompio|vence))(?![a-z])',
);

/// Acciones comunes en infinitivo: bastan para separar aunque no haya "y".
const _verbos =
    'comprar|pagar|llamar|mandar|enviar|recoger|llevar|traer|hacer|ir|ver|lavar|limpiar|barrer|trapear|planchar|cocinar|preparar|sacar|botar|cambiar|arreglar|reparar|pintar|cortar|regar|ordenar|'
    'estudiar|leer|repasar|escribir|terminar|acabar|avanzar|entregar|subir|bajar|descargar|imprimir|escanear|firmar|renovar|recargar|cancelar|cobrar|devolver|prestar|pedir|preguntar|avisar|confirmar|revisar|corregir|'
    'buscar|cotizar|reservar|agendar|separar|inscribir|matricular|registrar|actualizar|instalar|desinstalar|configurar|probar|vender|publicar|grabar|editar|disenar|programar|visitar|acompanar|pasar|dejar|poner|quitar|guardar|'
    'tomar|comer|desayunar|almorzar|cenar|descansar|dormir|banar|pasear|alimentar|vacunar|entrenar|correr|nadar|caminar|meditar|practicar|ensayar|conseguir|averiguar|consultar|coordinar|organizar|planear|planificar|armar|desarmar|montar|'
    'empacar|desempacar|envolver|regalar|invitar|felicitar|saludar|contestar|responder|escuchar|ahorrar|depositar|transferir|yapear|plinear|retirar|calcular|contar|medir|pesar|cargar|prender|apagar|encender|cerrar|abrir|colgar|tender|doblar|secar|coser|'
    'tramitar|legalizar|solicitar|presentar|exponer|sustentar|investigar|resumir|resolver|completar|decidir|elegir|escoger|hablar|conversar|negociar|contratar|despedir|recordar|agradecer|disculpar|descongelar|congelar|hornear|desinfectar|fumigar|podar|sembrar|'
    'mover|trasladar|recuperar|recibir|rendir|dar|marcar|postular|aplicar|bloquear|activar|desactivar|formatear|respaldar|lijar|taladrar|soldar|cambiar|cuidar|salir|volver|regresar|repartir|verificar|chequear|adelantar|empezar|iniciar|rellenar|llenar|vaciar|tapar|destapar|fotocopiar|sellar|notariar|reclamar|denunciar|quedar|anotar|agregar|juntar|reunir|aprender|crear|dibujar|maquetar|archivar|redactar|traducir|facturar|liquidar|declarar|conectar|sincronizar|limpiarle';

final reInfFuerte = RegExp(
  '^(?:$_verbos)(?:me|lo|la|le|se|les|los|las|nos|selo|sela|melo|mela|selos|selas)?(?![a-z])',
);

const _noVerbos =
    'charla|carla|perla|burla|escuela|ayer|lugar|celular|hogar|taller|alquiler|mujer|azucar|familiar|escolar|particular|titular|popular|auxiliar|similar|solar|lunar|pilar|collar|placer|poder|deber|bar|par|mar|militar|regular|polar|dolar|'
    'cualquier|primer|tercer|super|uber|poder|cancer|lider|mayor|circular|tutelar|oscar|omar|baltazar|cesar|edgar|javier|walter|esther|ester|roger|peter|alexander|jennifer|heber|elmer|wilmer|vladimir|kadir|casir|elixir|souvenir|porvenir|cuter|scanner|sticker|router|poster|poker|twitter|flyer|trailer|sueter|dealer|counter|master|after|baby|dr';
/// "archiva los recibos", "paga la luz": una acción mandada a uno mismo.
bool esImperativo(String n) {
  final m = RegExp(
    r'^([a-z]+?)(?:(?:me|le|les|lo|la|los|las)(?=\s)|(?=\s+(?:el|la|los|las|a|al|mi|mis|un|una)\s))',
  ).firstMatch(n);
  if (m == null || reSustEvento.hasMatch(n)) return false;
  final v = m[1]!;
  return RegExp(r'[aei]$').hasMatch(v) &&
          RegExp('^(?:$_verbos)\$').hasMatch('${v}r') ||
      const {
        'pide', 'consigue', 'devuelve', 'envuelve', 'recuerda', 'cuelga', //
        'riega', 'cierra', 'enciende', 'mide', 'cuenta',
      }.contains(v);
}

final reInfDebil = RegExp(
  '^(?!(?:$_noVerbos)(?![a-z]))[a-z]{2,}[aei]r(?:me|lo|la|le|se|les|los|las|nos|selo|sela|melo|mela)?(?![a-z])',
);

final reSustGasto = RegExp(
  r'^(?:taxi|uber|didi|cabify|pasajes?|almuerzo|menu|cena|desayuno|cafe|gaseosa|agua|pan|mercado|gasolina|combustible|luz|internet|recarga|copias|farmacia|estacionamiento|peaje|cochera|helado|galletas|propina|snacks?|micro|bus|combi|mototaxi|corte|cine|entradas?|canchita|popcorn|emoliente|chicle|caramelos?|chocolate|cerveza|cervezas|chelas?|piqueo|gas|balon\s+de\s+gas|renta|alquiler|pension|cuota|matricula|celular|cable|netflix|spotify|pasaje|parqueo|peluquer[oai]a?|barber[oi]a?|lavanderia|zapatero|cuadernos?|utiles|pastillas?|medicinas?|vitaminas?|jabon|champu|detergente|flores|regalo|torta|pollo|pizza|hamburguesa|chifa|ceviche|cigarros?|vino|trago|empanadas?|sanguche|jugo|fruta|verduras?|carne|pescado|huevos|leche|arroz|azucar|aceite)\b',
);

/// Comidas y bebidas por su nombre: bastan cuando no hay plata ni planes.
const _alimentos =
    r'pan|panes|pancito|huevos?|huevito|arroz|arros|pollo|lentejas?|avena|yogurt|yogur|granola|manzanas?|platanos?|naranjas?|mandarinas?|uvas|papaya|sandia|pina|fresas?|palta|queso|jamon|leche|cafe|cafecito|te|jugo|ensalada|sopa|caldo|'
    r'tallarin(?:es)?|fideos|pasta|spaghetti|pizza|hamburguesas?|ceviche|cebiche|lomo|causa|aji|carne|bistec|pescado|atun|papas?|camote|choclo|yuca|galletas?|torta|keke|queque|postre|mazamorra|empanadas?|sanguche|sanguchito|sandwich|butifarra|'
    r'almendras|nueces|pecanas|mani|quinua|kiwicha|maca|cereal|barrita|proteina|batido|helado|chocolate|chifa|chaufa|anticuchos?|tamal(?:es)?|humitas?|frejoles|frijoles|menestra|garbanzos|pallares|pavo|panetone|paneton|brownie|gelatina|frutas?|'
    r'chicharron|chicharrones|salchipapas?|pollo\s+a\s+la\s+brasa|broaster|alitas|nuggets|tacos?|burrito|sushi|makis?|ramen|wantan|sopa|sancochado|seco|cabrito|carapulcra|olluquito|olluco|cau\s+cau|tacu\s+tacu|juane|tacacho|cecina|rocoto|'
    r'adobo|escabeche|chupe|parihuela|jalea|arroz\s+con\s+leche|picarones|churros?|alfajor(?:es)?|turron|donas?|pancakes?|panqueques|waffles?|tostadas?|mantequilla|mermelada|miel|croissant|bizcocho|durazno|pera|mango|melon|maracuya|chirimoya|'
    r'lucuma|granadilla|arandanos|zanahoria|brocoli|espinaca|tomate|pepino|lechuga|pure|guiso|estofado|milanesa|chuleta|cerdo|chancho|cuy|pato|salmon|trucha|bonito|jurel|camarones|langostinos|mariscos|conchas|hot\s*dog|salchicha|chorizo|tortilla|'
    r'gaseosa|limonada|chicha|emoliente|cocoa|smoothie|cerveza|vino|canchita|cancha|chizitos|papitas|snack|menu|lasana|crema|locro|shambar|patasca|mondonguito|aguadito|sudado|tiradito|saltado|mote|habas|arvejas|soya|tofu|lonche|rebanadas?';
final reAlimento = RegExp('\\b(?:$_alimentos)\\b');
final _relleno = RegExp(
  '\\b(?:$_alimentos|un|una|unos|unas|dos|tres|cuatro|medio|media|cuarto|con|de|del|a|la|el|al|y|poco|poca|mucho|mucha|sin|solo|hoy|ayer|anoche|para|en|su|mi|mis|\\d+|porcion|plato|taza|vaso|tazon|pedazos?|trozos?|frit[oa]s?|sancochad[oa]s?|cocid[oa]s?|asad[oa]s?|integral(?:es)?|verde|negro|blanco|grande|chic[oa]|manana|tarde|noche|mediodia|desayuno|desayune|almuerzo|cena|lonche|comida)\\b',
);

/// "cociné un estofado", "preparé una ensalada".
bool cocino(String n) =>
    RegExp(r'^(?:cocine|prepare|me\s+prepare|me\s+hice)\s').hasMatch(n) &&
    reAlimento.hasMatch(n);

/// ¿Es solo una lista de comida? "lentejas con arroz y huevo frito".
bool soloComida(String n) =>
    reAlimento.hasMatch(n) &&
    n.replaceAll(_relleno, ' ').replaceAll(RegExp(r'[^a-z]'), '').length <= 9;

/// "que saque la ropa" → "sacar la ropa".
const verbosQue = <String, String>{
  'saque': 'sacar',
  'lave': 'lavar',
  'compre': 'comprar',
  'llame': 'llamar',
  'pague': 'pagar',
  'recoja': 'recoger',
  'lleve': 'llevar',
  'haga': 'hacer',
  'vaya': 'ir',
  'traiga': 'traer',
  'mande': 'mandar',
  'envie': 'enviar',
  'revise': 'revisar',
  'tome': 'tomar',
  'riegue': 'regar',
  'limpie': 'limpiar',
  'estudie': 'estudiar',
  'termine': 'terminar',
  'pida': 'pedir',
  'busque': 'buscar',
  'deje': 'dejar',
  'ponga': 'poner',
  'apague': 'apagar',
  'cierre': 'cerrar',
  'prepare': 'preparar',
  'devuelva': 'devolver',
  'cobre': 'cobrar',
  'renueve': 'renovar',
  'imprima': 'imprimir',
  'escriba': 'escribir',
  'hable': 'hablar',
  'pase': 'pasar',
  'cocine': 'cocinar',
  'entregue': 'entregar',
  'lea': 'leer',
  'practique': 'practicar',
  'cambie': 'cambiar',
  'arregle': 'arreglar',
  'agende': 'agendar',
  'reserve': 'reservar',
  'responda': 'responder',
  'conteste': 'contestar',
  'avise': 'avisar',
  'bote': 'botar',
  'barra': 'barrer',
  'planche': 'planchar',
  'repase': 'repasar',
  'firme': 'firmar',
  'cancele': 'cancelar',
  'recargue': 'recargar',
  'retire': 'retirar',
  'suba': 'subir',
  'baje': 'bajar',
  'vea': 'ver',
  'visite': 'visitar',
};

/// "que le compre pan" → "comprarle pan". Sin ese comienzo, igual.
String sinSubjuntivo(String s) => s.replaceFirstMapped(
  RegExp(
    '^(?:(que\\s+)|)(?!deje\\s+de\\s)(?:(me|le|les|lo|la|los|las|nos)\\s+)?(${verbosQue.keys.join('|')})(?![a-záéíóúñ])',
    caseSensitive: false,
  ),
  (m) {
    final p = m[2]?.toLowerCase() ?? '';
    return '${verbosQue[m[3]!.toLowerCase()]}${p == 'me' || p == 'nos' ? '' : p}';
  },
);

/// "recuérdame que saque la ropa".
final reConQue = RegExp(
  '\\bque\\s+(?:(?:me|le|les|lo|la|los|las|nos)\\s+)?(?:${verbosQue.keys.join('|')})\\b',
);
