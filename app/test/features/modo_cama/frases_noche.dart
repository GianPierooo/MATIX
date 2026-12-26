/// 44 frases de noche, como las diría Gian echado y medio dormido, con lo que
/// debería pasar. Escritas antes de tocar el código (ronda 3 del Modo cama).
///
/// pregunta: va al asistente y es una consulta (agenda, alarma, sueño).
/// alarma: poner o mover la alarma (asistente).
/// recordar: queda guardado (tarea, evento o apunte).
/// cerrar, dormir, cierre, repetir, bajar, despacio, parar, seguir: los
/// atiende el Modo cama solo.
const frasesNoche = <(String, String)>[
  // Mañana
  ('qué tengo mañana', 'pregunta'),
  ('oye matix qué tengo para mañana temprano', 'pregunta'),
  ('a qué hora es mi primera clase mañana', 'pregunta'),
  ('tengo algo mañana en la mañana', 'pregunta'),
  ('qué hay pendiente para mañana', 'pregunta'),
  // Alarma
  ('a qué hora suena mi alarma', 'pregunta'),
  ('tengo alarma para mañana', 'pregunta'),
  ('pon una alarma a las seis', 'alarma'),
  ('despiértame a las 6 y media', 'alarma'),
  ('me despierto a las 7', 'alarma'),
  ('mañana me levanto a las cinco y media', 'alarma'),
  // Anotar algo que se le ocurre
  ('acuérdame de comprar pan', 'recordar'),
  ('recuérdame llamar a mi mamá mañana', 'recordar'),
  ('anota que tengo que pagar la luz', 'recordar'),
  ('acuérdame mañana a las 8 de mandar el informe', 'recordar'),
  ('apunta una idea para la tesis comparar dos métodos', 'recordar'),
  ('no me dejes olvidar sacar la basura', 'recordar'),
  ('mañana tengo que llevar el táper', 'recordar'),
  // Sueño
  ('cómo dormí esta semana', 'pregunta'),
  ('cuántas horas dormí anoche', 'pregunta'),
  ('a qué hora debería dormirme', 'pregunta'),
  // Cerrar la charla
  ('gracias', 'cerrar'),
  ('ya gracias matix', 'cerrar'),
  ('eso es todo', 'cerrar'),
  ('nada más', 'cerrar'),
  ('ya está', 'cerrar'),
  // Buenas noches
  ('buenas noches', 'dormir'),
  ('me voy a dormir', 'dormir'),
  ('ya me voy a acostar', 'dormir'),
  ('hasta mañana matix', 'dormir'),
  ('ya me duermo', 'dormir'),
  ('chau me voy a dormir', 'dormir'),
  // Control de la voz
  ('repite', 'repetir'),
  ('qué dijiste', 'repetir'),
  ('repítelo por favor', 'repetir'),
  ('más bajo', 'bajar'),
  ('habla más bajito', 'bajar'),
  ('más despacio', 'despacio'),
  ('para', 'parar'),
  ('cállate', 'parar'),
  ('ya basta', 'parar'),
  ('sigue', 'seguir'),
  // Cierre del día
  ('hagamos el cierre del día', 'cierre'),
  ('cerremos el día', 'cierre'),
];
