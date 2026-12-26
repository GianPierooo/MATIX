/// Qué clase de asunto es algo por hacer: decide qué vale la pena preguntar.
/// Primero manda el verbo ("pagar la cuota de la mudanza" es un pago) y si no
/// dice nada claro, las palabras. Puro.
library;

import '../../../core/comandos/fechas_es.dart' show normFecha;
import '../entender/cosa.dart' show TipoCosa;

enum Asunto {
  tramite('trámite', 'trámites'),
  entrega('entrega', 'entregas'),
  reunion('reunión', 'reuniones'),
  compra('compra', 'compras'),
  pago('pago', 'pagos'),
  llamada('llamada', 'llamadas'),
  viaje('viaje', 'viajes'),
  grande('proyecto grande', 'proyectos grandes'),
  general('tarea', 'tareas sueltas');

  const Asunto(this.nombre, this.plural);
  final String nombre;
  final String plural;

  static Asunto de(String? s) =>
      values.where((a) => a.name == s).firstOrNull ?? general;
}

const _papel =
    r'(?:dni|brevete|pasaporte|ruc|licencia|certificados?|partida|antecedentes|visa|carnet|carne|constancia|permiso|clave\s+sol|titulo|diploma|bachiller|duplicado|soat|poder|copia\s+literal|record|ficha|sis|essalud|seguro|afp|beca|revision\s+tecnica|firma\s+digital|libreta|residencia|declaracion\s+jurada|resolucion|expediente|reclamo|denuncia|traspaso|hoja\s+de\s+reclamacion)';

/// Papeles que mandan aunque no vayan al inicio.
const _documento =
    r'(?:dni|brevete|pasaporte|ruc|antecedentes|libreta\s+(?:militar|electoral)|declaracion\s+jurada|predial|carnet?\s+de|papeleo|tramite|matricula|partida\s+de\s+nacimiento|licencia\s+de|certificado\s+de|soat|visa|constancia\s+de|clave\s+sol)';
const _oficina =
    r'(?:reniec|sunat|sunarp|sat|migraciones|municipalidad|muni|notaria|notario|ministerio|comisaria|embajada|consulado|indecopi|essalud|poder\s+judicial|registros\s+publicos|ugel|onpe|mtc|touring|secretaria|mesa\s+de\s+partes|osiptel|sunedu)';

const _trabajo =
    r'(?:diapos|expo|informe|ensayo|monografia|exposicion|presentacion|diapositivas|slides|ppt|examen(?:es)?|parcial(?:es)?|final(?:es)?|practica|sustentacion|avance|entregable|trabajo\s+(?:final|grupal|de)|tarea\s+de|tarea\s+del|laboratorio|resumen|maqueta|poster|articulo|paper|caso|cuestionario|control\s+de\s+lectura|quiz|propuesta|reporte|cotizacion|balance|planilla|declaracion|portafolio|proyecto\s+final|guion|capitulo|borrador|plano|entrega)';

