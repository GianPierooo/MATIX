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
    r'(?:dni|brevete|pasaporte|ruc|licencia|certificados?|partida|antecedentes|visa|carnet|carne|constancia|permiso|clave\s+sol|titulo|diploma|bachiller|duplicado|soat|poder|copia\s+(?:literal|certificada)|acta|record|ficha|sis|essalud|seguro|afp|beca|revision\s+tecnica|firma\s+digital|libreta|residencia|declaracion\s+jurada|resolucion|expediente|reclamo|denuncia|traspaso|hoja\s+de\s+reclamacion)';

/// Papeles que mandan aunque no vayan al inicio.
const _documento =
    r'(?:dni|brevete|pasaporte|ruc|antecedentes|libreta\s+(?:militar|electoral)|declaracion\s+jurada|predial|carnet?\s+de|papeleo|tramite|matricula|partida\s+de\s+nacimiento|licencia\s+de|certificado\s+de|soat|visa|constancia\s+de|clave\s+sol)';
const _oficina =
    r'(?:reniec|sunat|sunarp|sat|migraciones|municipalidad|muni|notaria|notario|ministerio|comisaria|embajada|consulado|indecopi|essalud|poder\s+judicial|registros\s+publicos|ugel|onpe|mtc|touring|secretaria|mesa\s+de\s+partes|osiptel|sunedu)';

/// Las mismas oficinas, para saber que atienden de día.
const oficinaDicha = _oficina;

const _trabajo =
    r'(?:diapos|expo|informe|ensayo|monografia|exposicion|presentacion|diapositivas|slides|ppt|examen(?:es)?|parcial(?:es)?|final(?:es)?|practica|sustentacion|avance|entregable|trabajo\s+(?:final|grupal|de)|tarea\s+de|tarea\s+del|laboratorio|resumen|maqueta|poster|articulo|paper|caso|cuestionario|control\s+de\s+lectura|quiz|propuesta|reporte|cotizacion|balance|planilla|declaracion|portafolio|proyecto\s+final|guion|capitulo|borrador|plano|entrega)';

/// Cosas que se compran con un tope en mente.
final conPrecio = RegExp(
  r'\b(?:regalos?|zapatillas?|zapatos|celular|laptop|computadora|tablet|audifonos|reloj|ropa|casaca|polos?|pantalon(?:es)?|jean|terno|vestido|mochila|maleta|muebles?|cama|colchon|escritorio|silla|mesa|monitor|televisor|tele|refrigeradora|cocina|lavadora|microondas|bicicleta|moto|carro|perfume|lentes|camara|parlante|impresora|licuadora|pasajes?|entradas?|consola|teclado|mouse|cargador|disco)\b',
);

// Un proyecto se reconoce por cómo se arma la frase, no por una lista de
// proyectos: un verbo de crear más algo que se levanta o que es propio, un
// hábito, una meta con número o juntar para algo.
const _crear =
    r'(?:lanzar|sacar|crear|armar|montar|abrir|poner(?:me|nos)?|empezar|iniciar|arrancar|comenzar|hacer(?:me)?|desarrollar|disenar|formar|levantar|publicar|producir|grabar|escribir|vender|relanzar|ampliar|crecer)';
const _seLevanta =
    r'(?:negocio|empresa|emprendimiento|marca|lineas?\s+de|coleccion|productos?\s+(?:nuevo|propio)|(?:nuevo|propio)\s+producto|servicio\s+de|puesto\s+de|local|tienda|canal|app|aplicacion|pagina|sitio|web|blog|podcast|curso|taller\s+de|comunidad|agencia|academia|escuela|consultora|fundacion|asociacion|banda|equipo\s+de|huerto|food\s*truck|restaurante|cafe\b(?!\s+con)|bar|gimnasio|estudio|videojuego|juego|novela|libro|disco|album|cortometraje|corto|documental|franquicia|[a-z]{4,}eria(?<!lavanderia|bateria|galeria|loteria|libreria|ferreteria|cafeteria\s+de))';

