# Revisión a fondo de los apartados (13-dic-2026)

Gian probó la 318 en su iPhone y pidió revisar todo. Este documento es la fuente de verdad del reparto: cada sesión MATIX · lee su sección, la cumple completa y marca su parte en "Estado" al final. Bocetos de referencia: lienzo de rediseño, fila 7 ("Revisión a fondo").

Reglas de siempre: sin IA (el chat con IA queda como botón deshabilitado), sin servidor, gratis, hora de Lima, tú peruano sin voseo ni emojis, animaciones que respetan "reducir movimiento", `git pull --rebase` antes de cada commit, gates verdes, commit + push a `main` por paso, sin publicar a teléfonos. Ningún dato se borra: lo que se reubica se migra o se oculta.

## Decisión de estructura (para no llenarse de apartados)

Barra inferior igual: **Hoy · Agenda · Matix · Vida · Más**. Vida pasa de 6 bloques sueltos a **4 tarjetas grandes**:

| Tarjeta en Vida | Qué junta | Dueño |
|---|---|---|
| **Plata** | Finanzas: saldo, mes, pagos por hacer, metas de compra | FINANZAS |
| **Cuerpo** | Un solo apartado con pestañas **Entreno · Comida · Sueño** | EJERCICIO (Entreno), NUTRICIÓN (Comida), SUEÑO (Sueño); la carcasa de pestañas es de REDISEÑO |
| **Metas** | Mis metas: metas generales + **proyectos** + **habilidades** (como metas de hábito) + resumen de las metas de Plata y Cuerpo | METAS (TAREAS mantiene los datos y el detalle de proyecto) |
| **Apuntes** | Igual que hoy | TAREAS |

"Tu semana" queda como fila chica al final de Vida.

- **Nutrición se achica**: deja de ser una pantalla grande aparte y pasa a ser la pestaña Comida de Cuerpo. Tiene anillos, registro rápido y metas.
- **Proyectos deja de ser un apartado propio**: se vuelve un tipo de meta ("hito con pasos") dentro de Metas. Se mantienen los 3 activos como máximo, la línea de meta y el detalle de proyecto.
- **Habilidades** (Portugués, Trading, Guitarra, Inglés) pasan a metas de hábito ("practicar N veces por semana").
- **Calistenia** deja de ser habilidad: pasa a **Ejercicio**. El registro viejo se archiva, no se borra.

## 1. Hoy (inicio): lo importante a la mano, sin saturar

Hoy responde a una sola pregunta: qué hago ahora y qué no se me puede pasar hoy. Orden fijo. Cada bloque aparece solo si tiene algo, y nunca hay más de 6 bloques visibles a la vez.

1. **Cabecera**: saludo con nombre, fecha y hora de Lima. A la derecha, tres íconos:
   - **Buscar**.
   - **Bandeja de avisos**: la campana, con un punto si hay avisos sin ver.
   - **Chat con IA**: deshabilitado. Al tocarlo dice "Pronto podrás conversar conmigo".
2. **Lo importante hoy** (nuevo): una franja de hasta 3 avisos con acción en un toque. Reemplaza a `_PendientePorArea`. Se ordenan por urgencia:
   - pago que vence hoy o mañana → "Ya pagué";
   - evento en menos de 2 horas → "Ver";
   - atrasadas → "Mover a hoy";
   - tope de gasto al 80 % → "Ver mi mes";
   - meta en riesgo → "Siguiente paso";
   - hoy toca entreno → "Empezar";
   - de noche, hora de dormir → "Me voy a dormir";
   - de mañana, si sonó la alarma y no confirmó → "Ya estoy despierto".

   Cada aviso se puede descartar por hoy. Si hay más de 3, aparece "y 2 más", que abre la bandeja.