final _verbos = <(Asunto, RegExp)>[
  (
    Asunto.pago,
    RegExp(
      r'^(?:pagar(?:le|les|la|lo)?|cancelar\s+(?:la|el|las|los|mi)\s+(?:cuota|recibo|deuda|tarjeta|letra|mensualidad|pension|alquiler|factura|prestamo)s?|depositar(?:le|les)?|transferir(?:le|les)?|abonar(?:le)?|yapear(?:le|les)?|plinear(?:le)?|amortizar|devolver(?:le|les)?\s+(?:la\s+plata|el\s+dinero|(?:los\s+|las\s+)?\d)|girar(?:le)?|recargar)\b',
    ),
  ),
  (
    Asunto.llamada,
    RegExp(
      r'^(?:(?:re)?llamar(?:le|les|lo|la|los|las)?|telefonear|marcar(?:le|les)|escribir(?:le|les)|responder(?:le|les)|contestar(?:le|les)|avisar(?:le|les)|saludar|timbrar(?:le|les)?|textear(?:le)?|devolver(?:le|les)?\s+la\s+llamada|felicitar(?:lo|la)?|(?:wasapear|whatsappear|wasapiar|telefonear)(?:le|les|lo|la)?|preguntar(?:le|les)|(?:mandar|enviar|dejar)(?:le|les)?\s+(?:un\s+|el\s+|una\s+)?(?:mensajes?|msj|correo|mail|whatsapp|wsp|wasap|audio|nota\s+de\s+voz)|(?:responder|contestar|escribir)\s+(?:al|a|el|los|un)\s)',
    ),
  ),
  (
    Asunto.viaje,
    RegExp(
      '^(?:viajar|(?:ir|irme|irnos|escaparme|escaparnos|salir|subir|bajar|volver|regresar)\\s+(?:(?:unos|un\\s+par\\s+de)\\s+dias\\s+)?(?:a|para|hasta|por)\\s+$_destino|conocer\\s+$_destino|(?:sacar|comprar)\\s+(?:el\\s+|los\\s+|mis?\\s+)?pasajes?|(?:planear|organizar)\\s+(?:la\\s+ida|el\\s+viaje|mi\\s+viaje|las\\s+vacaciones|la\\s+escapada)|(?:escaparme|irme|irnos)\\s+(?:unos|un\\s+par\\s+de)\\s+dias|(?:ir|irme|irnos|salir)\\s+de\\s+viaje|'
      r'ir\s+de\s+(?:viaje|campamento)|hacer\s+(?:la\s+|mi\s+|las\s+)?maletas?|alistar\s+(?:la\s+|mi\s+|las\s+)?(?:maletas?|mochila)|volar\s+a|acampar)\b',
    ),
  ),
  (
    Asunto.tramite,
    RegExp(
      '^(?:tramitar|legalizar|apostillar|empadronar(?:me)?|inscribir(?:me)?|matricular(?:me)?|(?:hacer|terminar|iniciar|empezar|ver)\\s+(?:el\\s+|un\\s+|los\\s+|mis\\s+|unos\\s+)?(?:tramites?|papeleo)|'
      '(?:renovar|canjear|tramitar|sacar|solicitar|pedir|recoger|gestionar|actualizar|presentar|obtener|conseguir|hacer|cambiar|poner|registrar|corregir|llevar|regularizar)\\s+(?:[a-z]+\\s+){0,3}?$_papel(?![a-z])|'
      'ir\\s+(?:a|al|donde)\\s+(?:la\\s+|el\\s+)?$_oficina|registrar\\s+(?:la\\s+|mi\\s+)?marca|afiliar(?:me)?|dar\\s+de\\s+baja|abrir\\s+(?:una\\s+|mi\\s+)?cuenta)\\b',
    ),
  ),
  (
    Asunto.entrega,
    RegExp(
      '^(?:entregar(?:le)?|exponer|sustentar|rendir|dar\\s+(?:el\\s+|mi\\s+|un\\s+)?(?:examen|parcial|final)|presentar|subir\\s+(?:el\\s+|la\\s+|mi\\s+|los\\s+|las\\s+|mis\\s+)?(?:.*\\s(?:a\\s+la\\s+plataforma|al\\s+aula(?:\\s+virtual)?|al\\s+(?:blackboard|canvas|moodle|classroom|campus))|portafolio|video|avance|trabajo|tarea|informe|notas)|estudiar\\s+(?:para|el|la|los)|repasar\\s|'
      '(?:preparar|hacer|terminar|acabar|avanzar|redactar|escribir|enviar|mandar(?:le)?|armar|corregir|completar|resolver|practicar|desarrollar|pulir|revisar|imprimir|grabar)\\s+(?:[a-z]+\\s+){0,2}?$_trabajo(?![a-z]))',
    ),
  ),
  (
    Asunto.grande,
    RegExp(
      r'^(?:lanzar|emprender|fundar|aprender(?!\s+de\s+memoria)|dominar|mudar(?:me|nos)|organizar(?!\s+(?:mi|el|la|los|las)\s+(?:cuarto|escritorio|ropa|closet|cocina|cajones?|archivos|mochila|fotos|correo|sala|armario|ropero|semana|dia))|planear|planificar(?!\s+(?:mi|la)\s+semana)|montar(?!\s+bici)|construir|remodelar|renovar\s+(?:mi|la)\s+(?:casa|cocina|sala)|(?:abrir|crear|armar|empezar|iniciar|poner|sacar\s+adelante|formalizar)\s+(?:mi|un|una|el|la)\s+(?:propi[oa]\s+)?(?:pequen[oa]\s+)?(?:negocio|empresa|tienda|marca|canal|pagina|web|app|aplicacion|podcast|blog|restaurante|cafeteria|emprendimiento|curso|local|estudio|proyecto|portafolio|huerto|huerta|taller|startup)|'
      r'(?:hacer|escribir|terminar|acabar|avanzar|empezar|sacar|sustentar)\s+(?:[a-z]+\s+){0,2}?(?:tesis|libro|novela|app|aplicacion|pagina\s+web|web|maestria|carrera|videojuego|documental|mudanza|remodelacion)\b|(?:bajar|perder)\s+(?:de\s+peso|\d+\s+kilos)|cambiar(?:me)?\s+de\s+(?:trabajo|chamba|casa|carrera|depa)|(?:buscar|conseguir|encontrar)\s+(?:un\s+|otr[oa]\s+)?(?:trabajo|chamba|depa|departamento|practicas)|ahorrar\s|juntar\s+(?:plata|dinero)|postular\s|(?:preparar|armar)\s+(?:la\s+|mi\s+)?postulacion|sacar\s+adelante|echar\s+a\s+andar|tener\s+.*\s(?:andando|funcionando|corriendo)|prepararme\s+para|entrenar\s+para|(?:terminar|llevar)\s+(?:[a-z]+\s+)?curso|digitalizar|reorganizar|remodelar|ponerme\s+en\s+forma)',
    ),
  ),
  (
    Asunto.compra,
    RegExp(
      r'^(?:comprar(?:me|le|les|lo|la)?|adquirir|hacer\s+(?:el\s+|las\s+)?(?:mercado|compras)|ir\s+(?:al\s+|de\s+)(?:mercado|super|supermercado|compras)|(?:pedir|encargar|conseguir|buscar|reponer|traer)\s+(?!cita|turno|prestad|informacion|trabajo|chamba|depa|a\s|al\s|permiso|perdon|ayuda)(?:un|una|el|la|los|las|mas|otro|otra|unos|unas)?)\b',
    ),
  ),
  (
    Asunto.reunion,
    RegExp(
      r'^(?:reunir(?:me|nos)|juntar(?:me|nos)|ver(?:me|nos)\s+con|encontrar(?:me|nos)\s+con|quedar\s+con|conversar\s+con|hablar\s+con|almorzar\s+con|cenar\s+con|desayunar\s+con|salir\s+con|tomar(?:me|nos)?\s+(?:(?:un|una|unos|unas)\s+)?(?:cafe|cafecito|te|chelas?|chelitas?|cervezas?|algo|trago)\s+con|conversar\s+en\s+persona|que\s+me\s+(?:vea|revise|atienda)|(?:ir\s+)?(?:al|a\s+la|donde\s+(?:el|la))\s+[a-z]+(?:ologo|ologa|iatra)|ir\s+a\s+que\s+me\s+(?:vea|revise|atienda)|visitar|ir\s+(?:al|a\s+la|donde\s+(?:el|la)|a\s+mi)\s+(?:dentista|doctor|doctora|medico|psicolog[oa]|oculista|dermatolog[oa]|nutricionista|control|cita|entrevista|terapia|ginecolog[oa]|traumatolog[oa]|cardiolog[oa]|reunion))\b',
    ),
  ),
];

