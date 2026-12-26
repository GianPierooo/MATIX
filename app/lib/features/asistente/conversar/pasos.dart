/// Primeros pasos para partir algo grande. Son un punto de partida corto (tres
/// o cuatro) que se edita ahí mismo o en la tarea. Puro.
library;

import '../../../core/comandos/fechas_es.dart' show normFecha;

const _plantillas = <(String, List<String>)>[
  (
    r'tesis|monografia|investigacion|articulo|paper|maestria',
    [
      'Escribir el tema en una frase',
      'Juntar cinco fuentes',
      'Armar el índice',
      'Redactar la primera parte',
    ],
  ),
  (
    r'negocio|empresa|emprend|tienda|marca|local|restaurante|cafeteria|startup',
    [
      'Escribir qué vendo y a quién',
      'Preguntarle a cinco posibles clientes',
      'Sacar la cuenta de costos y precio',
      'Vender a la primera persona',
    ],
  ),
  (
    r'app|aplicacion|pagina|web|software|videojuego|sistema|digitalizar',
    [
      'Escribir el problema en una frase',
      'Listar lo mínimo que debe hacer',
      'Dibujar las pantallas principales',
      'Hacer la primera parte que funcione',
    ],
  ),
  (
    r'mudar|mudanza|cambiarme\s+de\s+casa|depa|departamento',
    [
      'Hacer la lista de lo que me llevo',
      'Pedir dos cotizaciones de la mudanza',
      'Separar lo que ya no uso',
      'Avisar el cambio de dirección',
    ],
  ),
  (
    r'fiesta|cumple|matrimonio|boda|evento|reencuentro|torneo|campeonato|parrillada|baby\s*shower|graduacion|concierto|feria',
    [
      'Hacer la lista de invitados',
      'Elegir fecha y lugar',
      'Fijar cuánto gastar',
      'Avisar a todos',
    ],
  ),
  (
    r'aprender|dominar|curso|idioma|ingles|certificacion|estudiar',
    [
      'Elegir un solo material para empezar',
      'Fijar dos días fijos a la semana',
      'Hacer la primera lección',
      'Practicar con algo real',
    ],
  ),
  (
    r'trabajo|chamba|practicas|postular|beca|carrera',
    [
      'Actualizar mi CV',
      'Elegir cinco opciones que me interesen',
      'Postular a la primera',
      'Preparar la entrevista',
    ],
  ),
  (
    r'peso|kilos|maraton|en\s+forma|entrenar|carrera\s+de',
    [
      'Anotar cómo estoy hoy',
      'Elegir los días de entreno',
      'Hacer la primera sesión',
      'Revisar cómo voy en dos semanas',
    ],
  ),
  (
    r'ahorrar',
    [
      'Escribir cuánto y para cuándo',
      'Ver en qué se me va la plata',
      'Separar la primera parte',
    ],
  ),
  (
    r'libro|novela|canal|podcast|blog|documental|guion|video|portafolio',
    [
      'Escribir la idea en una frase',
      'Hacer la lista de temas',
      'Hacer el primero, aunque salga feo',
      'Enseñárselo a alguien',
    ],
  ),
  (
    r'remodelar|construir|cocina|casa|taller|huert',
    [
      'Medir el espacio',
      'Pedir dos cotizaciones',
      'Elegir materiales',
      'Fijar cuándo empieza',
    ],
  ),
  (
    r'viaje|vacaciones',
    [
      'Elegir fechas',
      'Ver pasajes y hospedaje',
      'Fijar cuánto gastar',
      'Hacer la lista de lo que llevo',
    ],
  ),
];

const _otros = [
  'Escribir cómo se ve cuando esté listo',
  'Hacer la lista de lo que falta',
  'Hacer lo más fácil primero',
];

List<String> pasosPara(String titulo) {
  final n = normFecha(titulo);
  for (final (re, pasos) in _plantillas) {
    if (RegExp('\\b(?:$re)').hasMatch(n)) return List.of(pasos);
  }
  return List.of(_otros);
}

/// Lo que se alista antes de salir.
const listaDeViaje = [
  'DNI y pasajes',
  'Cargador y audífonos',
  'Ropa para cada día',
  'Cosas de aseo',
  'Avisar que estaré fuera',
];

/// "quita el segundo", "agrega hablar con mi papá", "cambia el 1 por buscar
/// local". null si no es un cambio a la lista.
List<String>? editarPasos(List<String> pasos, String dicho) {
  final t = dicho.trim().replaceFirst(RegExp(r'[.!]+$'), '');
  final n = normFecha(t);
  if (n.length != t.length) return null;
  const orden = {
    'primer': 1, 'primero': 1, 'uno': 1, 'segundo': 2, 'dos': 2, //
    'tercer': 3, 'tercero': 3, 'tres': 3, 'cuarto': 4, 'cuatro': 4,
    'quinto': 5, 'cinco': 5,
  };
  const num =
      r'(primero?|segundo|tercero?|cuarto|quinto|ultimo|uno|dos|tres|cuatro|cinco|\d)';
  int? cual(String s) {
    final k = s == 'ultimo' ? pasos.length : orden[s] ?? int.tryParse(s);
    return k == null || k < 1 || k > pasos.length ? null : k - 1;
  }

  String may(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
  var m = RegExp(
    '^(?:quita(?:me|le)?|borra|saca(?:le)?|elimina|sin)\\s+(?:el\\s+)?(?:paso\\s+)?$num(?:\\s+paso)?\$',
  ).firstMatch(n);
  if (m != null) {
    final i = cual(m[1]!);
    return i == null ? null : ([...pasos]..removeAt(i));
  }
  m = RegExp(
    '^(?:cambia(?:me|le)?|reemplaza)\\s+(?:el\\s+)?(?:paso\\s+)?$num(?:\\s+paso)?\\s+(?:por|a)\\s+(.+)\$',
  ).firstMatch(n);
  if (m != null) {
    final i = cual(m[1]!);
    if (i == null) return null;
    return [...pasos]..[i] = may(t.substring(n.length - m[2]!.length));
  }
  m = RegExp(
    r'^(?:y\s+)?(?:agrega(?:le|r)?|anade(?:le)?|suma(?:le)?|pon(?:le)?(?:\s+tambien)?|falta)\s+(?:el\s+paso\s+(?:de\s+)?|tambien\s+|un\s+paso\s+(?:de\s+|para\s+)?)?(.+)$',
  ).firstMatch(n);
  if (m != null) return [...pasos, may(t.substring(n.length - m[1]!.length))];
  m = RegExp(
    r'^(?:quita|borra|saca|elimina)\s+(?:lo\s+de\s+)?(.+)$',
  ).firstMatch(n);
  if (m != null) {
    final palabras = m[1]!.split(' ').where((w) => w.length > 3).toSet();
    final i = pasos.indexWhere(
      (p) => normFecha(p).split(' ').any(palabras.contains),
    );
    return i < 0 ? null : ([...pasos]..removeAt(i));
  }
  return null;
}