final _grandes = [
  // Crear algo propio: "sacar mi línea de cremas", "poner una barbería".
  RegExp(
    '^$_crear\\s+(?:(?:al\\s+aire|adelante|con)\\s+)?(?:(?:mi|mis|un|una|unos|el|la|nuestr[oa]|otr[oa]|su|primer[oa]?|segund[oa]|nuev[oa]|pequen[oa]|propi[oa])\\s+)*$_seLevanta(?![a-z])',
  ),
  RegExp('^$_crear\\s+(?:mi|mis|nuestr[oa]s?)\\s+propi[oa]s?\\s'),
  RegExp('^$_crear\\s.*\\s(?:al\\s+mercado|a\\s+la\\s+venta)\$'),
  // "tener lista mi app para mayo".
  RegExp(
    '^tener\\s+(?:list[oa]s?|terminad[oa]s?|armad[oa]s?)\\s+(?:(?:mi|mis|el|la|un|una)\\s+)?(?:propi[oa]\\s+)?(?:$_seLevanta|tesis|casa)(?![a-z])',
  ),
  // Hacer algo para venderlo, o vender como actividad.
  RegExp('^$_crear\\s.*\\s(?:para|y)\\s+vender(?:l[oa]s?|se?l[oa]s?)?(?![a-z])'),
  RegExp(
    r'^(?:(?:empezar|comenzar|arrancar)\s+a\s+)?vender\s+(?:(?!mi\b|mis\b|el\b|la\b|un\b|una\b|entradas?\b)[a-z]+s\b.*|(?:por|en|a\s+traves\s+de)\s+(?:internet|linea|tiktok|instagram|redes|marketplace|facebook|whatsapp).*|online.*)$',
  ),
  // Juntar para algo.
  RegExp(
    r'^(?:juntar|ahorrar|reunir)\s+(?:(?:algo|un\s+poco)\s+(?:de\s+)?)?(?:plata|dinero|platita|fondos|capital|para\s|lo\s+(?:de|del|para)\s|(?:la\s+)?inicial|(?:unos\s+|los\s+|mis\s+)?\d)',
  ),
  // Aprender un idioma o un oficio, aunque diga "estudiar".
  RegExp(
    r'^(?:estudiar|practicar|perfeccionar|mejorar)\s+(?:mi\s+|el\s+)?(?:ingles|frances|portugues|italiano|aleman|quechua|coreano|chino|japones|programacion|diseno|guitarra|piano|marketing\s+digital)\s+(?:hasta|todos?|para\s+(?:viajar|trabajar|irme|ser))',
  ),
  RegExp(r'^(?:crear|hacer|subir|grabar)\s+contenido(?![a-z])'),
  // Cambiar un hábito, el cuerpo o un nivel.
  RegExp(
    r'^dejar\s+(?:de\s+[a-z]+[aei]r|el\s+(?:cigarro|trago|vicio|azucar|alcohol)|las\s+gaseosas)|^(?:ganar|subir|aumentar|bajar|perder|reducir)\s+(?:de\s+peso|masa|musculo|mis?\s+(?:ventas|seguidores|clientes|notas|promedio|grasa|deudas|ingresos)|\d+\s+(?:kilos|kg|seguidores))|^hacer\s+crecer|^mejorar\s+(?:mi|mis|el)\s|^(?:llegar|alcanzar)\s+(?:a\s+)?(?:los\s+)?\d+\s*(?:mil\s+)?(?:seguidores|clientes|ventas|suscriptores|kilos)|^(?:conseguir|buscar)\s+(?:mis\s+)?(?:primeros\s+)?(?:clientes|inversionistas|socios?|proveedores|auspicios?)(?![a-z])|^correr\s+(?:una|la)\s+(?:maraton|media)|^automatizar\s|^(?:independizarme|graduarme|titularme|casarme|certificarme|especializarme)(?![a-z])|^salir\s+de\s+(?:mis\s+)?deudas',
  ),
];

