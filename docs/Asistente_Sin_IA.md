# Asistente de Matix sin IA

Pedido de Gian (16-dic-2026): un asistente SIN IA pero muy bien programado,
que entienda pedidos como "agéndame esto a tal hora" y lo ponga en su Google
Calendar, y que responda preguntas. Gratis, sin servidor propio, funcionando
sin la PC.

## 1. Qué es posible sin IA (honesto)

| Tipo de pedido | Sin IA | Cómo |
|---|---|---|
| Acciones sobre lo suyo: agendar, recordar, mover, cancelar, completar, anotar gasto/comida/agua/sueño/entreno | Sí, muy bien | Gramática de verbos + entidades + memoria de contexto |
| Preguntas sobre sus datos: "¿qué tengo mañana?", "¿cuánto gasté esta semana?", "¿cuándo vence la luz?", "¿cómo voy con mis metas?", "¿cuánto dormí?" | Sí, muy bien | Plantillas de pregunta → consulta a Supabase → respuesta armada |
| Utilidades: hora, fecha, "¿qué día cae el 25?", cuentas ("15% de 80"), conversiones, tipo de cambio, clima | Sí | Cálculo local; clima con Open-Meteo y TC con una API gratis, sin clave |
| Datos generales: "¿quién es X?", "¿qué es la fotosíntesis?" | Parcial | Resumen de Wikipedia en español (API pública gratis) |
| Conversación libre, opinión, redactar, razonar | No | Eso es IA. Se responde honesto y se ofrece guardarlo como apunte |

Regla: Matix nunca queda mudo. Si no entiende, dice qué entendió, propone
2-3 opciones tocables y ofrece guardarlo como apunte o tarea.

## 2. Qué ya existe (no duplicar)

- Fechas en español, hora de Lima: `app/lib/core/comandos/fechas_es.dart`,
  con fixtures compartidas en `docs/fixtures/*.json`.
- Clasificador de la hoja: `features/captura/domain/clasificar_captura.dart`.
- Plata: `features/finanzas/domain/captura_rapida.dart` (gasto, ingreso,
  transferencia, cuenta, categoría) y `FinanzasChat` (preguntas de plata).
- Comida: `features/nutricion/domain/comandos_nutricion.dart` y `NutricionChat`.
- Tareas: `features/tareas/domain/ordenes_tareas.dart` (completar, reabrir,
  mover, borrar, restaurar) y `core/comandos/ruta_rapida.dart`.
- Chat local ya construido y escondido: `features/matix/data/matix_chat_local.dart`
  + `matix_chat_screen.dart`, con `ExtensionChatLocal`, preguntas con opciones
  (`_Espera`) y atajos aprendidos.
- Voz: dictado nativo (`dictado_nativo_service.dart`), TTS y "Oye Matix".
- Google Calendar: Edge Function `google-calendar` con sync en los dos
  sentidos; hoy solo corre al abrir la Agenda o volver a la app (cada 10 min
  como mucho).
- Registro de comandos tipado con riesgo (segura / consecuente / prohibida):
  existe en Python (`cerebro/app/comandos/`), que está apagado.

## 3. Huecos que hay que cerrar

1. Eventos por comando: no se puede agendar, mover ni cancelar eventos desde
   el chat.
2. "Agéndame" no llega a Google al toque: hay que empujar a Google apenas se
   crea, mueve o borra (no esperar al sync).
3. Fechas que hoy devuelven null: "a las 5" sin am/pm (elegir la próxima
   ocurrencia razonable y mostrar la otra como chip), "en 2 horas",
   "en media hora", "el finde", "esta semana", "de 3 a 5" (rango = duración),
   "por 2 horas", recurrencia ("cada lunes", "todos los días a las 7",
   "cada 15 de mes").
4. Referencias: "muévelo a las 6", "cancela lo de mañana", "ponle aviso",
   "el de Juan" → memoria de la última cosa creada o nombrada, y búsqueda
   difusa por título/persona/día.
5. Preguntas de agenda: "¿qué tengo mañana?" solo cuenta tareas, no eventos;
   falta "¿cuándo es X?", "¿estoy libre el jueves a las 4?", "¿cuándo vence X?".
6. No hay un registro único de comandos en Dart: cada área tiene su parser.

## 4. Arquitectura propuesta

Todo en el teléfono, en Dart, sin red salvo para guardar y para utilidades.

1. **Normalizar**: minúsculas, sin tildes para comparar, quitar muletillas
   ("oye matix", "por fa", "porfa", "este"), números en palabras a dígitos
   ("cinco y media" → 5:30), sinónimos peruanos ("yapéale", "chamba",
   "jato", "almuerzo").
2. **Separar** pedidos compuestos: "agéndame dentista el lunes a las 10 y
   recuérdame llevar las placas" → dos comandos.
3. **Detectar intención** con un registro único `ComandoMatix` en Dart
   (port del registro de Python): cada comando declara verbos, sustantivos
   del dominio, entidades que necesita, riesgo y handler. Se puntúan los
   candidatos (verbo + dominio + entidades presentes) y gana el mejor; si dos
   empatan, se pregunta con opciones.
4. **Extraer entidades**: fecha/hora/duración/recurrencia (`fechas_es`
   extendido), monto/cuenta (`captura_rapida`), persona ("con Juan"), lugar
   ("en la oficina"), título (lo que sobra, limpio).
5. **Resolver referencias** con una memoria corta de conversación (último
   objeto creado o mencionado, último día dicho) y búsqueda difusa.
6. **Confirmar** según riesgo: segura (crear, consultar) se hace y se muestra
   con Deshacer; consecuente (borrar, cancelar evento con invitados, mover
   varios) pide un toque de confirmación.
7. **Ejecutar** por el handler del registro, que es lo mismo que usa la UI
   (una sola fuente de verdad). Eventos: guardar y empujar a Google al toque.
8. **Responder** con plantillas en tú peruano, con variación para no sonar a
   robot, y chips para corregir lo dudoso ("¿5 pm o 5 am?", "cambiar día").
9. **Aprender sin IA**: cuando Gian corrige (cambia el tipo, la hora o la
   categoría), se guarda la regla ("'chamba' = trabajo", "'la U' = curso X")
   en una tabla de alias y la próxima vez sale bien.

Preguntas: un catálogo de plantillas ("qué tengo + [día]", "cuánto gasté +
[periodo] + [categoría]", "cuándo es/vence + [cosa]", "estoy libre + [día/hora]",
"cómo voy con + [meta/sueño/comida/entreno]") que arma la consulta y la frase.

## 5. Calidad: cómo sabremos que "entiende muy bien"

- Un banco de frases reales en `docs/fixtures/asistente_es.json`: mínimo 400
  pedidos con su resultado esperado (intención, entidades, respuesta), que
  crece con cada pedido que Matix no entienda.
- Meta: 95 % de aciertos en el banco antes de encenderlo; cada fallo real que
  Gian reporte se vuelve un caso nuevo.
- Lo no entendido se guarda (solo en su base, sin logs) para revisarlo y
  agregar reglas.

## 6. Interfaz

- Se enciende el chat que ya existe como "Pregúntale a Matix" (flag nuevo
  `asistenteLocal`, separado de `chatIaActivo`). El botón "Conversar · Pronto"
  pasa a estar activo.
- Mismo cuadro sirve para escribir o hablar (micrófono y "Oye Matix").
- Respuestas cortas con tarjetas tocables (el evento creado, la lista de
  mañana, el gasto) y Deshacer.