final _nombres = <(Asunto, RegExp)>[
  (
    Asunto.viaje,
    RegExp(
      r'\b(?:viaje|vuelo|mi\s+(?:bus|avion|pasaje)|ida\s+a|paseo\s+a|campamento|excursion|escapada|vacaciones|full\s+day)\b',
    ),
  ),
  (Asunto.llamada, RegExp(r'^(?:una\s+)?llamada\b|^mensaje\s+(?:a|para)\b')),
  (
    Asunto.entrega,
    RegExp(
      '^(?:(?:el|la|mi|un|una|los|las|mis)\\s+)*$_trabajo(?![a-z])|\\b(?:entrega\\s+del?|diapos|expo|maqueta|articulo|paper|trabajo\\s+(?:grupal|final)|ensayo|examenes|parciales|practica\\s+calificada|examen|parcial|exposicion|sustentacion|informe|monografia)\\b',
    ),
  ),
  (
    Asunto.tramite,
    RegExp(
      '^(?:(?:el|la|mi|un|una|los|las)\\s+)*(?:tramite|papeleo|renovacion|inscripcion|matricula(?!\\s+vence)|$_papel)(?![a-z])|\\b$_documento(?![a-z])|\\b$_oficina\\b',
    ),
  ),
  (
    Asunto.pago,
    RegExp(
      r'\b(?:recibo|cuota|alquiler|mensualidad|pension|factura|pago|deuda|suscripcion)\b',
    ),
  ),
  (
    Asunto.grande,
    RegExp(
      r'\b(?:tesis|mudanza|negocio|emprendimiento|proyecto|maraton|startup|lanzamiento)\b',
    ),
  ),
  (
    Asunto.reunion,
    RegExp(
      r'\b(?:reunion|reu|cita|junta|entrevista|consulta|videollamada|dentista|almuerzo|cena|cafe|cumple|cumpleanos|matrimonio|boda|fiesta|terapia|asesoria|zoom|meet|chequeo|doctor|doctora|cafecito|[a-z]+olog[oa]|[a-z]+iatra)\b',
    ),
  ),
  (
    Asunto.pago,
    RegExp(
      r'\b(?:papeleta|multa|adelanto|polla|lo\s+que\s+debo|mi\s+parte|se\s+paga)\b',
    ),
  ),
  (
    Asunto.grande,
    RegExp(
      r'\b(?:canal\s+de|feria|criadero|postulacion|maestria|beca|curso\s+de|libro|podcast|tienda|remodelacion|campeonato|emprendimiento|biohuerto)\b',
    ),
  ),
  (
    Asunto.compra,
    RegExp(r'\b(?:regalo|compras|mercado|supermercado|bodega)\b'),
  ),
];