/// Cosas de la casa y arreglos: el verbo manda sobre lo que nombran ("lavar
/// la mochila del viaje" no es un viaje).
final _casa = RegExp(
  r'^(?:(?:preparar|hacer|calentar|servir)(?=\s+(?:(?:el|la|mi|un)\s+)?(?:almuerzo|cena|desayuno|lonche|comida|cafe)(?![a-z]))|lavar|limpiar|ordenar|arreglar|reparar|cocinar|regar|botar|barrer|trapear|planchar|coser|colgar|pintar|instalar|guardar|doblar|tender|desarmar|desempolvar|cambiar\s+(?:el|la|los|las)|cortar(?:me)?|sacar\s+(?:la\s+basura|a\s+pasear|al\s+perro)|pasear|banar|cargar|formatear|respaldar|borrar|descargar|bajar\s+(?:la|el|las|los)|actualizar\s+(?:el\s+celular|la\s+compu|la\s+laptop|windows))(?:l[oa]s?|le|me)?\s',
);
final _paraQue = RegExp(
  r'\s(?:para|por)\s+(?:(?:el|la|los|las|mi|mis|un|una|su)\s+).*$',
);

/// El objeto decide cuando el verbo sirve para varias cosas ("presentar" un
/// informe o una solicitud, "pasarle" la plata o la voz). Van primero.
final _claros = <(Asunto, RegExp)>[
  (
    Asunto.pago,
    RegExp(
      r'^(?:pasar|dar|devolver|mandar|enviar|poner|entregar|alcanzar)(?:le|les)?\s+(?:(?:la|el|mi|su|los|unos)\s+)*(?:plata|dinero|billete|yape|adelanto|\d+\s+soles|parte\s+del?\s+(?:regalo|alquiler|taxi|almuerzo|cena|pago|cuenta|la\s+cuenta))|^devolver(?:le|les)?\s+(?:.*\s)?lo\s+que\s+(?:me\s+)?(?:prest(?:aron|o)|(?:le\s+)?debo)\b|^ponerme\s+al\s+dia\s+con\s',
    ),
  ),
  (
    Asunto.llamada,
    RegExp(
      r'^(?:decir(?:le|les)|contar(?:le|les)|pasar(?:le|les)?\s+la\s+voz|pedir(?:le|les)\s+(?:perdon|disculpas|permiso|el\s+numero)|recordar(?:le|les)|agradecer(?:le|les)?|consultar(?:le|les)|reclamar(?:le|les)?|insistir(?:le|les)?|darle?s?\s+(?:el\s+pesame|las\s+gracias|una\s+llamada|los?\s+saludos?)|confirmar(?:le|les)?\s+(?:con|a|al)\s|coordinar\s+(?:con|por)\s|(?:hacer|pegar|echar)(?:le|les)?\s+una\s+(?:llamada|llamadita|videollamada))',
    ),
  ),
  (
    Asunto.tramite,
    RegExp(
      '^(?:presentar|entregar|llevar|dejar|ingresar|firmar|llenar|recoger|subir|mandar|enviar|sacar|pedir|solicitar|renovar|hacer|pasar|regularizar)\\s+(?:(?:el|la|los|las|mi|mis|un|una|unos)\\s+)*(?:revision\\s+tecnica|papeles|documentos|documentacion|solicitud|contrato|formulario|expediente|cambio\\s+de\\s+(?:domicilio|nombre|titular|carrera|turno|seccion)|declaracion\\s+(?:anual|de\\s+(?:la\\s+)?renta))|\\ba\\s+mi\\s+nombre\\b|^hacer\\s+cola\\s|^(?:pedir|sacar|separar)\\s+(?:la\\s+|una\\s+)?cita\\s+(?:en|para)\\s+(?:la\\s+|el\\s+|mi\\s+)?(?:$_oficina|$_papel)(?![a-z])',
    ),
  ),
  (
    Asunto.viaje,
    RegExp(
      '^(?:reservar|separar|buscar|cotizar|sacar|comprar|ver)\\s+(?:(?:el|la|los|las|mi|mis|un|una|unos)\\s+)*(?:hotel|hospedaje|hostal|airbnb|vuelos?|pasajes?|boletos?\\s+(?:de\\s+(?:bus|avion|tren)|del\\s+(?:bus|avion|tren)|a|para)|bus|tour)(?![a-z])|^(?:ir\\s+a\\s+)?(?:visitar|ver)\\s.*\\sa\\s+$_destino|^(?:recorrer|conocer)\\s|^(?:irme|irnos)\\s+(?:de\\s+[a-z]+\\s+)?a\\s+(?!casa(?![a-z])|clases?(?![a-z])|misa|pie(?![a-z])|el\\s|la\\s+(?!playa)|las\\s|los\\s|mi\\s|un|[a-z]+[aei]r(?:me|nos|lo|la)?(?![a-z]))[a-z]{4,}',
    ),
  ),
  (
    Asunto.entrega,
    RegExp(
      '^(?:leer|resumir|fichar|resolver|completar|desarrollar|terminar|acabar|avanzar|hacer|estudiar|repasar|subir|entregar|enviar(?:le)?|mandar(?:le)?|pasar(?:le)?|corregir|revisar|preparar|imprimir|armar)\\s+(?:(?:el|la|los|las|mi|mis|un|una|unos|unas|dos|tres|\\d+)\\s+)*(?:separatas?|lecturas?|guias?(?!\\s+de\\s+(?:envio|remision))|ejercicios\\s+de|excel|avance|informe|reporte|tareas?|laboratorio|caso|practica|control|silabo|cuestionario|(?!mensaje|msj|correo|mail|whatsapp|wasap|audio|saludos?|regalo|plata|cita|reunion|llamada)(?:[a-z]+\\s+){1,4}?(?:a|al|para)\\s+(?:el\\s+|la\\s+|mi\\s+|un\\s+)?(?:cliente|jef[ea]|asesora?|profesora?|profe|curso|clase|universidad|instituto))(?![a-z])',
    ),
  ),
  (
    Asunto.compra,
    RegExp(
      r'^(?:ir|pasar|bajar|salir)\s+(?:(?:por|a|al)\s+(?:la\s+|el\s+)?(?:farmacia|bodega|panaderia|tienda|mercado|supermercado|super|ferreteria|libreria|centro)\s+)?por\s+(?:(?:un|una|unos|unas|mis?|el|la|los|las|mas)\s+)+(?!casa\b|ruta\b|centro\b|calle\b|carretera\b|playa\b|hij|herman|sobrin|mama\b|papa\b|amig|enamorad|prim[oa]|abuel|ti[oa]\b|perr|gat|paquete|pedido|encomienda|papeles|documentos|certificado|titulo)[a-z]+|^(?:ir|pasar)\s+(?:por|a|al)\s+(?:la\s+|el\s+)?(?:farmacia|bodega|panaderia|tienda|mercado|supermercado|super|grifo|ferreteria|libreria)(?![a-z])',
    ),
  ),
  (
    Asunto.general,
    RegExp(
      '^buscar\\s+mis?\\s+(?!$_papel)|'
      r'^(?:leer|devolver|prestar(?:le)?|forrar|buscar|recoger)\s+(?:(?:un|una|el|la|los|las|mi|mis|unas|unos|\d+)\s+)*(?:(?:capitulos?|paginas?|hojas?)\s+(?:de(?:l)?\s+)?(?:(?:la|el|un|mi)\s+)?)?(?:libros?|novelas?|pedido|paquete)(?![a-z])',
    ),
  ),
];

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
      r'^(?:(?:re)?llamar(?:le|les|lo|la|los|las)?|telefonear|marcar(?:le|les)|escribir(?:le|les)|responder(?:le|les)|contestar(?:le|les)|avisar(?:le|les)|saludar|timbrar(?:le|les)?|textear(?:le)?|devolver(?:le|les)?\s+la\s+llamada|felicitar(?:lo|la)?|(?:wasapear|whatsappear|wasapiar|telefonear)(?:le|les|lo|la)?|preguntar(?:le|les)|(?:mandar|enviar|dejar)(?:le|les)?\s+(?:un\s+|el\s+|una\s+)?(?:mensajes?|msj|correo|mail|whatsapp|wsp|wasap|audio|nota\s+de\s+voz)|(?:responder|contestar)\s+(?:al|a|el|los|un)\s|escribir\s+(?:al|a|(?:el|un)\s+(?:correo|mail|mensaje))\s)',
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
      '(?:renovar|canjear|buscar|escanear|tramitar|sacar|solicitar|pedir|recoger|gestionar|actualizar|presentar|obtener|conseguir|hacer|cambiar|poner|registrar|corregir|llevar|regularizar)\\s+(?:[a-z]+\\s+){0,3}?$_papel(?![a-z])|'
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
      r'(?:hacer|escribir|terminar|acabar|avanzar|empezar|sacar|sustentar)\s+(?:[a-z]+\s+){0,2}?(?:tesis|libro|novela|app|aplicacion|pagina\s+web|web|maestria|carrera|videojuego|documental|mudanza|remodelacion)\b|(?:bajar|perder)\s+(?:de\s+peso|\d+\s+kilos)|cambiar(?:me)?\s+de\s+(?:trabajo|chamba|casa|carrera|depa)|(?:buscar|conseguir|encontrar)\s+(?:un\s+|otr[oa]\s+)?(?:trabajo|chamba|depa|departamento|practicas)|ahorrar\s|juntar\s+(?:plata|dinero)|postular\s|(?:preparar|armar)\s+(?:la\s+|mi\s+)?postulacion|sacar\s+adelante|echar\s+a\s+andar|tener\s+(?:.*\s)?(?:andando|funcionando|corriendo)|prepararme\s+para|entrenar\s+para|(?:terminar|llevar)\s+(?:[a-z]+\s+)?curso|digitalizar|reorganizar|remodelar|ponerme\s+en\s+forma)',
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
      r'^(?:reunir(?:me|nos)|juntar(?:me|nos)|ver(?:me|nos)\s+con|encontrar(?:me|nos)\s+con|quedar\s+con|conversar\s+con|hablar\s+con|almorzar\s+con|cenar\s+con|desayunar\s+con|salir\s+con|tomar(?:me|nos)?\s+(?:(?:un|una|unos|unas)\s+)?(?:cafe|cafecito|te|chelas?|chelitas?|cervezas?|algo|trago)\s+con|conversar\s+en\s+persona|que\s+me\s+(?:vea|revise|atienda)|(?:ir\s+)?(?:al|a\s+la|donde\s+(?:el|la))\s+[a-z]+(?:ologo|ologa|iatra)|ir\s+a\s+que\s+me\s+(?:vea|revise|atienda)|visitar|ir\s+(?:donde|a\s+casa\s+de|a\s+(?:lo|la\s+casa)\s+de)\s+(?:mis?\s+|la\s+|el\s+)?[a-z]+|ir\s+(?:al|a\s+la|donde\s+(?:el|la)|a\s+mi)\s+(?:dentista|doctor|doctora|medico|psicolog[oa]|oculista|dermatolog[oa]|nutricionista|control|cita|entrevista|terapia|ginecolog[oa]|traumatolog[oa]|cardiolog[oa]|reunion))\b',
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
  'riego': 'regar', 'llevo': 'llevar', 'lavo': 'lavar',
  'limpio': 'limpiar', 'cocino': 'cocinar', 'arreglo': 'arreglar',
  'corro': 'correr', 'entreno': 'entrenar', 'dejo': 'dejar',
  'cuido': 'cuidar', 'ayudo': 'ayudar', 'practico': 'practicar',
  'leo': 'leer', 'grabo': 'grabar', 'edito': 'editar',
  'publico': 'publicar', 'recogemos': 'recoger', 'llevamos': 'llevar',
  'limpiamos': 'limpiar', 'ordeno': 'ordenar', 'paso': 'pasar',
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
  final n = _enInfinitivo(
    normFecha(titulo).trim().replaceFirst(
      RegExp(
        r'^(?:(?:si\s+o\s+si|de\s+todas\s+maneras|urgente|importante|por\s+fin|sin\s+falta|de\s+una\s+vez|ya\s+toca|toca|me\s+toca|tengo\s+que|hay\s+que|falta|me\s+falta|no\s+(?:me\s+)?(?:puedo\s+|debo\s+)?olvidar(?:me)?(?:\s+de)?|que\s+no\s+se\s+me\s+(?:pase|olvide)|acordarme\s+de)[\s,]+)+(?=[a-z]*[aei]r(?:me|le|les|lo|la|nos)?\s)',
      ),
      '',
    ),
  ).replaceFirst(
    RegExp(
      r'^(?:(?:ponerme|meterme|sentarme|salir|darme\s+un\s+salto|empezar|planear|planeamos|pensar|pensamos|ir|voy|vamos|quiero|terminar\s+de|acabar\s+de|tratar\s+de|ver\s+(?:lo\s+de\s+)?como|animarme)\s+(?:a\s+|de\s+|por\s+fin\s+)?(?=[a-z]*[aei]r(?:me|le|les|lo|la|nos)?\s))+',
    ),
    '',
  );
  for (final (a, re) in _claros) {
    if (re.hasMatch(n) && !_grandes.any((g) => g.hasMatch(n))) return a;
  }
  for (final (a, re) in _verbos) {
    if (a == Asunto.grande || a == Asunto.compra) {
      // Va antes de compra, que toma "conseguir" y "buscar" por su cuenta.
      if (_grandes.any((g) => g.hasMatch(n))) return Asunto.grande;
    }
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
  // "ver zapatos para la boda": lo que se busca es algo con precio.
  if (RegExp(
        r'^(?:ver|mirar|buscar|cotizar|elegir|escoger|averiguar|encargar|probarme)\s',
      ).hasMatch(n) &&
      conPrecio.hasMatch(n.replaceFirst(_paraQue, ''))) {
    return Asunto.compra;
  }
  // Para qué es dice menos que lo que es: primero se mira sin eso.
  final enCasa = _casa.hasMatch(n);
  for (final s in {n.replaceFirst(_paraQue, ''), if (!enCasa) n}) {
    for (final (a, re) in _nombres) {
      if ((!enCasa || a == Asunto.tramite) && re.hasMatch(s)) return a;
    }
  }
  // "veo a la contadora a las 12", "tomar lonche con mis tías": con alguien.
  if (tipo == TipoCosa.evento &&
          RegExp(r'^(?:ver|recibir|encontrar(?:me)?)\s+(?:a|al|con)\s').hasMatch(n) ||
      RegExp(
        r'^(?:tomar|ir\s+a|tener)\s+(?:(?:un|una|el|la)\s+)?(?:desayuno|almuerzo|lonche|cena|brunch|cafe)\s+con\s',
      ).hasMatch(n)) {
    return Asunto.reunion;
  }
  // "mañana a las 6 salgo a correr" tiene hora, pero no es con nadie.
  return tipo == TipoCosa.evento &&
          !RegExp(r'^[a-z]*[aei]r(?:me|le|les|lo|la|nos)?(?:\s|$)').hasMatch(n)
      ? Asunto.reunion
      : Asunto.general;
}