- La hoja de captura sigue igual de rápida; el asistente es para pedir y
  preguntar.

## 7. Fases

1. Registro `ComandoMatix` en Dart + port de lo existente (tareas, plata,
   comida) sin cambiar comportamiento; fixtures de paridad.
2. Eventos por comando (agendar, mover, cancelar, cambiar duración) + empuje
   inmediato a Google Calendar.
3. Fechas nuevas (am/pm por contexto, "en 2 horas", rangos, finde,
   recurrencia) y referencias ("muévelo", "lo de mañana").
4. Preguntas sobre sus datos (agenda completa, vencimientos, libre/ocupado,
   metas, sueño, entreno).
5. Utilidades (hora, cuentas, conversiones, clima, tipo de cambio, Wikipedia).
6. Aprender de correcciones + banco de 400 frases al 95 % → encender
   "Pregúntale a Matix".

Reparto sugerido: SIN-IA (registro, parser, preguntas, utilidades, banco de
frases), CALENDARIO (eventos por comando y empuje a Google), APP (encender el
chat y la voz). Cada área conecta sus comandos al registro.

## 8. Registro ComandoMatix (fase 1 hecha)

Código: `app/lib/features/asistente/registro/comando_matix.dart`.

- `ComandoMatix(nombre, dominio, descripcion, riesgo, reconocer, handler,
  verbos, sustantivos, entidades, tablas, ejemplos, prioridad, grupo)`.
- `reconocer: (String mensaje, DateTime ahoraLima) => Reconocimiento?` es
  PURO (sin red ni base). `Reconocimiento(comando, entidades, puntaje, dato)`;
  `dato` lleva el objeto ya parseado para que el handler no reparsee.
- `handler: (Reconocimiento r, ContextoComando ctx) async => ChatTurno?`;
  `ctx.mensaje` es la frase original y `ctx.ahora` la hora de pared en Lima.
  Devolver null = "no era para mí": el registro prueba el siguiente.
- Orden: prioridad, luego puntaje, luego orden de registro. Prioridades del
  chat: extensiones (plata 1000, comida 990), comandos de otras áreas (los
  que pasen; para ganarle a tareas usar 100 a 999), tareas y apuntes 100,
  órdenes sobre tareas 90, aclarar a. m./p. m. 10.
- Riesgo: `segura` se hace y se muestra con Deshacer; `consecuente` el
  handler pide confirmar con `BloqueOpciones`; `prohibida` el registro nunca
  la ejecuta.
- Cómo se conecta un área: `MatixChatLocal(comandos: [...])` en
  `matix_chat_providers.dart`, o una extensión que implemente
  `ExtensionConComandos` (como `FinanzasChat` y `NutricionChat`).
- Paridad: `test/features/asistente/paridad_test.dart` contra
  `docs/fixtures/asistente_paridad.json` (87 turnos grabados antes del
  registro): el chat responde idéntico.

## 9. Tubería de entendimiento (fase 2 hecha)

Código: `app/lib/features/asistente/nlu/` y
`app/lib/features/matix/data/matix_chat_local_asistente.dart`.

- `prepararFrase` (normalizar.dart) quita el llamado, las muletillas, la
  cortesía y el "pe/pues" final, traduce jerga peruana (lucas, chamba, pa,
  q, mñn, finde, la U) y pasa números en palabras a cifras, incluidas horas
  dichas ("cinco y media" → 5:30, "menos cuarto", "la una"). El atajo
  aprendido se busca primero con la frase original y luego con la limpia.
- `separarCompuesto` (compuestos.dart) parte en y/además/también/luego/
  después/coma/punto y coma solo si sigue un verbo de acción. El chat lo
  aplica solo si cada parte tiene candidato; responde todo junto y el
  Deshacer combinado revierte en orden inverso.
- Empate: si los dos mejores candidatos tienen la misma prioridad y puntaje
  y son de grupos distintos, pregunta con opciones (`registro.empate`).
- Memoria corta (memoria.dart): recuerda la última tarea tocada o creada y
  el día mencionado, 30 minutos. Sirve para "muévelo / bórralo /
  complétalo / reábrelo" y para "lo de mañana", "lo de Juan".
- Búsqueda difusa (difuso.dart): si un nombre no calza exacto, ofrece el
  más parecido (umbral 0,6) y pregunta "¿Te refieres a X?".
- Consecuente: borrar (una o varias) siempre confirma Sí/No antes de
  tocar nada. Completar, reabrir, mover, restaurar y crear dejan Deshacer.
- `ContextoComando.memoria` llega a todos los handlers: CALENDARIO puede
  recordar el evento creado (`memoria.recordar(Referente(tipo: 'evento',
  ...))`) para que "muévelo" funcione también con eventos.

## 10. Fechas ampliadas (fase 3 hecha)

Código: `app/lib/core/comandos/fechas_ampliadas.dart`; fixtures
`docs/fixtures/fechas_ampliadas.json` (59 casos, se regraban con
`--dart-define=GRABAR_FECHAS=true` y se revisan a mano). `fechas_es.parsear`
NO cambia: sigue estricto y en paridad con Python. Las fixtures nuevas son
solo de la app porque el cerebro ya no corre.

- `interpretarFecha(texto, ahoraLima) → LecturaFecha?` con `inicio`, `fin`,
  `alternativa`, `recurrencia` (`RecurrenciaLeida`: diaria/semanal/mensual,
  intervalo, díasSemana 1-7, díaMes), `horaSupuesta` y `textoLimpio`.
- «a las 5» sin a. m./p. m.: de 1 a 6 se entiende de la tarde; de 7 a 11, la
  próxima que toque (o de la mañana si el día está fijado); 12 es mediodía.
  La otra lectura va en `alternativa`.
- «en 2 horas», «en media hora», «en hora y media», «dentro de 3 horas».
- «el finde» (sábado; alternativa domingo), «esta semana» (viernes 6 p. m.;
  en el finde, domingo 8 p. m.), «la próxima semana» (lunes), «a fin de mes».
- Rangos «de 3 a 5», «entre las 9 y las 11», «desde las 4 hasta las 6» (si
  cruza el mediodía, «de 9 a 12», empieza en la mañana) y duraciones «por 2
  horas», «durante media hora». Con alternativa, el rango se mueve entero.
- Repetición «cada lunes», «los martes y jueves», «todos los días a las 7»,
  «de lunes a viernes», «cada 15», «cada 2 semanas», «cada mes».
- En el chat: crear tarea con fecha ampliada (prioridad 101) y mover con
  hora sin meridiano dejan un chip con la otra lectura; «de la mañana» o
  «p. m.» justo después también corrige. «Cada lunes», «todos los días» o
  «cada 15» crean la tarea con su `Repeticion`; lo que una tarea no puede
  repetir (varios días a la semana, cada 2 semanas) anota la primera y
  sugiere agendarlo como evento.
- Para CALENDARIO: `borrador_evento.dart` puede pasar a `interpretarFecha`
  para tener rangos (fin) y recurrencia (`RecurrenciaLeida` mapea directo a
  `RecurrenciaEvento`).

## 11. Preguntas sobre sus datos (fase 4 hecha)

Código: `app/lib/features/asistente/consultas/consultas_datos.dart`
(`ConsultasDatos(...).comandos()`, prioridad 600, todo de solo lectura),
enchufado en `matix_chat_providers.dart`. Las fuentes son funciones (tareas,
eventos, noches, sesiones, metas); si una falta, esa pregunta no se
reconoce.