3. **Ahora**: la tarjeta actual, con Hecho y Después.
4. **Luego hoy**: tareas y eventos en una sola línea de tiempo.
5. **Tu día en números**: 3 cajitas tocables.
   - **Gastaste**: abre Plata.
   - **Comida**: kcal y agua, con +1 vaso en un toque.
   - **Entreno**: hecho o pendiente; abre Cuerpo.
6. **Meta más atrasada**: una sola tarjeta con su siguiente paso (provider de METAS).
7. **De noche**: el cierre del día, como hoy.

Interfaz común: `AvisoHoy` en `app/lib/features/hoy/domain/aviso_hoy.dart`. REDISEÑO la crea primero y avisa el nombre. Sus campos: id, área, prioridad, título, detalle, acción, ruta y "descartable".

Cada área expone un provider `avisosHoy<Area>Provider`, y Hoy los junta y los ordena. NOTIFICACIONES reusa los mismos avisos para el resumen de la mañana y para la bandeja.

## 2. Cada apartado

### Plata (FINANZAS): "poco trabajado"

Ya está en curso: metas de compra y pagos por hacer. Se suma lo siguiente.

- **Primer uso**: la tarjeta "Tienes · Poner saldo" es pobre. Va un asistente de 3 pasos:
  1. tus cuentas (Yape, BCP, efectivo…) con su saldo;
  2. tu día de cobro;
  3. 3 a 5 pagos fijos.

  Se puede saltar.
- **Pantalla principal de Plata**, de arriba abajo:
  1. saldo total, con el desglose por cuenta tocable;
  2. este mes: entró, salió y te queda, con barra animada contra el tope;
  3. pagos de esta semana;
  4. metas de compra;
  5. en qué se va la plata, con un gráfico de categorías del mes;
  6. últimos movimientos.
- **Tarjeta Plata en Vida**: el saldo total y "esta semana pagas S/ X".
- **`avisosHoyFinanzasProvider`**: pagos de hoy y mañana, y tope al 80 % y al 100 %.

### Cuerpo > Comida (NUTRICIÓN): "apartado chico"

Ya está en curso: metas de nutrición. Además:

- **Pestaña Comida compacta**: los tres anillos arriba (kcal, proteína y agua), "Registrar" con recientes y favoritas en un toque, +1 vaso en un toque y el acceso a Tus metas de comida.
- **Agua en ml** según la meta del perfil. Se mantiene el vaso como unidad rápida.
- **Días de entreno**: si EJERCICIO marca entreno hoy, se ajustan las calorías y la proteína del día. Usa el provider `entrenoDeHoyProvider` de EJERCICIO.
- **`avisosHoyNutricionProvider`**: agua baja por la tarde y proteína pendiente por la noche.

### Cuerpo > Entreno (EJERCICIO, sesión nueva)

Ver la sección 3.

### Cuerpo > Sueño (SUEÑO, sesión nueva)

Ver la sección 7.

### Metas (METAS)

Ya está en curso: metas generales, Mis metas y la tarjeta en Hoy. Se suma:

- **Proyectos dentro de Metas** como tipo "Proyecto": se ve el progreso por pasos y se abre el detalle de proyecto que ya existe. El tope de 3 activos se mantiene.
- **Habilidades como hábito**: una migración (tu rango, 0090-0094) crea la meta de hábito de cada proyecto con `es_skill = true`, salvo Calistenia, que la recibe EJERCICIO. La migración no borra nada.
- **`metaMasAtrasadaProvider`** para Hoy y **`avisosHoyMetasProvider`**.

### Proyectos (TAREAS)

- Los datos y el detalle de proyecto se mantienen. La entrada a proyectos ahora es desde Metas.
- La creación de proyectos se mueve a "Nueva meta > Proyecto".
- Crear una tarea desde el paso de una meta, ya en curso.
- **`avisosHoyTareasProvider`**: las atrasadas, con "Mover a hoy".
- Apuntes sigue siendo tuyo.

### Agenda (CALENDARIO)

