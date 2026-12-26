# Matix conversa: te pregunta lo que falta y aprende de ti

Análisis y plan, 25-dic-2026. Las etapas 1 a 4 ya están en la app, sin IA. La 5
(LLM) quedó DESCARTADA por Gian el 26-dic-2026: Matix no usa IA en ningún
sentido; lo que falle se corrige programando. Cómo quedó: `Asistente_Sin_IA.md`, sección 15. Lo que
sigue es el plan original: donde difiera, manda esa sección.
Maqueta para tocar: `docs/bocetos/matix_conversa.html` (se abre en cualquier
navegador; datos inventados).

## En corto

- **Sí se puede sin IA, y conviene empezar así.** Tus pedidos caen en pocos
  tipos (trámite, entrega, reunión, compra, pago, viaje, llamada, algo grande)
  y a cada uno le falta casi siempre lo mismo.
- **Etapa 1:** dices "tengo que renovar mi DNI", queda guardado al instante y
  Matix hace una sola pregunta, con ratos libres reales de tu agenda.
- **Aprender necesita uso.** Todavía hay poco historial. Por eso se cuenta
  desde la etapa 1, pero no se afirma nada hasta tener datos suficientes.
- **LLM: ahora no.** Si más adelante hace falta, la opción más sensata depende
  de qué modelo exacto es tu Android (sección 3). La decisión vigente (cero IA,
  gratis, sin servidor) sigue igual.

## 1. La conversación, sin IA

### Qué pasa hoy

Probado con el motor actual: "tengo que renovar mi DNI", "tengo una reunión con
Luis" o "tengo que hacer mi tesis" se guardan bien, pero como tarea sin fecha y
sin decir nada más. Sin fecha no hay nada que avisar, y ahí se pierden. "Tengo cosas que hacer" se
guarda tal cual, como si fuera una tarea.

### Reglas

1. **Primero guarda, después pregunta.** Lo que dijiste ya está en la base
   antes de la primera pregunta. Si cierras, no se pierde.
2. **Una pregunta a la vez y tres como máximo.** Si no falta nada, ninguna.
3. **"Así está bien" siempre a la vista**, y también por voz.
4. **Se responde con un toque, hablando o escribiendo.** El toque es un atajo,
   no un menú cerrado: "el 22" vale aunque no esté en los botones.
5. **Nunca insiste.** Si no entiende, repite una vez con los botones; a la
   segunda guarda lo que hay y termina.
6. **Solo pregunta por una cosa suelta.** Si dices tres cosas juntas, las
   guarda y no abre tres interrogatorios. Gastos, agua, comida y peso ya
   completos no preguntan nada.

### Qué pregunta según el tipo

| Tipo | Cómo lo reconoce | Pregunta 1 | Pregunta 2 | Pregunta 3 |
|---|---|---|---|---|
| Trámite | renovar, sacar, DNI, brevete, certificado | ¿Cuándo lo haces? (ratos libres) | ¿Ya tienes todo lo que piden? | |
| Entrega | entregar, informe, trabajo de, exponer | ¿Para cuándo es? | ¿Cuánto te toma? | Te separo un rato, ¿cuál? |
| Reunión | reunión, cita, juntarme | ¿Qué día y a qué hora? | ¿Dónde? | |
| Compra | comprar, regalo | ¿Cuándo? | ¿Hasta cuánto? | |
| Pago | pagar, recibo | ¿Cuándo vence? | ¿Toca cada mes? | |
| Llamada | llamar, escribirle | ¿Cuándo? (ratos cortos) | | |
| Viaje | viaje, viajar | ¿Qué día sales? | ¿Te armo la lista previa? | |
| Algo grande | tesis, organizar, mudanza, aprender | ¿Para cuándo? | ¿Por dónde empiezas? | Te separo un rato, ¿cuál? |
| Otro | lo demás | ¿Cuándo? | | |