- Agenda completa: «qué tengo mañana», «qué me toca hoy», «mi agenda del
  martes», «cómo viene mi semana», «qué tengo el finde». Junta eventos (las
  series se expanden con `ocurrenciasPara`) y tareas que vencen; hoy avisa
  las vencidas. Sale con `TarjetaLista`.
- «¿Cuándo es / vence / toca X?»: busca por palabras y, si no, parecido;
  de una serie da la próxima; tareas sin fecha o atrasadas lo dicen. «Qué
  día cae el 25» queda para las utilidades.
- «¿Estoy libre / ocupado…?», «¿tengo algo…?»: a una hora (usa las fechas
  ampliadas, con rango si lo dice), en una franja («mañana en la noche») o
  el día entero. Los eventos de todo el día no bloquean, pero se nombran.
- Sueño («cuánto dormí anoche»), entreno («cuánto entrené esta semana»,
  «ya entrené hoy») y metas («cómo voy con mis metas», «cómo va mi meta de
  la bici»). La plata la sigue contestando `FinanzasChat`.
- Respuestas de plantilla en tú, sin markdown ni emojis, rotando variantes.

## 12. Utilidades (fase 5 hecha)

Código: `app/lib/features/asistente/utilidades/` (`calculo.dart` puro y
`utilidades_asistente.dart`, prioridad 650; Wikipedia en 5, al fondo).

- Sin red: hora y fecha de Lima; «qué día cae navidad / el 28 de julio /
  el 25»; «cuántos días faltan para año nuevo» (feriados y fechas comunes
  de Perú, Día de la Madre y del Padre calculados); cuentas («cuánto es el
  15% de 230», «25 x 4», «120 entre 3», «2 elevado a 10», «raíz de 144»,
  «230 más el 18%»); conversiones de largo, peso, volumen y temperatura.
- Con red (sin claves, `UtilidadesAsistente.tiempoLimite` = 6 s): clima de
  Open-Meteo (Lima por defecto, otra ciudad con su geocoding; hoy, mañana,
  «va a llover»), tipo de cambio referencial de open.er-api.com («a cuánto
  está el dólar», «100 dólares a soles») y resumen de Wikipedia en español
  («qué es / quién fue X», con búsqueda si el título no calza y aviso si
  tiene varios significados).
- Sin internet o con tiempo agotado responde «No pude conectarme para ...»;
  nunca se queda mudo. A esas APIs solo viaja lo preguntado (ciudad, tema).

## 13. Aprender de las correcciones y banco de frases (fase 6 hecha)

Banco: `docs/fixtures/asistente_es.json`, 470 pedidos inventados y variados
(jerga peruana, sin tildes, errores de tipeo, como se dicta), con el comando
que debe atenderlos («|» admite dos válidos, lista = compuesto en orden,
vacío = debe decir que no entendió). `test/features/asistente/banco_es_test.dart`
arma el chat completo (tareas, apuntes, agenda, consultas, utilidades, plata y
comida, con repos en memoria y red falsa), mira qué comando respondió
(`RegistroComandos.despachados`) e imprime el %. Meta >= 95 %; hoy 100 %.
Las 129 frases de la segunda tanda (`"tanda": 2`) se midieron ANTES de tocar
los reconocedores: 91,5 %. Ese es el número honesto para frases nuevas.

Lo que el banco destapó y quedó arreglado: «apunta:/anota esto:», «crear
tarea», «agrega a mis pendientes», «muéstrame/cuáles son mis tareas»,
«termina/quita/posterga la tarea», «saca de la papelera», «ya compré el pan»
(completa la tarea si existe; si no, sigue como gasto), «qué tengo agendado»,
«y el sábado qué tengo», «el jueves» dicho un jueves, «mañana temprano»,
«el sábado en la mañana» (antes rompía el parser), «hoy» sin hora pasada las
9, «corre / alarga / dura hora y media» en eventos, «para las 4» al mover,
«18 por ciento», «mis gastos del mes», «cuánto tengo en mis cuentas», «cómo
cerré el mes», «qué tengo por pagar», «hola Matix», «oki/graciass».

Aprender (`features/asistente/aprendizaje/`, offline-first como los atajos):

- `asistente_alias` (0110): «sí» a «¿Te refieres a X?» guarda cómo la nombró;
  elegir la otra hora (chip, «de la mañana», «p. m.») guarda la preferencia de
  esa hora y la próxima vez se usa con el chip al revés; elegir una de dos
  lecturas guarda la elegida y ya no se pregunta. Ajustes > Lo que Matix
  aprendió las muestra («También aprendí») y deja olvidarlas.
- `asistente_no_entendido` (0111): cada frase que no entendió, con sus veces,
  vía `anotar_no_entendido()` (suma atómica). Solo en la base, nunca en logs;
  sin red se junta en la copia local y sube después. Sirve para alimentar el
  banco con pedidos reales.

## 14. Dictar varias cosas de un tiro (motor `asistente/entender`)

Para qué: «gasté 25 en taxi, reunión con Ana el viernes 4pm y comprar pan»
guardaba UN gasto y perdía lo demás. Ahora cada cosa se guarda con lo suyo.
Todo es puro, sin red y sin IA: funciona con la PC apagada.

Tubería (`entender(texto, ahoraPared) → List<Cosa>`):

1. `dicho.dart`: arregla el dictado (tipeos, muletillas, jerga de plata, horas
   y montos hablados) y aplica las correcciones («a las 5, no, mejor a las 6»).
2. `separar.dart`: parte por significado, aunque no haya comas. Ante la duda no
   corta. Varios precios de un mismo verbo salen por separado.
3. `entender.dart`: clasifica cada trozo solo. Los planes miran al futuro y lo
   ya hecho al pasado; el día se hereda («ayer gasté 60 en gasolina y 7 en el
   peaje») y se cuenta desde lo anterior («un día antes»).
4. `guardar_cosas.dart`: `LectorCosas` dice cómo quedaría (vista previa) y
   `GuardadorCosas` guarda con los repositorios de cada área, con su Deshacer.

Regla de oro: nada se pierde ni se inventa. Lo que no calza queda con
`segura: false`: se dice y se ofrece como tarea. Una prueba revisa que ninguna
frase del banco pierda palabras al separar.

Preguntas: primero las formas exactas (`nlu/preguntas.dart`) y, si ninguna
calza, el tema (`nlu/tema_pregunta.dart`): de qué habla, de cuándo y qué quiere
saber. `esPreguntaSuelta` reconoce las que no empiezan como pregunta, para que
nunca acaben guardadas como gasto o tarea. Consultas nuevas: qué comiste un día,
una noche concreta de sueño, tareas vencidas y qué sigue.

Órdenes al revés (`nlu/ordenes.dart`): «ya no va la reunión», «adelanta una
hora la clase», «el vuelo lo reprogramaron para el 5 de enero, muévelo». «Deshaz
lo que acabas de guardar» quita lo último (10 minutos).

Hoja del botón Matix (`features/captura/`): una tarjeta por cada cosa mientras
hablas; se tocan para corregir, se quitan, y un toque guarda todas. Deshacer por
cada una y para todas. Dictado (`dictado_nativo_service.dart`): es-PE (o el
español más cercano), en el teléfono si tiene el idioma, texto en vivo, no corta
en las pausas (hasta 90 s) y entre varias versiones elige la que mejor se
entiende (`alternativas.dart`).