- Mostrar en la Agenda los entrenos planificados (provider de EJERCICIO) y la hora de dormir (provider de SUEÑO) como bloques suaves.
- `avisosHoyAgendaProvider`: evento en menos de 2 horas.

## 3. Ejercicio (sesión nueva MATIX · EJERCICIO)

Lo que Gian hace hoy es calistenia y ejercicio en casa. Planea volver al box.

- **Plan semanal**: elige qué días entrena y a qué hora. Hoy muestra "hoy toca: Empuje" con el botón Empezar.
- **Rutinas con plantillas de calistenia en casa**: empuje, tirón, piernas, core y cuerpo completo. Cada ejercicio puede ser de series × repeticiones, de tiempo (planchas) o de rondas. Se pueden editar y crear propias.
- **Progresiones de calistenia**: por ejemplo flexiones inclinadas → normales → diamante → arquero, o remo australiano → negativas → dominadas. Al cumplir la meta de repeticiones, la app sugiere subir de nivel.
- **Entreno en vivo**: pantalla grande con:
  - el ejercicio actual y la serie que va (X de N);
  - registro de repeticiones en un toque (± y el número de la última vez);
  - temporizador de descanso animado, que avisa al terminar aunque la pantalla esté apagada. Usa una notificación local programada; coordina el canal con NOTIFICACIONES.

  Al final: resumen, récords nuevos y celebración de la mascota.
- **Box**: temporizador de rounds configurable (3 min de round y 1 min de descanso; N rounds), con campana de inicio y de fin y aviso de los últimos 10 segundos. Registro de la sesión de box: saco, sombra, cuerda o sparring, con los rounds hechos. La meta "Volver al box 2 veces por semana" se crea como hábito en METAS.
- **Historial y progreso**: calendario de días entrenados, racha, volumen por semana y récords por ejercicio.
- **Integraciones**:
  - `entrenoDeHoyProvider` para Hoy, Nutrición y Agenda;
  - `avisosHoyEjercicioProvider`;
  - `ResumenMeta` para Mis metas;
  - avisos "hoy toca entreno" a la hora del plan, que pasa NOTIFICACIONES.
- **Calistenia**: toma la habilidad Calistenia y la vuelve tu plan de ejercicio. Coordina con METAS, que no la convierte en hábito.
- **Migraciones**: rango 0100-0104.

## 4. Botón Matix y chat con IA (REDISEÑO)

- **El botón Matix del centro es solo para anotar**: se quita la apertura del chat al mantenerlo presionado. La hoja "¿Qué anotamos?" queda con Tarea, Evento, Gasto, Comida, Agua, Apunte y, nuevo, **Entreno** (registrar un entreno rápido, usando EJERCICIO).
- **Botón de chat con IA**: va en la cabecera de Hoy y como fila al pie de la hoja de Matix, "Conversar con Matix · Pronto". Aparece deshabilitado y en gris. Lo controla la bandera `chatIaActivo = false` en la configuración, sin borrar el código del chat. Al tocarlo explica que llegará más adelante.

## 5. Notificaciones (NOTIFICACIONES): "que queden aún mejores"

Ya está en curso: canales Metas y Pagos, tope diario, agrupación y resumen del domingo. Se suma:

- **Bandeja de avisos** dentro de la app, abierta desde la campana de Hoy: lo que se avisó hoy y ayer, con su acción todavía tocable, y lo que se descartó.
- **Canales nuevos**:
  - **Ejercicio**: hoy toca, fin del descanso y campana de rounds.
  - **Sueño**: hora de dormir y alarma. Coordina con la sesión SUEÑO.
- **Resumen de la mañana con "Lo importante hoy"**: usa los `AvisoHoy` de cada área, así lo que dice el aviso y lo que muestra Hoy salen de la misma fuente.
- **Horas de silencio inteligentes**: no se avisa durante el horario de sueño de SUEÑO, salvo la alarma.
- **Push por internet**: la decisión sigue pendiente de Gian. No se toca.