Lo ya dicho se salta: "reunión el lunes a las 5 en la universidad" no recibe
ninguna pregunta.

### Partir algo grande

Tres primeros pasos posibles, salidos de las plantillas que ya existen en
Proyectos (`plantillas_arbol.dart`), o el que tú digas. Se guarda como subtarea
y se le separa un rato solo al primer paso. Si ya son varios pasos, ofrece
pasarlo a Proyectos; respeta el límite de tres activos.

El desglose con IA (`features/desglose`) quedó apagado con el servidor. No se
revive: lo reemplaza esto.

### El hueco real

`siguienteHueco` ya calcula los ratos libres con eventos, clases, tareas con
hora y tu disponibilidad. Hoy reserva 30 minutos fijos; solo hay que pasarle la
duración. Ofrece dos ratos, nunca uno que choque.

### Volver después

- **¿Cómo te fue con…?** Sale en Hoy cuando ya pasó el rato separado o la
  fecha: Listo, A medias, No pude, Ahora no.
- **Listo:** ¿cuánto te tomó? Un toque.
- **No pude o a medias:** ¿qué te frenó? Cada respuesta hace algo distinto:

| Te frenó | Matix hace |
|---|---|
| No me dio el tiempo | Ofrece otro rato libre real |
| Me faltó algo | Lo pone como primer paso |
| No dependía de mí | Te pregunta de nuevo en tres días, sin contarlo como postergado |
| No tenía ganas | Deja un primer paso de 10 minutos |

- Una tarjeta a la vez, solo en Hoy y sin notificaciones. "Ahora no" vale por
  todo el día.

## 2. Qué aprende y cómo

### Lo que ya hay (no se duplica)

| Pieza | Qué guarda | Estado |
|---|---|---|
| `asistente_alias` (0110) | Tus palabras para una tarea, si "a las 5" es am o pm, y qué tipo es una frase | Funciona; hoy vacía |
| `asistente_no_entendido` (0111) | Frases que no entendió | Funciona; hoy vacía |
| `atajos_aprendidos` (0060) | "Cuando digo X, haz Y" | Funciona; hoy vacía |
| Pantalla Atajos, "Lo que Matix aprendió" | Muestra los tres y deja borrar | Funciona. Aquí se suma lo nuevo |
| "Sobre mí" (tabla `memoria`) | Frases libres sobre ti | Escondida: depende del servidor apagado y su tabla está cerrada desde 0051 |

"Sobre mí" no conviene revivirla: eran textos para que los leyera una IA, y las
reglas no los pueden usar. Lo útil de ahí (personas y lugares) entra como dato
en "Lo que Matix aprendió".

### Lo nuevo

| Aprende | Cuenta | Cuándo lo usa | Mientras tanto |
|---|---|---|---|
| Cuánto te toma cada tipo | Tus respuestas a "¿cuánto te tomó?"; usa la del medio, no el promedio | 5 del mismo tipo | Tu cálculo o 1 hora |
| A qué horas cumples | Hora real en que lo hiciste, por mañana, tarde y noche | 20 terminadas en 3 semanas o más, y una franja con al menos 8 y clara ventaja | Primer rato libre |
| Qué pospones | Veces que moviste cada tipo (`veces_reprogramada`) | 5 del mismo tipo y la mitad movidas 2 veces o más | Nada |
| Personas y lugares | Nombres junto a "con", "en", "mi" | 3 menciones en 30 días, o si tú lo dices | Los toma tal cual |
| Qué preguntas saltas | Saltos o cortes por tipo y pregunta | 3 seguidos: deja de hacerla | La hace |
| Tu respuesta usual | Últimas 5 respuestas a la misma pregunta | 4 iguales: sale primera | Orden normal |

Los números son un punto de partida razonado, no medido: se ajustan con tu uso.

Tres cuidados:

- **La hora en que marcas no es la hora en que lo hiciste.** Si marcas cinco
  tareas juntas en la noche, no cuentan para las horas buenas.