Aprende (`aprendido.dart`), en la misma tabla `asistente_alias`: si cambias la
hora a la otra lectura, esa hora queda preferida; si cambias el tipo de una
tarjeta, lo mismo dicho otro día sale con ese tipo.

Toques contados en el código (falta medir segundos en el teléfono):

| Camino | Antes | Ahora |
|---|---|---|
| Botón Matix: abrir, micrófono, guardar | 3 | 3 |
| Widget Anotar, Voz: abre escuchando, guardar | 2 | 2 |
| Widget Pregúntale, micrófono | abría el chat sin escuchar | 2, abre escuchando |
| Ícono de Matix (Android), Anotar por voz | no existía | mantener, elegir, guardar |

Siri no anota por voz: solo tiene los dos atajos de Sueño.

«Pagué la luz» da por hecho el pago fijo si el monto se parece (Deshacer lo
devuelve) y «me acosté a las 11» completa la noche que solo tenía el despertar.

Préstamos (`finanzas/domain/deudas.dart`, `detectarDeuda` es la única fuente):
prestar, deber, fiar y «me debe», en cualquier orden y con el nombre antes o
después, van a Deudas y nunca a gastos ni ingresos. Si falta quién o cuánto, o
es en dólares, pregunta y no guarda. «Luis me pagó 50» baja su deuda si la hay;
si no, es un ingreso. «Me debe todavía 30» no suma otra deuda. Todo con Deshacer.

Un salto de línea separa siempre (`lineasDichas`), salvo una lista con «:» y una
corrección. Un pago fijo no toma el monto de otra cosa: en «pagué la luz y mi
hermano 100» la luz va por su monto fijo y el resto se muestra sin guardar. Una
oración que no se entiende («y se rompió el foco») va aparte, no al título ni a
la nota de lo anterior.

«Compra pan», «cómprame», «hay que comprar» y «falta comprar» son tareas; «compré»
y «compra de útiles 80» son gastos. Lo que va delante («ah y», «se me olvidó
anotar que», «anota que ayer…») se quita sin perder el día (`normalizar.dart`).

«Cada fin de mes» y «el último día de cada mes» son una sola tarea mensual.
«Cada 15» es el 15 de cada mes. «Quincenal» va al calendario cada 15 días, desde
el próximo 15 o fin de mes. La tarea guarda su
día (`tareas.repeticion_dia`, migración 0123; 31 = el último): 31 ene, 28 feb, 31
mar. Las creadas antes, sin ese dato, avanzan como siempre desde la última fecha.

«Reunión el 10 y el 14 de enero a las 5» son dos eventos (`_variasFechas`): el mes
y la hora dichos una vez valen para todos. «Compré huevos, leche y pan 22 soles» es
un solo gasto con todo en la nota, y «27 en el chifa» conserva «Chifa».

«Del 10 al 14 de enero» es un evento de todo el día con fin. Lo que no se vuelve
una hora exacta («a primera hora», «en la tarde») se queda en el título. «Mañana
no hay clase» ofrece cancelar la clase de ese día si está en el calendario; si
no, queda como apunte.

Cuánto entiende. Una frase vale solo si TODO lo dicho queda con su tipo, día,
hora y monto. «A ciegas» es la primera vez que el motor vio esas frases:

| Banco (frases) | Chat anterior | A ciegas | Tras corregir |
|---|---|---|---|
| reservado (130) | 15,4 % | 80,8 % | 91,5 % |
| final_a (60, todas de varias cosas) | 0 % | 66,7 % | 95,0 % |
| final_b (80) | 11,3 % | 82,5 % | 97,5 % |
| final_c (120, escrito después de corregir) | 16,7 % | 87,5 % | 96,7 % |
| ronda2 (121, préstamos, días seguidos, títulos, compras y repetidos) | no medido | no se midió a ciegas | 100 % |

El número honesto es el de «a ciegas»: 78,1 % en los tres primeros y 87,5 % en
el último. La meta del 95 % no se alcanzó. Para volver a medir hace falta un
banco nuevo: estos ya se miraron y solo cuidan que no se retroceda.

Sigue fallando: frases largas con el verbo implícito («yoga a las 7 y mercado
mañana por pescado»), transferencias a
cuentas que no existen con ese nombre, y platos fuera del catálogo. Casi siempre
lo dice o lo muestra mal en la tarjeta o en la respuesta. Puede omitir un
detalle: «a dieta» junto a un peso.

No hace sin IA: apagar alarmas (las maneja el Reloj), corregir por frase un
movimiento viejo (se toca en Plata), adivinar comidas que no están en el catálogo
ni conversar de temas libres. Cuando no puede, lo dice.

## 15. Matix conversa (`asistente/conversar`, 25-dic-2026)

Primero guarda y después pregunta. Hasta tres preguntas por cosa, de una en una,
con botones, voz o texto, y siempre "Así está bien". Solo si dijo una sola cosa.
Funciona en el chat y en la hoja de anotar (hoja corta tras guardar). Sin IA.

- `asunto.dart`: de qué clase es (trámite, entrega, reunión, compra, pago,
  llamada, viaje, grande, general). `charla.dart`: qué falta según la clase.
- `respuestas.dart`: lee la respuesta (dato, "no sé", salto, corte, cancelar, otra
  cosa). Si no entiende lo dice; a la segunda deja lo guardado y termina.
- `conversador.dart`: el ir y venir. Otra cosa en medio se anota aparte y vuelve a
  la pregunta. A medias queda en el teléfono: el chat la retoma hasta 24 horas.