/// "compro tinta", "me voy a Huaraz": en primera persona es lo mismo.
const _primera = {
  'compro': 'comprar', 'consigo': 'conseguir', 'busco': 'buscar', //
  'llamo': 'llamar', 'escribo': 'escribir', 'respondo': 'responder',
  'contesto': 'contestar', 'aviso': 'avisar', 'mando': 'mandar',
  'envio': 'enviar', 'pago': 'pagar', 'cancelo': 'cancelar',
  'deposito': 'depositar', 'transfiero': 'transferir', 'yapeo': 'yapear',
  'devuelvo': 'devolver', 'viajo': 'viajar', 'entrego': 'entregar',
  'presento': 'presentar', 'expongo': 'exponer', 'sustento': 'sustentar',
  'rindo': 'rendir', 'doy': 'dar', 'estudio': 'estudiar',
  'preparo': 'preparar', 'hago': 'hacer', 'termino': 'terminar',
  'saco': 'sacar', 'renuevo': 'renovar', 'tramito': 'tramitar',
  'recojo': 'recoger', 'legalizo': 'legalizar', 'inscribo': 'inscribir',
  'matriculo': 'matricular', 'visito': 'visitar', 'veo': 'ver',
  'junto': 'juntar', 'reuno': 'reunir', 'almuerzo': 'almorzar',
  'ceno': 'cenar',
  'salgo': 'salir',
  'salimos': 'salir',
  'planeamos': 'planear',
  'vamos': 'ir',
  'viajamos': 'viajar',
  'voy': 'ir',
  'lanzo': 'lanzar',
  'abro': 'abrir', 'organizo': 'organizar', 'mudo': 'mudar',
  'empiezo': 'empezar', 'aprendo': 'aprender', 'subo': 'subir',
};

String _enInfinitivo(String s) {
  final m = RegExp(
    r'^(?:yo\s+)?(?:(me|le|les|lo|la|nos)\s+)?([a-z]+)(?=\s|$)',
  ).firstMatch(s);
  final inf = m == null ? null : _primera[m[2]!];
  // "pago del gym", "estudio de mercado": ahí es un sustantivo.
  if (inf == null ||
      m![1] == null &&
          RegExp(
            r'^\s+(?:del?|para|con\s+tarjeta)\s',
          ).hasMatch(s.substring(m.end)) &&
          m[2] != 'salgo') {
    return s;
  }
  return '$inf${m[1] ?? ''}${s.substring(m.end)}';
}