- **Aprender cambia lo que ofrece, nunca lo que guarda.** Pone primero tu
  respuesta usual, pero no la elige por ti.
- **Olvida.** Pesa solo lo de los últimos 90 días.

A una tarea terminada al día, la primera duración confiable llega en unas tres
o cuatro semanas, y las horas buenas, en un mes o más. Lo primero que se nota
es que deja de hacer las preguntas que saltas.

### Ver, corregir y borrar

Todo en "Lo que Matix aprendió", en dos grupos: **Ya seguro** y **Todavía
mirando** (con cuánto le falta). Cada línea dice de dónde salió ("lo medí en 6
trámites") y tiene Corregir y Borrar; abajo, Borrar todo. Lo que tú corriges
manda sobre los conteos.

**Ojo con borrar:** la bitácora (0072) guarda 30 días una copia de todo lo que
se borra, y el respaldo diario también tiene su copia. Las tablas nuevas de
aprendizaje deben quedar fuera de la bitácora, y la pantalla debe decir que el
respaldo tarda en renovarse.

## 3. ¿Conviene un LLM?

Consultado el 25-dic-2026 en páginas oficiales. No se probó ningún servicio, no
se creó ninguna cuenta y no se envió ningún dato tuyo.

### Para qué serviría

Solo para dos cosas que las reglas hacen a medias: entender una respuesta muy
enredada y proponer pasos para algo que no está en las plantillas. No para
decidir, guardar ni borrar. Las fechas, montos y huecos los seguirían
calculando las reglas, porque un modelo se equivoca con mucha seguridad.

### (a) Dentro del teléfono

| | Requisitos | Tamaño | Español | Para ti |
|---|---|---|---|---|
| Gemini Nano (Android, ML Kit) | Solo modelos en lista. Por ejemplo, de Honor: 600 Pro, Magic 7, Magic 7 Pro, Magic 7 RSR, Magic 8 Pro, Magic V5, Magic V6, MagicPad 4 [1] | Lo descarga y maneja el sistema | La guía no publica una lista de idiomas para este uso; habría que medirlo | **Depende de tu modelo exacto**, que no está anotado en el repo. Un Honor 400 Pro no alcanza: solo está en la lista de resumir y corregir, no en la de instrucciones libres |
| Gemma 4 E2B (Android o iPhone, LiteRT-LM) | Sin lista cerrada; en un Galaxy S26 Ultra usa de 0.7 a 1.7 GB de memoria [2] | 2.58 GB que se bajan aparte | Google anuncia más de 140 idiomas [3] | Posible en gama alta; en gama media, lento o se cierra |
| Apple Foundation Models (iPhone) | iPhone 15 Pro en adelante, con Apple Intelligence encendido [4] | Hasta 8 GB del sistema, 14 GB en los más nuevos [5] | Sí, en la lista oficial [5] | Solo si el iPhone es de esos |

Gemini Nano, además, tiene un límite de uso por app y no corre con la app en
segundo plano [1]. Son dos integraciones distintas, una por sistema, y cada una
cambia de modelo cuando se actualiza el teléfono.

### (b) Nube gratuita

| | Límite | Qué hacen con lo que mandas |
|---|---|---|
| Gemini, nivel gratis | Para los modelos de texto ya no publican la cifra: se ve en tu cuenta [6] | Lo usan para mejorar sus productos, lo pueden leer personas, y la misma página pide **no mandar información personal** [7] |
| Groq, plan gratis | 10 pedidos por minuto y 100 al día en los modelos abiertos de texto [8] | Por defecto no guarda el contenido, salvo para fallas o abuso, hasta 30 días [9] |

Gemini gratis queda descartado para Matix: tu agenda y tu plata son justo lo que
piden no mandar. Groq gratis alcanza en cantidad (100 al día), pero el límite y
los modelos cambian sin aviso.

### (c) Nube de pago

Supuesto, no medido: 20 conversaciones al día con 3 pedidos cada una son 1,800
al mes, a 1,500 tokens de entrada y 200 de salida: 2.7 millones y 0.36 millones.

| Modelo | Precio por millón (entrada / salida) | Al mes |
|---|---|---|
| Claude Haiku 5.5 [10] | $0.10 / $0.50 | $0.45 |
| GPT-6 Luna [11] | $0.10 / $0.50 | $0.45 |
| Gemini 3.5 Flash-Lite [12] | $0.30 / $2.50 | $1.71 |
| Claude Sonnet 5.6 [10] | $2 / $10 | $9.00 |

- Aunque el uso real sea el triple, los dos primeros quedan bajo 1.50 dólares al
  mes. Claude pide cargar 5 dólares como mínimo [10].
- Ni la API de OpenAI ni la de pago de Google entrenan con tus datos [7][13].
  OpenAI los guarda hasta 30 días por seguridad [13]; Anthropic los borra
  dentro de 30 días, con excepciones [14].
- Los planes Claude Max y Ultra incluyen crédito mensual para la API (100 y 200
  dólares), que se vence cada mes [15]. Si tienes uno, el costo extra sería
  cero.
- Tu plan de ChatGPT no sirve para esto: hasta donde sé, la API se cobra aparte.
  No lo verifiqué hoy.

**La clave no puede ir dentro de la app**, porque cualquiera la saca del APK.
Iría en una Edge Function de Supabase, como las tres que Matix ya usa; el plan
gratis incluye 500,000 llamadas al mes [16]. No depende de tu PC, pero sí es una
pieza en la nube más. Y como la app no tiene login, quien saque la clave pública
de la app podría llamarla: haría falta un tope de gasto en la cuenta y un máximo
de llamadas por día.

### Comparación

| | Reglas | En el teléfono | Nube gratis | Nube de pago |
|---|---|---|---|---|
| Entender frases normales | Muy bien | Bien, por medir | Muy bien | Muy bien |
| Respuestas enredadas, pasos nuevos | Regular | Regular, por medir | Bien | Muy bien |
| Privacidad | Total | Total | Mala (Gemini) o aceptable (Groq) | Aceptable |
| Sin internet | Sí | Sí | No | No |
| Costo | 0 | 0 | 0 | De 0.45 a 9 dólares al mes |
| Mantenimiento | Bajo | Alto: dos sistemas | Medio: cambian las reglas | Medio |

Las filas de calidad son mi criterio; no hay una medición propia.

### Recomendación

1. **Etapas 1 a 4 sin LLM.** Dan casi todo lo que pediste y crean el historial.
2. **Decidir con números.** Tras un mes de uso, mirar cuántas respuestas no se
   entendieron. Si son menos de 1 de cada 10, un LLM no se va a notar.
3. **Si hace falta:** primero el del teléfono si tu Android está en la lista,
   porque es gratis, privado y sin internet. Si no está, uno de pago barato con
   tope de gasto. Nunca Gemini gratis.
4. En cualquier caso: apagado de fábrica, un interruptor en Ajustes, y si falla
   o tarda más de 2 segundos sigue la regla de siempre.

La elección es tuya. Seguir en cero IA es una respuesta completa, no una versión
recortada.

## 4. Diez conversaciones

"Hoy" es jueves 17 de diciembre, 10 am, con una agenda inventada. Son las mismas
de la maqueta. Entre corchetes, los botones.

### 1. Un trámite (sale bien)

- **Tú:** tengo que renovar mi dni
- **Matix:** Guardado: Renovar mi DNI. ¿Cuándo lo haces? En tu agenda hay espacio: [Mañana, 11 am · Sábado 19, 12:30 pm · No sé · Así está bien]
- **Tú:** Mañana, 11 am
- **Matix:** Mañana, 11 am, anotado. ¿Ya tienes todo lo que piden? [Sí, todo · Me falta algo · No sé · Así está bien]
- **Tú:** Me falta algo
- **Matix:** Te puse un paso antes: juntar lo que piden. Quedó así: Renovar mi DNI, mañana, 11 am. Con un paso.

Se guarda: tarea o evento «Renovar mi DNI»; tipo «Trámite»; fecha «mañana, 11 am»; paso 1 «Juntar lo que piden».  
Se cuenta: cuándo, toque; si tiene todo, toque.

### 2. Una entrega (le separa un rato)

- **Tú:** tengo que entregar un informe de estadística
- **Matix:** Guardado: Entregar un informe de estadística. ¿Para cuándo es? [Mañana · Lunes · Fin de mes · No sé · Así está bien]
- **Tú:** el 22
- **Matix:** Martes 22, anotado. ¿Cuánto crees que te toma? [1 hora · 2 horas · 4 horas · No sé · Así está bien]
- **Tú:** 2 horas
- **Matix:** Te separo un rato. ¿Cuál? [Mañana, 11 am · Sábado 19, 12:30 pm · Así está bien]
- **Tú:** Mañana, 11 am
- **Matix:** Separado: mañana, 11 am. Quedó así: Entregar un informe de estadística, martes 22.

Se guarda: tarea o evento «Entregar un informe de estadística»; tipo «Entrega»; fecha «martes 22»; rato separado «mañana, 11 am»; tú calculas «2 h».  
Se cuenta: fecha límite, voz; cuánto toma, toque; rato libre, toque.

### 3. Ya lo dijiste todo (no pregunta nada)

- **Tú:** tengo una reunión con mi asesor el lunes a las 5 pm en la universidad
- **Matix:** Guardado: Reunión con mi asesor, lunes 21, 5 pm, Universidad. No me falta nada.

Se guarda: tarea o evento «Reunión con mi asesor»; tipo «Reunión»; fecha «lunes 21, 5 pm»; lugar «Universidad».  
Se cuenta: nada, no hubo preguntas.

### 4. Algo grande (lo parte en pasos)

- **Tú:** tengo que hacer mi tesis
- **Matix:** Guardado: Hacer mi tesis. ¿Para cuándo lo quieres listo? [Fin de mes · 30 de enero · No sé · Así está bien]
- **Tú:** 30 de enero
- **Matix:** Sábado 30 de enero, anotado. ¿Por dónde empiezas? Elige uno o dime el tuyo. [Escribir el tema en una frase · Juntar cinco fuentes · Armar el índice · Así está bien]
- **Tú:** Juntar cinco fuentes
- **Matix:** Para empezar te separo un rato. ¿Cuál? [Mañana, 11 am · Sábado 19, 12:30 pm · Así está bien]
- **Tú:** Mañana, 11 am
- **Matix:** Separado: mañana, 11 am. Quedó así: Hacer mi tesis, sábado 30 de enero. Con un paso.

Se guarda: tarea o evento «Hacer mi tesis»; tipo «Proyecto grande»; fecha «sábado 30 de enero»; rato separado «mañana, 11 am»; paso 1 «Juntar cinco fuentes».  
Se cuenta: fecha límite, toque; primer paso, toque; rato libre, toque.

### 5. Lo cortas (así está bien)

- **Tú:** tengo que comprar un regalo
- **Matix:** Guardado: Comprar un regalo. ¿Cuándo lo haces? En tu agenda hay espacio: [Mañana, 11 am · Sábado 19, 12:30 pm · No sé · Así está bien]
- **Tú:** Así está bien
- **Matix:** Quedó así: Comprar un regalo.

Se guarda: tarea o evento «Comprar un regalo»; tipo «Compra».  
Se cuenta: cuándo, corte.

### 6. Respuesta rara (sale mal)

- **Tú:** tengo que llamar al banco
- **Matix:** Guardado: Llamar al banco. ¿Cuándo la haces? Tienes libre: [Hoy, 10:30 am · Mañana, 11 am · No sé · Así está bien]
- **Tú:** azul
- **Matix:** Eso no lo pesqué. ¿Cuándo la haces? Tienes libre: [Hoy, 10:30 am · Mañana, 11 am · No sé · Así está bien]
- **Tú:** jajaja
- **Matix:** No te sigo, y no quiero marearte. Quedó así: Llamar al banco.

Se guarda: tarea o evento «Llamar al banco»; tipo «Llamada».  
Se cuenta: cuándo, no entendí.

### 7. Cambias de tema (sale mal)

- **Tú:** tengo que pagar la luz
- **Matix:** Guardado: Pagar la luz. ¿Cuándo vence? [Mañana · Lunes · Fin de mes · No sé · Así está bien]
- **Tú:** ah, y gasté 20 en taxi
- **Matix:** Anotado aparte: Gasto de S/ 20.00: taxi. Volviendo a lo tuyo: ¿Cuándo vence? [Mañana · Lunes · Fin de mes · No sé · Así está bien]
- **Tú:** el 22
- **Matix:** Martes 22, anotado. ¿Toca cada mes? [Sí, cada mes · Solo esta vez · Así está bien]
- **Tú:** Sí, cada mes
- **Matix:** Quedó así: Pagar la luz, martes 22, cada mes.

Se guarda: tarea o evento «Pagar la luz»; tipo «Pago»; fecha «martes 22»; se repite «cada mes»; aparte «Gasto de S/ 20.00: taxi».  
Se cuenta: fecha límite, voz; si se repite, toque.

### 8. No sé (sale mal)

- **Tú:** quiero organizar una fiesta
- **Matix:** Guardado: Organizar una fiesta. ¿Para cuándo lo quieres listo? [Fin de mes · 30 de enero · No sé · Así está bien]
- **Tú:** no sé
- **Matix:** Normal, lo dejo sin fecha y te lo muestro el domingo en la revisión. ¿Por dónde empiezas? Elige uno o dime el tuyo. [Hacer la lista de invitados · Elegir fecha y lugar · Fijar cuánto gastar · Así está bien]
- **Tú:** Elegir fecha y lugar
- **Matix:** Para empezar te separo un rato. ¿Cuál? [Mañana, 11 am · Sábado 19, 12:30 pm · Así está bien]
- **Tú:** Así está bien
- **Matix:** Quedó así: Organizar una fiesta. Con un paso.

Se guarda: tarea o evento «Organizar una fiesta»; tipo «Proyecto grande»; paso 1 «Elegir fecha y lugar».  
Se cuenta: fecha límite, no sé; primer paso, toque; rato libre, corte.

### 9. Cierras a medias (no se pierde)

- **Tú:** tengo un viaje a cusco
- **Matix:** Guardado: Viaje a Cusco. ¿Qué día sales? [Sábado · 30 de diciembre · No sé · Así está bien]
- *Cierras la app a medias. Vuelves en la noche.*
- **Matix:** Te guardé «Viaje a Cusco». Quedó una duda: ¿Qué día sales? [Sábado · 30 de diciembre · No sé · Así está bien]
- **Tú:** 30 de diciembre
- **Matix:** Miércoles 30, anotado. ¿Te armo la lista de antes de salir? [Sí, ármala · No, gracias · Así está bien]
- **Tú:** Sí, ármala
- **Matix:** Quedó así: Viaje a Cusco, miércoles 30. Con 3 pasos.

Se guarda: tarea o evento «Viaje a Cusco»; tipo «Viaje»; fecha «miércoles 30»; paso 1 «Comprar pasajes»; paso 2 «Ver dónde quedarme»; paso 3 «Hacer la maleta».  
Se cuenta: día y hora, toque; lista previa, toque.

### 10. Vuelve después (¿qué te frenó?)

- **Matix:** ¿Cómo te fue con «Renovar mi DNI»? [Listo · A medias · No pude · Ahora no]
- **Tú:** No pude
- **Matix:** Pasa. ¿Qué te frenó? [No me dio el tiempo · Me faltó algo · No dependía de mí · No tenía ganas]
- **Tú:** No me dio el tiempo
- **Matix:** Entonces le separo un rato de verdad. Tienes libre mañana, 11 am. [Sí, sepáralo · Otro día · Ahora no]
- **Tú:** Sí, sepáralo
- **Matix:** Separado: mañana, 11 am.

Se guarda: tarea o evento «Renovar mi DNI»; tipo «Trámite»; rato separado «mañana, 11 am».  
Se cuenta: cómo te fue, toque; qué te frenó, toque.

## 5. Plan por etapas

Cada etapa sirve sola y se puede parar después de cualquiera. Los números de
migración se toman al momento: el siguiente libre hoy es 0124.

### Etapa 1. La pregunta justa

Guarda al instante y hace **una** pregunta, la que más falta: cuándo. Ofrece
ratos libres reales y "Así está bien". Maneja la respuesta rara, el "no sé", el
cambio de tema y el cierre a medias. Funciona en la hoja de anotar y en el chat.

- **Archivos nuevos:** `asistente/conversar/tipo_de_asunto.dart` (los ocho
  tipos), `plan_preguntas.dart` (qué falta), `conversacion.dart` (el ir y venir,
  sin pantalla ni red) y `conversacion_abierta.dart` (lo que quedó a medias, en
  el teléfono).
- **Se tocan:** `captura_sheet.dart`, `matix_chat_local.dart` (ya tiene
  preguntas pendientes con `_Espera`) y `mover_hueco.dart`. Se reusan `entender`,
  el lector de fechas (`fechas_ampliadas.dart`) y `siguienteHueco`.
- **Migración aditiva:** `conversa_respuestas` (tipo, pregunta, cómo respondió,
  segundos, tarea). Guarda cómo respondiste, no lo que dijiste. Sin la bitácora.
- **Pruebas:** un banco nuevo de conversaciones completas en `docs/fixtures`
  (las diez de aquí y otras 40), con un grupo reservado que no se mira al
  programar; que cerrar en cualquier punto no pierda nada; que los bancos de voz
  actuales no bajen.
- **Riesgo:** volver lento lo que hoy es rápido. Por eso la hoja queda guardada
  y lista para cerrarse antes de la pregunta.

### Etapa 2. Volver después

"¿Cómo te fue?", "¿cuánto te tomó?" y "¿qué te frenó?" en Hoy.

- **Archivos:** `asistente/conversar/seguimiento.dart` y su hoja. Sin avisos.
- **Migración aditiva:** `tarea_seguimiento` (tarea, tipo, resultado, minutos,
  freno, hora real).
- **Pruebas:** nunca dos tarjetas a la vez, cero notificaciones, "Ahora no" dura
  todo el día.
- **Riesgo:** sentirse vigilado. El tono no reclama y se apaga en Ajustes.

### Etapa 3. Las otras preguntas y partir en pasos

Segunda y tercera pregunta por tipo, separar el rato con la duración, y los
primeros pasos de algo grande.

- **Archivos:** `plan_preguntas.dart`, `plantillas_arbol.dart` (primeros pasos),
  `mover_hueco.dart` (pasarle la duración a `siguienteHueco`, que ya la acepta).
- **Migración:** ninguna; usa subtareas y el bloque de la tarea.
- **Pruebas:** nunca más de tres preguntas; el rato nunca choca con la agenda ni
  cae después de la fecha límite.
- **Riesgo:** cansar. Si en la etapa 1 cortas mucho, esta se reduce.

### Etapa 4. Lo que aprende

- **Archivos:** `asistente/aprendizaje/conteos.dart` (reglas puras) y la pantalla
  Atajos, "Lo que Matix aprendió".
- **Migración aditiva:** `matix_sabe` (clave, valor, si lo dijiste tú o se contó,
  si lo borraste). Lo borrado no vuelve a aparecer solo.
- **Pruebas:** no afirma nada bajo el mínimo; corregir manda sobre contar; borrar
  todo deja a Matix como el primer día; una noche de marcar todo junto no cambia
  las horas buenas.
- **Riesgo:** aprender mal con pocos datos. Por eso "Todavía mirando" se ve pero
  no se usa.

### Etapa 5. LLM (DESCARTADA el 26-dic-2026)

Un "ayudante" con una sola puerta: recibe la frase y devuelve campos conocidos,
que las reglas revisan antes de usarlos. Archivos, permisos y costo según la
opción de la sección 3. Se compara contra el mismo banco reservado; si no mejora
claramente, no se queda.

## 6. Cómo saber si ayuda o molesta

| Señal | Ayuda | Molesta |
|---|---|---|
| Preguntas respondidas | 6 de cada 10 o más | Menos de 4 de cada 10: se quita la que más saltas |
| "Así está bien" en la primera | Menos de 3 de cada 10 | Más de la mitad en una semana: vuelve a solo guardar |
| Tareas nuevas con fecha | Sube frente a hoy | Igual |
| Respuestas no entendidas | Menos de 1 de cada 10 | Más: se corrige el motor o se mira el LLM |
| Tiempo por respuesta | Unos 3 segundos | Más de 8 |

Se revisa a las dos semanas y al mes, con al menos 30 preguntas hechas. Las
cifras son metas iniciales. Y siempre hay un interruptor: "Matix me pregunta lo
que falta".

## 7. Decisiones de Gian

1. **¿Va la etapa 1?** Recomendado: sí.
2. **¿Un aviso al día con "¿cómo te fue?"**, o solo verlo en
   Hoy? Recomendado: solo en Hoy al inicio.
3. **LLM:** seguir sin IA y decidir en un mes con números (recomendado), o
   dejarlo cerrado del todo.
4. **Dato que falta:** el modelo exacto de tu Android (Ajustes, Acerca del
   teléfono) y el de tu iPhone. Solo sirve para la decisión 3.

## Fuentes (25-dic-2026)

1. [ML Kit GenAI: equipos, cuota y segundo plano](https://developers.google.com/ml-kit/genai) (actualizada el 14-dic-2026)
2. [Gemma 4 en LiteRT-LM](https://ai.google.dev/edge/litert-lm/models/gemma-4) (24-nov-2026)
3. [Gemma 4 en el teléfono, blog de Google](https://developers.googleblog.com/bring-state-of-the-art-agentic-skills-to-the-edge-with-gemma-4/) (leída por el resumen del buscador)
4. [Apple: equipos con Foundation Models](https://developer.apple.com/documentation/foundationmodels/detecting-available-apple-foundation-models)
5. [Apple Intelligence: requisitos e idiomas](https://support.apple.com/en-us/121115)
6. [Gemini API: límites](https://ai.google.dev/gemini-api/docs/rate-limits)
7. [Gemini API: términos](https://ai.google.dev/gemini-api/terms) (vigentes desde el 23-mar-2026)
8. [Groq: límites](https://console.groq.com/docs/rate-limits)
9. [Groq: tus datos](https://console.groq.com/docs/your-data)
10. [Claude: precios](https://platform.claude.com/docs/en/about-claude/pricing)
11. [OpenAI: precios](https://developers.openai.com/api/docs/pricing.md)
12. [Gemini API: precios](https://ai.google.dev/gemini-api/docs/pricing)
13. [OpenAI: tus datos](https://developers.openai.com/api/docs/guides/your-data.md)
14. [Anthropic: cuánto guardan los datos](https://privacy.claude.com/en/articles/7996866-how-long-do-you-store-my-organization-s-data)
15. [Claude: créditos de API en Max y Ultra](https://platform.claude.com/docs/en/about-claude/api-credits-for-subscribers)
16. [Supabase: precio de Edge Functions](https://supabase.com/docs/guides/functions/pricing)