- `pasos.dart`: primeros pasos de algo grande, editables ("quita el 2", "agrega
  buscar local"). El rato que ofrece sale de `siguienteHueco`, con la agenda real.
- `habitos*.dart`: cuenta respuestas en `asistente_habitos` (0124), sin guardar lo
  dicho. Duración: 5 respuestas, la del medio. Franja: 4 de las últimas 5. Tres
  saltos seguidos callan una pregunta. Categoría: 5 tareas y 80 %; solo se
  ofrece. Ventana de 90 días. Se ve y se olvida en Atajos, donde también está el
  interruptor "Matix me pregunta lo que falta".
- `seguimiento.dart`: "¿Cómo te fue?" en Hoy, de tareas con un rato separado que
  ya pasó. Una a la vez, dos al día, nunca notificación (`AvisoHoy.soloHoy`).

El motor también entiende "para febrero" (fin de ese mes), "no puedo esta semana"
(no ofrece días antes) y "mañana en la tarde" (queda "En la tarde" en la nota).

Bancos nuevos (100 frases y 80 respuestas; el cuarto, 120 y 90), escritos sin mirar el código:

| Banco | A ciegas | Tras corregir |
|---|---|---|
| conversa_reservado_1 | 73,9 % | 98,9 % |
| conversa_reservado_2 | 66,1 % | 96,7 % |
| conversa_reservado_3 | 78,3 % (frases 74 %, respuestas 83,8 %) | 93,3 % |
| conversa_reservado_4 | 91,0 % (frases 89,2 %, respuestas 93,3 %) | 99,5 % |

El número honesto es el último a ciegas: 91,0 %. El cuarto banco (120 frases y 90
respuestas) lo escribió un agente aparte sin leer el código; se selló antes de
corregir y se midió una sola vez. Falla lo que más varía: la clase de asunto en
frases raras.

### Avisos, horas dudosas y frases enteras (26-dic-2026)

- **Mismo aviso previo.** Si la hora llega respondiendo, la tarea avisa 15 minutos
  antes y el evento 10, igual que si la hubiera dicho desde el inicio, en el chat
  y en la hoja de anotar. Deshacer quita también el aviso.
- **¿De la mañana o de la noche?** (`entender/hora_dudosa.dart`). De 6 a 9 sin
  decir la mitad del día: si hay pista (cena, dentista, banco) elige y deja la
  otra a un toque; si no, pregunta con botones. Aprende por asunto en
  `asistente_alias` (tipo `hora`, clave `h7 reunion`): con una respuesta la pone
  primero, con dos iguales ya no pregunta.
- **Una parte del día termina con hora.** "Mañana en la tarde" o "temprano" como
  respuesta deja puesta una hora con su aviso y pregunta cuál, con tres botones.
  Si dice "así está bien", "no sé" o cierra, queda la propuesta y se ve. La hora
  que repite dos veces para ese asunto (`hora_tarde` en `asistente_habitos`) se
  pone sin preguntar, con botones para cambiarla. Salta las horas ocupadas y las
  que ya pasaron.
- **Dicho de una vez no pregunta la hora.** "Llamar al banco mañana en la tarde"
  se guarda con hora y aviso (`GuardadorCosas.guardar` + `Conversador.horasPara`)
  y la respuesta trae botones para cambiarla; la que él elija es la primera que se
  propone la próxima vez. Vale para "en la noche", "temprano", cosas repetidas y
  varias cosas en una frase.
- **Momentos** (`momentos.dart`): "saliendo del trabajo", "antes de clases" sacan
  la hora de la agenda; sin nada de eso ahí no se inventa. Las comidas, dormir y
  levantarse tienen hora fija ("después de almuerzo", 2 pm). Lo que dijo queda en
  la nota.
- **Solo el día** ("mañana llamar al banco"): sin aviso propio; lo cuenta el
  resumen de esa mañana (7 am) y, si se atrasa, el de las 5 pm. Dicho para hoy
  avisa a las 5 pm, o a las 8 pm si llegó tarde a ese aviso.
- **Mover una tarea** desde el chat mueve también su aviso; "para el sábado"
  conserva la hora que tenía.
- **"¿Dónde es?"** Lo que no tiene sentido no se guarda: vuelve a preguntar una
  vez. Lo que no suena a lugar se guarda, lo dice y trae el botón "Quitar lugar".
- **Una sola cosa** (`separar.dart`): "antes que me la corten", o un segundo verbo
  que apunta a lo mismo ("y venderlo", "y llevarla a la oficina"). Siguen siendo
  dos si no concuerda, si nombra a otro ("llamarlo a Luis") o si cada lado trae su
  propio día.
- **Clase de asunto** (`asunto.dart`): se mira cómo se arma la frase. Verbo de
  crear más algo que se levanta o es propio, juntar para algo, cambiar un hábito
  o una meta con número es algo grande. El objeto decide cuando el verbo sirve
  para varias cosas ("pasarle la plata" o "la voz").

### Pagos, deudas con fecha y metas (26-dic-2026)

Motor en `entender/plata_y_metas.dart`; las fechas de plazo ("para marzo", "antes
del 22") en `core/comandos/plazo_dicho.dart`.

- **Pagos por hacer.** "Mañana pago 80 de internet" y "cada mes pago 45 de Netflix"
  crean un pago programado de Plata con su aviso, no una tarea. Pregunta solo el
  monto o el día que falte; "no sé cuánto" lo deja como tarea. Si el pago fijo ya
  existe lo reconoce: no lo repite, y solo le cambia el monto o el día si dijo otro.
- **Deudas con fecha**, en los dos sentidos, con vencimiento y aviso. Si falta de
  quién es, basta contestar el nombre y se conserva el día. En dólares se guardan en
  soles con la nota "US$ 30". Decir otra vez la misma deuda con fecha le pone el día.
- **Metas.** De ahorro ("quiero ahorrar 500 para marzo") o generales (12 libros, 4
  veces por semana). Siempre se ven antes de guardar; si duda entre meta y tarea,
  dos botones. Un encargo con número ("cotizar 3 laptops") sigue siendo tarea.
- **Hoja de anotar.** Al guardar varias cosas dice cada una con su cuándo (más de
  cuatro: las tres primeras y "y 2 más"). La hora que Matix propone se ve en la
  tarjeta antes de guardar y es la que queda, salvo que se apague el aviso.
- **Deshacer** quita también el aviso; si solo cambió algo, lo deja como estaba.
- "2 mil" y "2 mil 500" ya son 2000 y 2500 (antes "gasté 2 mil" se anotaba mal).

Banco `plata_metas_ciego.json`: 90 frases escritas por un agente que no leyó el
código. **A ciegas, sin tocar el motor: 72,2 % (65 de 90)**; tras corregir con esas
mismas frases, 98,9 %, que ya no mide lo que pasará con frases nuevas. La prueba
exige 97 % para que no retroceda. En los bancos viejos, "pagar X cada mes" cuenta
como bueno si queda como pago con su día y su repetición.

### Plata dicha: tres rondas a ciegas (26-dic-2026)

`entender/plata_dicha.dart`. `aclararPlata` completa lo sobreentendido antes de
separar ("le presté 20 a Ana y 30 a Luis", "alquiler 900 el primero y el internet
79 el 7", "me pidió prestado 250 y se los di"). `porRevisar` busca lo que no
cuadra: un monto o un día que nadie usó, un gasto que todavía no hace, algo fiado
leído como gasto, un pedazo suelto. Si hay algo, el chat muestra lo entendido con
"¿Está bien así?" y no guarda hasta que diga que sí.

Tres bancos de 120 frases (30 % trampas), cada uno de un agente que no vio el
código. Grave: guardar con monto, fecha o sentido equivocados, o algo que no era.

| Banco | A ciegas | Graves a ciegas | Tras corregir (ya no a ciegas) | Graves |
|---|---|---|---|---|
| plata_reservado_1 | 81,7 % | 6 | 95,0 % | 0 |
| plata_reservado_2 | 76,7 % | 3 | 95,0 % | 0 |
| plata_reservado_3 | 80,8 % | 4 | 95,8 % | 0 |

El número honesto es el de a ciegas: cerca de 80 %, sin llegar al 90 % buscado.
Falla la forma de decirlo que aún no tiene regla: contar la historia en vez del
dato ("Fiorella puso por mí la entrada, son 160"), dos cosas en una frase con el
segundo verbo callado, y verbos nuevos para juntar plata o fiarse.

### La tarjeta antes de guardar (26-dic-2026)

Con reglas siempre va a fallar alguna frase; lo que se cuida es que el error se vea
antes de guardarse.

- **Qué la pide** (`entender/confirmar.dart`, `pideTarjeta`): pagos por hacer,
  deudas en los dos sentidos, metas, y un gasto o ingreso que suene a deuda,
  préstamo o futuro. Un gasto ya hecho se guarda al momento, con Deshacer.
- **Una sola tarjeta** aunque sean varias cosas, con Guardar, Corregir y Cancelar.
  "Sí" y "no" valen solo si lo último que dijo Matix fue sobre la tarjeta; si no,
  la vuelve a mostrar. También se corrige hablando: "no, son 60", "para el sábado".
- **Lo que se ve es lo que se escribe**: las fechas van resueltas y la deuda
  corregida viaja como `OrdenDeuda` (`Cosa.deuda`), sin volver a leer la frase.
- **No se pierde** (`por_confirmar.dart`): vive en el teléfono, fuera de las
  pantallas. Cerrar la hoja sin guardar la deja en Matix y lo avisa; en Hoy sale
  "Falta que confirmes algo". Si falla al guardar, lo que faltó sigue en la tarjeta.
- **Hoja de anotar**: con teclado o dictando, el botón dice "Revisar" y muestra la
  tarjeta; si no se ve hasta abajo, el primer Guardar solo la muestra.
- **Interruptor** en Atajos, "Confirmar pagos y deudas antes de guardar", prendido.
- **"Más tarde"** queda para hoy, dos horas después y con aviso; casi a medianoche,
  mañana a las 9. "Una hora más tarde" y "no más tarde de" dicen otra cosa.

Medido con los tres bancos: ningún pago, deuda o meta se escribe sin pasar por la
tarjeta, y quedan 0 graves dentro y fuera de ella (frases ya usadas para corregir).
De los 13 graves de cuando se midieron a ciegas, 7 habrían salido en la tarjeta y
6 no: 5 se guardaban como tarea y 1 como gasto. En los diez bancos generales (1571
frases) la tarjeta aparece en 16 gastos o ingresos ya hechos, todos con palabras de
deuda o devolución.

### Lo que oye el micrófono (26-dic-2026)

El dictado entrega sin signos, con cifras partidas, palabras repetidas y mal oídas.

- **`entender/ruido.dart`** limpia antes de leer: "1 200", "44 90", "a las 5 45",
  "le le debo", "o sea", "a gua". No quita nada con contenido.
- **Sus nombres** (`corregirNombres`): cuentas, proyectos, metas, categorías y
  personas que ya están en el teléfono corrigen lo mal oído. Una persona o una
  categoría solo si suena igual; un proyecto también si cambia una letra que se
  confunde. Si se parece a dos, no toca nada. Viven en memoria: ni registros ni red.
- **Señal de duda** (`porRevisar`, `_sospecha`): muestra la tarjeta, aunque esté
  apagada, si quedó un monto suelto, plata contada dentro de una tarea, un gasto que
  habla de otra persona, un día pasado que no se usó, una meta leída como tarea o una
  corrección sin aplicar. Vale en el chat y en la hoja.
- **Corregir hablando** llega a agua, peso, sueño y entreno, y en la tarjeta de una
  deuda valen "no, a Marco" y "al revés". Comida, agua, peso, entreno y apunte ahora
  también se deshacen desde el chat (`recorrido_test.dart`).
- **`dictado_nativo_service.dart`**: dice por qué terminó (`FinDictado`), un solo
  dueño del micrófono, pausa larga y segunda vuelta sin repetir ni perder palabras,
  sin internet prueba el reconocedor del teléfono, y si se corta deja el texto sin
  enviarlo. `microfonoAbierto` avisa a los sonidos. Probado con un reconocedor
  simulado, no en un teléfono.

Tres bancos de 120 frases dictadas, escritos sin ver el código. "En silencio": quedó
algo mal guardado, o se perdió, sin que se viera.

| Banco | A ciegas | En silencio | Tras corregir (ya no a ciegas) | En silencio |
|---|---|---|---|---|
| dictado_a | 74,2 % | 11 | 89,2 % | 3 |
| dictado_b | 46,7 % | 35 | 55,0 % | 7 |
| dictado_c | 77,5 % | 9 | 79,2 % | 5 |

B mide lo peor: frases contadas como historia ("el señor de la
tienda me fio aceite, son 22"). La señal de duda nació de sus errores y C la confirmó a ciegas: de 35
en silencio a 9, aunque las frases de C son más directas y no se comparan una a una.
En las 1571 frases generales la tarjeta aparece en 19 sin pago, deuda ni meta (antes
16). Sigue flojo: contar la historia en vez del dato, comidas que no están en el
catálogo y dos cosas donde el día se dijo solo en una.

### Aprender lo que oye mal (26-dic-2026)

`asistente/aprendizaje/palabras.dart`, sin IA. Cuando corrige una palabra se guarda
el par ("paje" → "pasaje"). Con una vez solo lo sugiere; con dos lo cambia y lo dice:
«Entendí «pasaje» donde oí «paje»». Deshacer le quita una vez.

- **De dónde aprende:** de arreglar la caja de texto, de corregir una tarjeta y de
  decirlo ("no, quise decir pasaje", "pasaje, no paje", "con i").
- **Enseñar y olvidar hablando:** "cuando digo la chamba es Tambora" vale desde la
  primera vez. "Olvida eso" y "ya no cambies paje" lo quitan.
- **Solo si suena parecido** (`comoSuena` y distancia de edición). "No, a Marco" donde
  dijo Luis es otra idea y no se aprende.
- **Nunca** montos, fechas, horas, el nombre de otra persona suya ni una palabra de
  todos los días (`palabras_comunes.dart`). Si la palabra cambiada cae en un pago, una
  deuda o una meta, sale la tarjeta.
- **Dos nombres que suenan igual:** pregunta cuál.
- **Dónde vive:** en `asistente_alias`, como `empate` con clave `oi …` y valor
  `oido:…`, sin migración. Se ve y se borra en Ajustes, con lo demás aprendido.

Dos bancos de 50 correcciones en secuencia, escritos sin ver el código (51 frases
juzgadas cada uno). El segundo se midió después de corregir con el primero:

| Banco | Sin aprender | Aprendiendo, a ciegas | Empeoró | Graves | Tras corregir (ya no a ciegas) |
|---|---|---|---|---|---|
| aprender_a | 25 | 33 | 1 | 0 | 50 |
| aprender_b | 22 | 40 | 0 | 0 | 50 |

El puntaje no lo ve todo: en B aprendió «la cuenta» → «finandina» sin que ninguna
frase juzgada lo notara. Ya está corregido. `lecciones_test.dart` comprueba que más de
3000 frases de los bancos no se tomen por una corrección.

**Sus palabras para el reconocedor** (`palabras_para_oir.dart`): hasta 80, primero las
que ya oyó mal, luego personas, proyectos, metas, cuentas, cursos, gastos recientes y
tareas. Solo se mandan si el teléfono confirma que oye sin internet; si no, esos
nombres saldrían a Apple o Google. Android las usa desde la versión 13. **Hoy está
dormido:** se usa la versión estable de `speech_to_text`, y hasta la 7.5.0 no las pasa.
Al subir a la 7.6 estable se enciende solo.

## 16. Cuánto confía en lo que entendió (26-dic-2026)

Agregar una regla por frase ya no rendía: subía al corregir y con frases nuevas volvía
a caer. La meta ahora es que nada quede mal guardado sin que se vea.

**Error en silencio:** tras una frase queda guardado algo con tipo de plata, monto, día,
hora, persona o sentido equivocado, sobra algo o falta algo pedido, y nada lo dijo: ni
una tarjeta que lo muestre, ni una pregunta, ni un aviso sobre esa cosa. Lo que falta en
una tarjeta visible también cuenta, salvo que esté señalado como no entendido o en la
lista sin marcar. Lo mal leído pero mostrado se cuenta aparte («visto»).

**Confianza por cobertura** (`entender/confianza.dart`). Cada monto, día, hora, verbo y
palabra con contenido tiene que haber ido a parar a alguna cosa. Lo que sobra suma duda,
igual que la plata ajena o que no pasó, un verbo que no se conoce o una frase cortada.

- **Alta** (duda menor que 0,6): guarda, con Deshacer.
- **Media:** muestra la tarjeta antes.
- **Baja:** no inventa. Guarda el texto tal cual en Apuntes como «Por revisar: …» y lo dice.

**Relatos** (`entender/relato.dart`): desde 25 palabras parte por verbos y conectores,
marca solo lo seguro, deja lo dudoso sin marcar, señala lo que no entendió y muestra
debajo lo que se dijo. Al guardar, lo no entendido queda en Apuntes. Igual en el chat y
en la hoja de anotar.

**Causas de los 55 errores en silencio anteriores:** un plan o un monto que terminaba como
tarea o evento (unos 24), plata solo mencionada, ajena o fiada anotada como suya (unos
12), y un día dicho que no llegaba a la cosa (unos 11).

**A ciegas.** Dos bancos de 120 frases escritos por agentes que no vieron el código ni los
bancos viejos, sellados con su hash y medidos una vez, con el código ya en un commit. El
código anterior se midió con el mismo medidor. «Ya vistos» es después de corregir con
ellos: no vale como a ciegas.

| Banco (ajuste de confirmar prendido) | Todo bien | En silencio | Vistos | Tarjeta en claras |
|---|---|---|---|---|
| Cortas, antes | 77,5 % | 8 | 4 | 25 de 89 (28 %) |
| Cortas, a ciegas | 75,8 % | 6 | 5 | 28 de 89 (31 %) |
| Cortas, ya vistas | 76,7 % | 2 | 8 | 29 de 89 (33 %) |
| Relatos, antes | 11,7 % | 46 | 33 | 59 de 94 |
| Relatos, a ciegas | 10,8 % | 20 | 74 | 90 de 94 |
| Relatos, ya vistos | 10,8 % | 16 | 78 | 90 de 94 |

Con «Confirmar pagos y deudas» apagado, cortas a ciegas: de 11 a 7 en silencio y tarjeta
en 8 de 89 claras (9 %); ya vistas, 3 y 9 de 89 (10 %).

**La meta (2 en silencio y tarjeta en 15 % o menos) no se cumplió a ciegas.** El medidor de
relatos se cortó la primera vez por el formato de una fecha; se corrigió el medidor, no el
motor, y ahí se midió.

**La curva**, en el banco de ensayo de 120 cortas (92 claras):

| Umbral | Prendido: silencio / claras con tarjeta | Apagado: silencio / claras con tarjeta |
|---|---|---|
| 0,3 | 0 / 36 % | 0 / 23 % |
| 0,45 | 0 / 36 % | 0 / 14 % |
| **0,6** | 0 / 36 % | 0 / 13 % |
| 0,8 | 0 / 35 % | 0 / 12 % |
| 1,05 | 5 / 30 % | 8 / 4 % |
| sin confianza | 6 / 29 % | 10 / 0 % |

En las 1571 frases generales la tarjeta sale en 77 sin pago, deuda ni meta (antes 19).
Lo que más tarjetas pone es el ajuste de confirmar, no la duda. Sigue prendido de fábrica.

**Pausa del aprendizaje:** el repositorio tiene `enPausa`; en pausa no usa ni aprende, salvo
lo que se le enseña a propósito. Ya lee la pausa del área «Cómo hablas» de `core/aprender`,
pero «Lo que Matix sabe de ti» todavía no muestra ese botón. La pausa general no la
incluye: ahí dice que lo del chat va aparte. Las palabras aprendidas siguen en su propio
guardado, y esa pantalla ya las lista. `lo_aprendido.dart` se borró: la pantalla lo cubre.

**Frases de noche** (las encontró el Modo cama): «me levanto a las 5» pone la alarma y
«siempre me levanto a las 7» no. «¿Tengo alarma para mañana?» no guarda nada y dice dónde
verla. «Repite», «más bajo», «más despacio», «para», «sigue» y «ya me duermo» ya no son
tareas (`controlDicho`). «Quiero juntar plata para unas zapatillas» es una meta y pregunta cuánto.

**Segunda medición a ciegas.** Bancos nuevos de 60 cortas y 60 relatos (`dictado_corto2`,
`dictado_relato2`), sellados y medidos una vez con el motor en un commit. «Antes» es `main`
en `f237cae1`. Pagos, deudas y metas llevan tarjeta siempre y se cuentan aparte.

| Banco | Todo bien | En silencio | Vistos | Tarjeta en claras | Con pago, deuda o meta |
|---|---|---|---|---|---|
| Cortas, antes | 78,3 % | 2 | 5 | 0 de 31 | 11 de 12 |
| Cortas, ahora | 75,0 % | 1 | 6 | 1 de 31 (3 %) | 10 de 12 |
| Relatos, antes | 10,0 % | 17 | 23 | 15 de 34 | 17 de 20 |
| Relatos, ahora | 15,0 % | 3 | 41 | 30 de 34 | 20 de 20 |

Contado así, en el banco anterior de cortas la tarjeta sale en 5 de 62 claras (8 %). Lo que
más bajó los relatos fue no marcar una cosa que se quedó con la siguiente (`_tragoOtra`).
En el banco de relatos anterior eso bajó de 16 a 14 en silencio y costó uno de los 14 que
quedaban bien enteros. Con 60 frases, la diferencia de las cortas (2 a 1) es muy chica para sacar conclusiones.

**Arreglado después de esa medición:** «mil 200» se guardaba como 200. `milesDichos` junta
palabra y cifra («dos mil 300», «mil 200 con 50», «1,200»); «mil 5» o «mil y 200 en el
cable» muestran la tarjeta. Pruebas en `mil_y_cifra_test.dart`.

### Cuentas entre varios y dos cosas en un trozo (26-dic-2026)

`compartida.dart` lee «entre Ana y yo le debemos 200 a Luis», «Luis y Ana me deben 100»,
«pagué 90 de la cena, somos tres». La base no cambió: sigue siendo una deuda por persona.
Lo compartido va siempre en tarjeta. Si no dijo el reparto (`Reparto`), la tarjeta lo
pregunta con botones y no guarda esa parte hasta que conteste; si faltan nombres, pregunta quiénes.

- «A medias» o «partes iguales»: tu gasto es solo tu parte y el resto es deuda.
- «Ana me debe la mitad»: el gasto queda entero y además la deuda, como antes. Está por
  decidir si debe quedar solo tu parte.
- «Comercial Luis y Ana» es un solo negocio.
- Un grupo sin nombres («mis primos me deben 400») es una sola deuda, en tarjeta.

En los relatos, `partirRelato` corta un segundo gasto sin verbo («y 15 en almuerzo»), otro
día y «y de paso…». El motivo («porque ya no tenía saldo») se recorta (`sinMotivo`) y ni él,
ni la hora, ni un título largo cuentan ya como duda.

En pausa, enseñar una palabra responde que la guardó y que la usará al reanudar.

Una pregunta ya no corrige lo anterior: «cuándo es la reunión con Ana» tras «la revisión
técnica me salió 240» cambiaba «revisión» por «reunión» (`_pregunto`, en `palabras.dart`).
`lecciones_test.dart` fallaba a veces porque el orden de los archivos cambia entre máquinas;
ahora va ordenado y prueba cada frase tras unas 25 de todo el banco.

**A ciegas**, bancos sellados, medidos una vez. «Antes» es `main` en `bf4886ae`.

| Banco | Todo bien, antes | Todo bien, después | En silencio |
|---|---|---|---|
| Dos cosas, ronda 1 (60) | 21,7 % | 23,3 % | 3 → 3 |
| Deudas, ronda 1 (60) | 18,3 % | 50,0 % | 21 → 8 |
| Dos cosas, ronda 2 (40) | 22,5 % | 25,0 % | 3 → 2 |
| Deudas, ronda 2 (40) | 10,0 % | 42,5 % | 11 → 4 |

Después se arreglaron causas vistas en esos bancos. Ya vistos, y por eso no a ciegas:
25,0 % / 0, 73,3 % / 1, 25,0 % / 1 y 52,5 % / 1. Son `dictado_dos`, `dictado_deudas`,
`dictado_dos2` y `dictado_deudas2`. Los siete bancos anteriores no bajaron.

#### Más formas de decir una deuda y un relato (27-dic-2026)

- `sinonimos_deuda.dart`: lleva los verbos («me adeuda», «le regresé», «me fui a medias»,
  «falta que Elena y Gustavo me pasen») a los pocos que se leen.
- `devueltos.dart`: varias personas, cada una con su monto, también en dólares: «le devolví
  100 a Ana y 20 a Luis». Un nombre que no está en la lista vale si viene tras «a» con su monto.
- `acomodar.dart`: reescribe un relato en frases sueltas. `sinEstorbo` usa solo la parte segura
  (lo que no se compró, «no mentira fueron 95», comentarios) y vale también en frases cortas.
- En dólares se guarda al cambio del día y la nota dice cuánto fue en dólares.
- «Lucas» tras «con», «a» o «y» es una persona; las lucas siguen siendo soles.
- Los títulos mostraban un «$1» suelto en unos pocos casos (`dicho.dart`, `orden_evento.dart`).

**A ciegas**, 50 frases por banco, medido una vez. «Antes» es `39b03f87`, la versión publicada.
«Entendido» suma lo que sale bien aunque pida confirmar.

| Banco | Entendido, antes | Entendido, después | En silencio |
|---|---|---|---|
| `dictado_deudas_b` | 24 % | 24 % | 17 → 17 |
| `dictado_dos_b` | 48 % | 52 % | 3 → 3 |
| `dictado_deudas_c` | 30 % | 60 % | 14 → 6 |
| `dictado_dos_c` | 34 % | 42 % | 1 → 1 |

Los `_b` se midieron con la primera ronda, que no servía para frases nuevas. De ahí salieron los
sinónimos, y los `_c` se escribieron después y se midieron con ellos. Ya vistos, y por eso no a
ciegas, los `_c` están en 72 % y 56 %.

**Sigue flojo:** los relatos con dos cosas. Mejoran en lo ya visto y poco en lo nuevo, porque
cada quien los cuenta distinto; por eso salen en tarjeta. Fallan «estaba con Paula y Hernán»
sin decir quién paga y tres nombres seguidos poco comunes. Una exageración como «ya me quiero
morir» tras un examen da el mensaje de ayuda: no se tocó, por seguridad. Falta probarlo en el
teléfono.

#### Hábitos, inglés, sueño, alarma y correcciones (28-dic-2026)

- `habitos/habito_dicho.dart` (puro) lee qué se dijo de cada hábito: hecho, no, lo mínimo, hora,
  abrir Inglés, más tarde o duda. Lo demás de la frase sigue su camino de siempre.
  `habitos_voz.dart` escribe con las funciones de Metas. No inventa qué práctica de inglés hiciste:
  solo marca el día.
- `sueno_dicho.dart`: horas como se hablan («alarma 6 15», «seis cuarenta», «me paré 5 y 50»), dos
  alarmas en una frase, y el motivo («que tengo que viajar») ya no crea otra tarea.
- `corregir_dicho.dart`: «no no sí eran 8», «cuarenta y cinco perdón» y «el viernes no, el sábado»
  pasan a la forma que el chat ya corregía. También el rango dormido, los vasos y el día de un gasto.
- «Seis cuarenta» se sumaba y daba 46, y «gasté doce cincuenta» se guardaba como 62 sin avisar.
- «Ponme estudiar inglés a las 8» es una tarea; «ponme el inglés a las 8», la hora del hábito.

**A ciegas**, 150 frases por banco. «Antes» es `91faf9ee`. El primero sirvió para arreglar; el
segundo se midió una sola vez, con el motor ya congelado.

| Banco | Bien, antes | Bien, después | En silencio |
|---|---|---|---|
| `habitos_a` (usado para arreglar) | 50 | 142 | 30 → 3 |
| `habitos_b`, a ciegas | 58 | 114 | 24 → 16 |

En `habitos_b`, a ciegas: inglés 26 de 30, hábitos 28 de 35, sueño y alarma 20 de 30, correcciones
18 de 30 y mezcla 22 de 25. Después se arreglaron causas vistas ahí y quedó en 130 y 2, que ya no
es a ciegas. Los bancos anteriores siguen dentro de sus límites.

**Sigue flojo:** corregir (cambiar qué era un gasto, «es al revés, ella me debe a mí») y las frases
dichas de otra forma. Una alarma ya puesta en el Reloj no se puede quitar desde Matix: pone la
nueva y avisa que apagues la anterior.

#### Hábitos en la hoja, deudas al revés y abrir el Reloj (28-dic-2026)

- **Hoja de anotar:** entiende los hábitos con la misma lógica del chat (`habito_dicho.dart` y
  `habitos_voz.dart`): marcar, dejar sin marcar, cambiar la hora y abrir Inglés. Salen en su tarjeta
  antes de guardar, lo dudoso se pregunta, «No es un hábito» los suelta y tienen Deshacer.
- **Deudas al revés** (`entender/direccion_dicha.dart`): «es al revés, ella me debe a mí» o «no, yo
  le debo a él» voltean lo recién anotado (10 minutos), esté en la tarjeta o ya guardado; también
  dentro de una sola frase y con otro monto. Si hay varias, o si ya estaba así, pregunta.
- **Quitar una alarma del Reloj:** Android tiene `ACTION_DISMISS_ALARM`, pero no devuelve si apagó
  algo ni cuál, así que no se usa. Matix dice que no puede y abre la lista de alarmas del Reloj; si
  no se puede (iPhone), dice que sigue puesta. Si quedó como aviso de Matix, ese sí se quita.
- «Hugo me debe doce cincuenta» se guardaba como 62; ahora es 12.50.
- «Cuando digo X es Y» con el aprendizaje en pausa ya avisaba que no lo usa hasta reanudar.

**A ciegas.** «Antes» es `2f194a40`. Los hábitos se miden escribiendo en la hoja de verdad. Cada
banco `_b` y `_c` se midió una sola vez con el motor ya congelado; el `_c` se escribió después de
arreglar lo visto en el `_b`.

| Banco | Bien, antes | Bien, después | En silencio |
|---|---|---|---|
| `restos_a` (80, usado para arreglar) | 12 | 79 | 5 → 0 |
| `restos_b` (80), a ciegas | 11 | 53 | 11 → 1 |
| `restos_c` (60), a ciegas | 10 | 42 | 3 → 2 |

En `restos_c`, a ciegas: hoja 16 de 20, deudas 15 de 20 y alarma 11 de 20. Con lo arreglado
después quedan en 76 de 80 y 53 de 60, que ya no es a ciegas.

**Sigue flojo:** «acabo de tomar agua y ya terminé mi inglés» marca el inglés, pero el agua sin
cantidad queda como comida por elegir; «quita la de las 3» con otra frase delante; y una alarma
de la noche sin decir «despiértame», que se propone como evento. Una deuda guardada desde la hoja
no se voltea hablándole al chat.