const _destino =
    r'(?:(?:el\s+)?(?:cusco|cuzco|arequipa|trujillo|piura|chiclayo|huaraz|huancayo|ica|paracas|mancora|tarapoto|iquitos|puno|tacna|cajamarca|ayacucho|chachapoyas|huanuco|pucallpa|oxapampa|tumbes|nazca|huacachina|lunahuana|canta|churin|moquegua|abancay|tingo\s+maria|puerto\s+maldonado|san\s+andres|machu\s*picchu|la\s+selva|la\s+sierra|el\s+norte|el\s+sur|lima|provincia)|'
    r'colombia|chile|argentina|brasil|ecuador|bolivia|mexico|espana|italia|francia|estados\s+unidos|eeuu|miami|nueva\s+york|madrid|paris|europa|chimbote|kuelap|cerro\s+de\s+pasco|huancavelica|jaen|tarma|la\s+merced|chanchamayo|barranca|huacho|cañete|canete|chincha|pisco|camana|mollendo|ilo|juliaca|andahuaylas|jauja|satipo|villa\s+rica|moyobamba|caral|marcahuasi|asia|la\s+playa|provincia|bogota|cartagena|medellin|santiago|buenos\s+aires|rio(?:\s+de\s+janeiro)?|punta\s+cana|cancun|quito|uruguay|panama|japon)(?![a-z])';

Asunto asuntoDe(
  String titulo, {
  TipoCosa? tipo,
  bool conHora = false,
  String? dicho,
}) {
  final n = _enInfinitivo(normFecha(titulo).trim()).replaceFirst(
    RegExp(
      r'^(?:(?:ponerme|meterme|sentarme|darme\s+un\s+salto|empezar|ir|voy|vamos|quiero|empezar|terminar\s+de|acabar\s+de|tratar\s+de|ver\s+(?:lo\s+de\s+)?como|animarme)\s+(?:a\s+|de\s+|por\s+fin\s+)?(?=[a-z]+[aei]r(?:me|le|les|lo|la|nos)?\s))+',
    ),
    '',
  );
  for (final (a, re) in _verbos) {
    if (!re.hasMatch(n)) continue;
    // "hablar con mi jefe" sin hora ni cita es una llamada por hacer.
    if (a == Asunto.reunion && !conHora && RegExp(r'^hablar\s').hasMatch(n)) {
      return Asunto.llamada;
    }
    return a;
  }
  // "paso por la farmacia a comprar pañales": manda para qué va.
  final cola = RegExp(
    r'\s(?:a|para|y)\s+((?:comprar|pagar|llamar|tramitar|recoger\s+(?:el|mi)\s+(?:dni|pasaporte|brevete)|renovar)\s.+)$',
  ).firstMatch(n);
  if (cola != null) {
    for (final (a, re) in _verbos) {
      if (re.hasMatch(cola[1]!)) return a;
    }
  }
  // "me falta un mandil", "necesito unos lentes": es algo por conseguir.
  if (dicho != null &&
      RegExp(
        r'\b(?:me\s+faltan?|necesito|quiero|quisiera|se\s+(?:me\s+)?acabo|ya\s+no\s+(?:hay|tengo))\s+(?:comprarme\s+)?(?:un|una|unos|unas|otro|otra|mas|el|la)\s+(?!cita|reunion|viaje|trabajo|chamba|informe|ensayo)[a-z]+|^(?:el\s|la\s|hoy\s|manana\s|en\s).*\bvoy\s+por\s|^voy\s+por\s',
      ).hasMatch(normFecha(dicho)) &&
      !RegExp(r'^[a-z]+[aei]r(?:me|le|lo|la)?\s').hasMatch(n) &&
      !_nombres.any((x) => x.$1 != Asunto.compra && x.$2.hasMatch(n))) {
    return Asunto.compra;
  }
  for (final (a, re) in _nombres) {
    if (re.hasMatch(n)) return a;
  }
  return tipo == TipoCosa.evento ? Asunto.reunion : Asunto.general;
}