## 6. Diseño (REDISEÑO)

Ya está en curso: bienvenida y sistema de movimiento. Se suma:

- La nueva Hoy de la sección 1 y la interfaz `AvisoHoy`.
- Vida con 4 tarjetas grandes y vivas: Plata, Cuerpo, Metas y Apuntes. Cada una muestra un dato real y animado.
- La carcasa de **Cuerpo** con pestañas Entreno · Comida · Sueño y un resumen arriba: entreno de hoy, anillo de comida y horas dormidas.
- El botón Matix y el chat deshabilitado de la sección 4.

## 7. Sueño y despertar (sesión nueva MATIX · SUEÑO)

**Qué quiere Gian**: dormirse temprano (por ejemplo a las 10 pm), levantarse entre las 5 y las 7 am y cumplir 7 u 8 horas. Pide una alarma o aviso de "ya tienes que levantarte" que deje de molestar con un solo toque en "Ya estoy despierto", y que la app lo ayude a cumplirlo.

**Dónde va**: la pestaña **Sueño** dentro de Cuerpo, sin apartado nuevo. Además aparece en:

- **Hoy**: de noche, "Hora de dormir"; de mañana, "Ya estoy despierto".
- **Metas**: "Dormir 7-8 h, de 10 pm a 5-7 am" como meta de hábito, vía `ResumenMeta`.
- **Ajustes**: reusa las horas de Perfil, "Me despierto" y "Me duermo".

**Qué permite cada plataforma** (verificado por SUEÑO el 13-dic-2026 con la documentación oficial; las correcciones a la tabla original van en negrita):

| | Android | iPhone |
|---|---|---|
| Alarma propia que suena aunque el teléfono esté en silencio y bloqueado | Sí. `AlarmManager.setAlarmClock` (exacta, aparece como "próxima alarma" y suena en Doze). **Necesita permiso de alarmas exactas: `USE_EXACT_ALARM` se concede solo en Android 13+ (la restricción de Play no aplica al APK propio); en Android 12, `SCHEDULE_EXACT_ALARM`.** **El sonido lo pone un servicio en primer plano (tipo `mediaPlayback`) con `USAGE_ALARM`**, y la pantalla de alarma va por notificación con pantalla completa. **En Android 14+ la pantalla completa puede venir apagada: la app lo revisa (`canUseFullScreenIntent`) y lleva a Ajustes.** Tras reiniciar o cambiar la hora se reprograma sola. En el Honor hay que quitar la optimización de batería. | Desde iOS 26: **AlarmKit**, alarmas de verdad que suenan en silencio y en Concentración. Plugin propio en Swift + `NSAlarmKitUsageDescription` (**no pide entitlement**). **Corrección: desde iOS 26.1 el botón principal (detener) lo rotula el sistema; solo en 26.0 se puede llamar "Ya estoy despierto".** **El "Posponer" con cuenta regresiva de AlarmKit exige una extensión de widget (Live Activity); Matix no la usa: "5 min más" es un botón propio que programa otra alarma fija a +5 min (tope 2).** En iOS anterior a 26: notificaciones locales, **sin el nivel "sensible al tiempo" (pide un entitlement que no está activado)**; no suenan en modo silencio. **Compilar exige el SDK de iOS 26 (Xcode 26.x): el runner `macos-15` lo trae pero no por defecto; el CI elige el más nuevo.** |
| Crear una alarma en el Reloj del sistema | Sí, con `AlarmClock.ACTION_SET_ALARM` (permiso normal `SET_ALARM`). Matix no puede leerla; **`ACTION_DISMISS_ALARM` existe pero muestra la app Reloj, no apaga en silencio**. Sirve como respaldo. | No: no hay API pública. Se puede ofrecer un Atajo que abra el Reloj. |
| Leer cuánto dormiste | Health Connect (`READ_SLEEP`): sesiones de sueño, si el teléfono o reloj las registra. **Requiere Google Play services (no va en Huawei sin GMS; el Honor con GMS sí). Con el plugin `health`, `MainActivity` debe pasar a `FlutterFragmentActivity`; la versión 14 pide AGP 9.1, la 13.3.2 va con compileSdk 36.** | HealthKit: `sleepAnalysis` (lectura). **Pide activar la capacidad HealthKit en el App ID y regenerar el perfil de firma (el CI puede hacerlo con `enable-capabilities`), más `NSHealthShareUsageDescription`.** |
| Botón "Ya estoy despierto" sin abrir la app | Acción de la notificación de la alarma y la pantalla de alarma propia. | **El botón detener de AlarmKit (rotulado por el sistema en 26.1+), que registra la hora vía `LiveActivityIntent`.** |

**Cómo se construye**:

1. **Horario de sueño**: hora de dormir y de levantarse por día de la semana; por defecto 22:00 y 6:00. Calcula las horas que salen y avisa si quedan menos de 7.
2. **Rutina de la noche**:
   - a los −60 min, "en una hora a dormir"; si EJERCICIO lo pide, apaga los avisos de entreno;
   - a los −15 min, "hora de ir a la cama" con el botón "Me voy a dormir", que registra la hora real.

   Durante el sueño se silencian los demás canales (lo coordina NOTIFICACIONES).
3. **Alarma de despertar**:
   - Android: nativo con `setAlarmClock` y pantalla completa.
   - iPhone: AlarmKit si es iOS 26 o más; si no, notificación sensible al tiempo repetida cada 2 min hasta 3 veces.
   - En las dos: "Ya estoy despierto" en un toque detiene todo y registra la hora. "5 min más" va como opción secundaria, con un tope de 2 veces.
4. **Registro y meta**: hora de dormir y de despertar reales (del botón, o de Health Connect o HealthKit si da permiso), horas dormidas, racha de noches cumplidas, gráfico de la semana con la franja ideal y "anoche dormiste 6 h 40 min, hoy intenta acostarte 9:45 pm".
5. **Proveedores**:
   - `avisosHoySuenoProvider` para Hoy;
   - `ResumenMeta` para Metas;
   - `horarioSuenoProvider` para NOTIFICACIONES (silencio) y Agenda.
6. **Plataforma**:
   - Plugin nativo propio en `app/android` y `app/ios` (requiere un release completo, no un parche).
   - En iOS, AlarmKit va detrás de `if #available(iOS 26, *)`.
   - Verificar en el CI de iOS que compila con el Xcode del runner.
   - Migraciones en el rango 0105-0109.

## Estado

| Parte | Sesión | Estado |
|---|---|---|
| Hoy nueva + `AvisoHoy` + Vida 4 tarjetas + carcasa Cuerpo + botón Matix + chat deshabilitado | REDISEÑO | hecho (4966ebc, 2a75d03, dea8149, ccf95fc, af8ffea, f71f38f): `AvisoHoy` y `avisosHoyProvider` con las 7 áreas, Hoy nueva (avisos que se ponen verdes con Hecho, cajita Agua +1), Vida con Plata/Cuerpo (3 anillos)/Metas/Apuntes y Tu semana, `CuerpoScreen` con EntrenoTab, ComidaCompacta y SuenoTab, hoja Matix en cuadrícula con Entreno, `chatIaActivo`, bienvenida al boceto de la fila 6 (metas elegidas en `kBienvenidaMetas`). Falta probar en el teléfono |
| Plata: asistente, pantalla principal, avisos | FINANZAS | hecho en código (13-dic): asistente de 3 pasos que se pueden saltar (cuentas con saldo, día de pago, pagos fijos), pantalla en el orden pedido (saldo con detalle por cuenta, este mes con barra contra el tope, pagos de la semana, metas de compra, en qué se va, últimos movimientos), tarjeta Plata en Vida y `avisosHoyFinanzasProvider` en `features/finanzas/application/avisos_hoy_finanzas.dart` (pagos hoy, mañana y atrasados con "Ya pagué"; tope al 80 y 100 %); falta probar en el teléfono |
| Comida compacta + días de entreno + avisos | NUTRICIÓN | hecho en código (13-dic): `ComidaCompacta` (presentation/comida_compacta.dart) para la pestaña Comida de Cuerpo, con tres anillos animados, Registrar, atajos, +vaso en ml y Tus metas de comida; agua en ml según el perfil; ajuste de días de entreno (`metasDeHoyProvider`, `ajusteEntrenoHoyProvider`: +kcal según minutos y box, +10 % proteína, +500 ml); `avisosHoyNutricionProvider` (List<AvisoHoy>, agua baja desde las 15:00 con +1 vaso en un toque, proteína pendiente desde las 19:00). Falta que REDISEÑO lo coloque en Cuerpo y probar en el teléfono |
| Ejercicio completo + box + Calistenia | EJERCICIO | hecho en código (0100 aplicada): plan, rutinas y plantillas, progresiones, en vivo con descanso que avisa, box con campanas, historial, Calistenia pasada, providers para Hoy, Nutrición, Agenda y Metas; falta probar en el teléfono y que REDISEÑO lo coloque en Cuerpo |
| Sueño, alarma y despertar | SUEÑO | hecho en código (13-dic): horario por día, rutina -60/-15, alarma nativa Android y AlarmKit, registro, racha, gráfico, meta, avisos de Hoy; Health Connect opcional en Android (los toques mandan); HealthKit apagado tras bandera hasta activar la firma; marcar en un toque (16-dic): panel rápido y atajos del ícono en Android, Siri, botón de Acción y modo Dormir en iPhone; hora real en que te dormiste con el uso del teléfono en Android (migración 0106); bloqueo, Centro de control y actividad en vivo en iPhone listos tras la extensión apagada de WIDGETS; noches con solo la hora de levantarse se completan en un toque (al despertar, en Hoy, en Anoche y una por una las viejas); falta probar en los teléfonos; 26-dic: siesta corta o larga con su costo y total del día, plan de ajuste gradual de la hora de dormir y alarma reforzada (posponer 0-3, suma para apagar en Android, "¿Sigues de pie?" a los 5 min), sin probar en teléfono; Modo cama ronda 3 en la rama sueno/modo-cama (noche real: lugares fijos, avisos por error, voz de noche, ¿sigo?, acuérdame con borra, hora del plan y alarma, cero repintados dormido), sin probar en teléfono |
| Proyectos y habilidades en Metas + meta más atrasada | METAS | hecho (0091; proyectos y habilidades en Mis metas, box con clave 'box', `metaMasAtrasadaProvider`). `avisosHoyMetasProvider` hecho |
| Proyectos: entrada desde Metas + avisos de atrasadas | TAREAS | hecho: `avisosHoyTareasProvider` (atrasadas con Mover a hoy); Proyectos se abre desde Mis metas (la ruta "proyectos" lleva a Mis metas) |
| Agenda: entrenos, sueño y avisos de eventos | CALENDARIO | hecho (afc5a93 y el siguiente): bloques Dormir y Entreno en Hoy y Semana, huecos sin pisar sueño ni entreno, `avisosHoyAgendaProvider` en `features/agenda/providers/avisos_agenda_providers.dart` |
| Bandeja, canales Ejercicio y Sueño, resumen con AvisoHoy, silencio por sueño | NOTIFICACIONES | hecho: bandeja en la campana de Hoy (Pendiente hoy con los `AvisoHoy` y su botón, más lo que sonó hoy y ayer con su estado), canales Ejercicio y Sueño con prioridad, "Me voy a dormir", silencio por sueño con las franjas de SUEÑO y resumen de la mañana con "Lo importante hoy" (`avisosHoyProvider`) |
