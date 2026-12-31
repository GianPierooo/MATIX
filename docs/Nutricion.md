# Nutrición — sección nueva de Matix (propuesta)

Estado: **APROBADA por Gian el 10-dic-2026. N1, N2, N3 y N4 HECHAS**
(migraciones `0058`, `0059`, `0061` y `0064`, `app/lib/features/nutricion/`).
(La barra configurable se retiró en el rediseño, 7f9fca5: la barra es fija, Hoy · Agenda · Matix · Vida · Más, y Nutrición se abre desde su tarjeta en Vida.) Falta probarla en el teléfono. Encaja en `docs/Plan_Sin_Servidor.md` (fase 8): la app
habla directo con Supabase, costo cero, **sin llamadas de IA** (todo es lógica
determinista en SQL o Dart) y funciona con la PC apagada.

## Lo que Gian decidió (10-dic-2026)

- Registrar **todo**: comidas, calorías y macros, agua y peso.
- Objetivo: **ganar músculo y subir de peso**, y **aprender a comer bien**.
- Registrar **hablándole o escribiéndole a Matix** (ruta rápida sin IA).
- Para aprender a comer bien: **plan de comidas**, **nota del día**, **guía del
  plato** y **tips cortos**.
- Navegación: **tarjeta en Inicio** y **barra a elección** (en Ajustes eliges
  qué 4 pestañas van junto a Matix; las que no estén siguen en Inicio).
- Referencia: Fitia, adaptada a lo que le sirve, con lo mejor de otras apps.

Los datos personales (peso, talla, edad) los carga Gian en la app y viven solo
en Supabase. **Nunca** van al repo (es público) ni a los logs.

## Lo que tomamos de otras apps (investigación del 10-dic-2026)

| De | Idea | Cómo la hacemos sin IA |
|---|---|---|
| Fitia | Meta con Mifflin-St Jeor + actividad | fórmula en Dart, con tests |
| Fitia | Barra de kcal con rango ±10 % (verde dentro, ámbar fuera) | regla fija; quita la culpa por 50 kcal |
| Fitia | Plan de comidas: marcas con un toque lo que comiste | plan semanal armado por reglas desde el catálogo |
| Fitia | Porciones con nombre ("1 plato = 450 g") | tabla de porciones por alimento |
| Fitia | Peso con fecha estimada a la meta | aritmética sobre la tendencia |
| MacroFactor | Peso tendencia (media móvil) y ajuste semanal de la meta según cómo subes de verdad | media móvil exponencial + balance energético |
| MyFitnessPal | Copiar una comida a otro día; "recordar comida" como plantilla; Quick Add solo kcal | RPC `copiar_comida` y comidas guardadas |
| Yazio | Agua con vasos de un toque | botón "+1 vaso" |
| Lo que critican de Fitia | Las recetas guardadas cambian sus macros con el tiempo | cada registro guarda **copia** de kcal y macros: editar el catálogo no cambia el historial |

## Datos: catálogo propio peruano

- Fuente principal: **Tablas Peruanas de Composición de Alimentos (CENAN/INS)**,
  valores por 100 g (alimentos y preparaciones) y la **TAFERA 2016** del INS para
  medidas caseras (taza, unidad, cucharada). No tienen CSV ni API: se cargan a
  mano unos 80 alimentos y platos frecuentes, cada uno con su fuente.
- Lo que no salga del INS se marca `estimado` y se puede corregir en la app.
- Semilla inicial (ejemplos, por 100 g del INS): lomo saltado con arroz,
  seco de pollo con arroz, arroz chaufa, arroz con pollo (jardinera), ají de
  gallina, papa a la huancaína, papa rellena, causa, ceviche, pollo a la brasa
  (cuarto pecho / pierna), arroz blanco, menestras, huevo, pan francés, palta,
  plátano, avena, leche, yogur, atún, pechuga, quinua, camote, choclo, frutas,
  menú típico (estimado), y bases para subir de peso (maní, mantequilla de
  maní, batidos de avena con plátano).
- Cada alimento trae porciones con nombre: "1 plato (450 g)", "1 taza", "1
  unidad", "1 cda", y gramos libres como opción avanzada.

## Pantallas

### Nutrición — "Hoy" (pantalla principal)
- Arriba: barra de **kcal** (con el rango ±10 %), barras de **proteína**,
  carbos y grasa, y el **agua** en vasos.
- Las comidas del día: **desayuno, almuerzo, cena, snacks**. Cada una con su
  total y un botón "+".
- En cada comida vacía: **"Lo mismo que ayer"** (un toque) si ayer hubo algo.
- Si hay plan para hoy: los platos del plan con un check para marcarlos.
- Abajo: la **nota del día** y el **tip** del día.
- Navegación entre días (ayer, anteayer…) para revisar y corregir.

### Registrar (hoja que sube al tocar "+")
1. Pestañas: **Recientes** (ordenados por lo que sueles comer a esa hora),
   **Favoritos**, **Guardadas** (plantillas: "Mi desayuno de siempre") y
   **Buscar**.
2. Tocas el alimento: porción por defecto = la última que usaste; chips
   **½ · 1 · 1½ · 2** y listo. Un toque más para guardar.
3. Sale "Registrado: lomo saltado, 1 plato, 660 kcal · Deshacer".
- Desde el rediseño (`8a07033`): el momento (Desayuno, Almuerzo, Cena, Snack)
  se elige en chips arriba; el botón + de cada alimento lo suma a una bandeja
  con la última porción usada, el detalle dice "Agregar a almuerzo" y vuelve
  a la lista, y abajo "EN ESTE ALMUERZO" muestra total de kcal y proteína con
  "Guardar almuerzo", que inserta todo junto (Deshacer quita la comida entera).
4. **Quick Add**: solo kcal (y proteína opcional) para cuando comes algo raro.
- Búsqueda tolerante: sin tildes ni mayúsculas, sinónimos (cebiche/ceviche,
  palta/aguacate) y errores de tipeo (`pg_trgm` en Supabase).
- Meta: registrar una comida repetida en **2 toques**; una nueva en menos de
  10 segundos.

### Más dinámico y simple (13-dic-2026)
- Arriba en Hoy, "PARA TU ALMUERZO · UN TOQUE": chips con lo de ayer, hasta 2
  comidas guardadas de esa comida y lo que más comes a esta hora, luego tus
  favoritos (`domain/atajos.dart`). Un toque registra con tu última porción y
  ofrece Deshacer; el chip desaparece cuando ya lo registraste.
- Anillo de kcal que se llena animado, con "faltan X" en el centro, y las
  barras de macros también se llenan animadas.
- Agua: tocar cualquier parte de la tarjeta suma un vaso; los vasos se llenan.
- En Registrar, la pestaña Recientes muestra también tus favoritos.
- Recordatorios (apagados por defecto): `planRecordatoriosNutricion` es puro y
  dice qué programar o cancelar. Van por el canal Android "Nutrición"
  (`matix_nutricion`, 90aa10d): sin sonido, respeta el interruptor de
  Más > Notificaciones y las horas de silencio; tocar el aviso abre Nutrición.

### Metas (13-dic-2026)
- Meta principal (Perfil y metas > Tu meta de peso): peso meta y fecha
  opcional. `domain/meta_peso.dart` calcula un ritmo sano (bajar hasta 1 % del
  peso por semana, máx. 1 kg; subir hasta 0,5 kg; sin fecha 0,5 % o 0,25 kg),
  1 kg ≈ 7700 kcal, piso de 1500/1200 kcal, y proteína 2 g/kg al bajar. Lo
  explica en simple y con "Usar este plan" pasa objetivo, ritmo, ajuste y
  proteína al perfil (migración 0085).
- Peso: el diálogo viene con el último peso y botones −/+ 0,1 (un toque y
  Guardar); el gráfico muestra la media móvil y la línea de la meta; "a tu
  ritmo actual llegas hacia el ...". En Hoy, "Hoy toca pesarte" los lunes o
  tras 7 días sin pesarte.
- Metas del día en anillos animados: proteína, agua y verduras (opcional,
  porciones con etiqueta `verduras`). Racha = días seguidos con kcal en rango
  y proteína al 90 %. Si cumples todo, la mascota celebra.
- Hábitos (migración 0086, `nutri_habitos` + `nutri_habito_checks`): veces al
  día y días (diario, entre semana, fin de semana); check de un toque (2/3,
  3/3, otro toque vuelve a 0), racha por hábito, quitar con mantener
  presionado (no borra lo marcado).
- Ayuda: "Te faltan 40 g de proteína. Por ejemplo: ..." con tus recientes y
  favoritos (chip de un toque para registrarlo) y resumen de los últimos 7
  días.
- Mis metas (Vida): `resumenMetasDeNutricionProvider`
  (`application/metas_nutricion_vida.dart`) da la meta de peso, las metas de
  hoy y cada hábito en `ResumenMeta`.
- "Snacks" ahora se llama "Entre comidas".
- Boceto (fila 6 del lienzo): la tendencia de peso se dibuja al entrar, con
  una proyección punteada verde hasta la meta (a tu ritmo actual o al ritmo
  sano del plan); siete puntos de la semana (verde = cumpliste).

### Movimiento (15-dic-2026)
- Cargas con `Esqueleto` (Nutrición, Comida compacta, Peso, catálogo y
  guardadas de Registrar); "Nada registrado" con `EstadoVacio`; las comidas
  del día entran escalonadas con `Aparecer`.
- `Tacto.exito` al registrar comida (también atajos y copiar) y al sumar agua.
- Cumplir todas las metas de hoy dispara `celebrar` una vez al día
  (`presentation/celebracion_nutricion.dart`, recuerda el día en el teléfono).
- Las duraciones fijas pasan por `duracionMov` (menos movimiento = sin
  animación).

### Cuerpo > Comida (13-dic-2026, Revision_Apartados §2)
- `ComidaCompacta` (`presentation/comida_compacta.dart`): contenido de la
  pestaña Comida de Cuerpo. Tres anillos animados (kcal con desborde, proteína,
  agua en litros), Registrar, atajos de un toque, +vaso en ml y "Tus metas de
  comida" (abre la pantalla completa creciendo desde la tarjeta).
- Agua en ml primero ("Agua: 750 de 2200 ml"), el vaso como unidad rápida.
- Días de entreno (`domain/ajuste_entreno.dart`): si `entrenoDeHoyProvider`
  de EJERCICIO dice `entrena`, las metas de hoy (`metasDeHoyProvider`) suman
  minutos × 6 kcal (× 9 en box, entre 150 y 500, a carbos), +10 % de
  proteína (mín. 10 g) y +500 ml de agua. Los días pasados, la racha y los
  puntos de la semana se miden con la meta base.
- `avisosHoyNutricionProvider` (List<AvisoHoy>): agua baja desde las 15:00
  (por debajo del 80 % de lo esperado a esa hora; botón "+1 vaso" que suma sin
  salir de Hoy) y proteína pendiente desde las 19:00 (faltan 20 g o más).

### Qué como ahora (31-dic-2026)

Arriba de Cuerpo > Comida hay una comida concreta para la hora: desayuno,
almuerzo, cena, antes o después de entrenar. "Lo comí" la registra (con
Deshacer) y "Dame otra" pasa a la siguiente. Reglas fijas, sin IA, en
`domain/recomendar_comida.dart`.

- 28 combinaciones caseras armadas con el catálogo. Las kcal y la proteína
  salen siempre de ahí; si borras un alimento, sus combinaciones no salen.
- El orden mira: cuánto falta de kcal y proteína hoy, si suele ser económica
  (huevo, avena, menestras, conservas, vísceras), lo que comiste estos días y
  cuántas veces la aceptaste o la pasaste (`nutricion_gustos`, migración 0126).
- "Económica" es una marca nuestra, no un precio: no hay soles inventados.
- Sin tu talla, edad o peso usa la meta de referencia y ofrece completarla.
- Reparto de proteína por comida (15 a 40 g): ISSN 2017,
  https://pmc.ncbi.nlm.nih.gov/articles/PMC5477153/. El total por día (cerca de
  1,6 g/kg para ganar músculo) es de Morton 2018,
  https://pmc.ncbi.nlm.nih.gov/articles/PMC5867436/. De ambos solo se
  vio el resumen del buscador.
- Lo de comer algo ligero antes de entrenar es orientación general, sin una
  cifra citada.
- Son ideas generales, no una dieta: la pantalla lo dice.

### Auditoría de huecos (13-dic-2026)
- Errores en palabras de persona (`domain/motivo_error.dart`): sin internet,
  "Parece que no hay internet..."; error de la base, con su código.
- Chat local: nunca lanza. Si falla guardar, lo dice; si guardó y falla la
  lectura del resumen, confirma sin el resumen (no hay "Reintentar" que
  duplique).
- Medianoche: si estabas en Hoy, Hoy sigue siendo hoy (también al volver a la
  app). El tip del día va por día y la próxima comida del plan se calcula con
  la hora del momento.
- Borrar un registro que vino de "Lo comí" devuelve el ítem del plan a
  pendiente (`desmarcarPlanDeRegistro`); Deshacer lo vuelve a marcar.

### Agua y peso
- Agua: "+1 vaso" (tamaño configurable, 250 ml por defecto) desde Hoy, Inicio
  y por voz. Deshacer el último.
- Peso: un campo prellenado con el último valor. Gráfico con el peso del día
  (puntos) y la **tendencia** (línea suavizada), y la fecha estimada a la meta.

### Perfil y metas (una vez)
- Sexo, fecha de nacimiento, talla, peso actual, nivel de actividad
  (sedentario 1,2 · ligero 1,375 · moderado 1,55 · alto 1,725), objetivo y
  ritmo.
- Cálculo (Mifflin-St Jeor): `TMB = 10·kg + 6,25·cm − 5·edad + 5 (hombre) / −161
  (mujer)`; `mantenimiento = TMB × actividad`.
- Ganar músculo: **+300 kcal** sobre mantenimiento (ritmo de unos 0,25-0,5 kg
  por semana; editable). **Proteína 1,8 g/kg**, **grasa 25 %** de las kcal, el
  resto carbos. Agua: 35 ml/kg. Todo editable a mano.
- **Ajuste semanal** (estilo MacroFactor): cada lunes compara la tendencia del
  peso con el ritmo elegido; si en 2 semanas sube menos de lo previsto, propone
  +100-150 kcal (tú aceptas). Sin IA: es aritmética.
  Hecho en N4 (`domain/ajuste.dart`): el ritmo real es la pendiente de una
  recta sobre los pesos de las últimas 4 semanas (la media móvil va con
  retraso y haría proponer kcal de más). Pide 2 semanas y 4 pesos, y el último
  de esta semana. Si vas 0,1 kg/semana por debajo, +100 kcal (+150 si vas
  0,2 por debajo); si vas 0,2 por encima, −100. Tarjeta en Hoy con "Subir" o
  "Ahora no"; cualquiera de las dos la calla 7 días. Si tienes meta de kcal a
  mano, ajusta esa.
- **Recordatorios** (N4, `application/recordatorios_nutricion.dart`): avisos
  locales diarios que se activan en Perfil y metas. Comidas a las 8:30, 13:30
  y 20:30; agua a las 10, 12, 15, 17 y 19 h.

### Aprender a comer bien (sin IA)
- **Guía del plato**: cada alimento lleva etiquetas (proteína alta, frito,
  verduras, ultraprocesado, integral). En Registrar se ven como pastillas, y
  la ayuda muestra el método del plato: mitad verduras, un cuarto proteína, un
  cuarto carbos (para subir de peso: carbos un poco más).
- **Nota del día** (reglas fijas, al final del día o al abrir el día
  siguiente): llegaste o no a tu proteína y a tus kcal, comidas saltadas,
  porciones de verduras, agua, cuántos fritos o ultraprocesados, y **una**
  sugerencia concreta para mañana ("te faltaron 30 g de proteína: suma 2
  huevos al desayuno").
- **Tips cortos**: lista curada en la base (unos 60, escritos por nosotros en
  tú peruano, sin emojis), uno al día en Inicio y en Hoy, elegido según lo que
  más te falló esa semana.
- Hecho en N3: nota y sugerencia en `domain/consejos.dart` (tarjeta en Hoy:
  "Cómo te fue ayer" más el tip del día; el tip también sale en la tarjeta
  de Inicio), guía en `presentation/guia_plato_screen.dart` y las etiquetas
  como pastillas en Registrar. Plan en `domain/plan.dart` (tabla
  `nutri_plan`, `0061`): desayuno 25 %, almuerzo 35 %, cena 25 % y snack
  15 % de las kcal; el plato o el carbo se ajusta en medias porciones;
  máximo un frito por semana y nada ultraprocesado. Armar de nuevo cambia
  solo lo pendiente desde hoy. Las RPC de abajo no hicieron falta: todo se
  calcula en la app.
- **Plan de comidas**: un menú semanal armado **por reglas** desde el catálogo
  (reparte tus kcal y proteína entre las comidas, elige platos que suelas comer
  y que cumplan la guía del plato, sin repetir el mismo almuerzo 2 días
  seguidos). Lo puedes cambiar plato por plato; al comer lo marcas con un
  toque y se registra solo.

### Inicio
- **Tarjeta Nutrición** (como la de Finanzas): kcal y proteína de hoy contra
  la meta, vasos de agua, la próxima comida del plan, y botones "+ agua" y
  "Registrar". Al tocarla abre la sección.

### Por voz o texto con Matix (ruta rápida, sin IA)
Frases que entiende el parser en Dart (con tests de fixtures):
- "desayuné 2 panes con palta", "almorcé lomo saltado", "cené lo mismo que
  ayer", "me comí una manzana" (comida según la hora si no la dices).
- "tomé 2 vasos de agua", "agua 500".
- "peso 63,5" / "hoy pesé 63 y medio".
- "¿cuánto llevo hoy?" → kcal, proteína y agua del día.
Si no reconoce el alimento, responde con las 3 opciones más parecidas del
catálogo para tocar una (o "Ninguno"). Hecho en N2: el parser es
`domain/comandos_nutricion.dart` y el turno `application/nutricion_chat.dart`,
que el chat carga como `ExtensionChatLocal` (corre antes que las reglas de
tareas; si una frase sin comida dicha no calza con nada del catálogo, la deja
pasar, así "tomé nota de X" sigue siendo de tareas). Se engancha en el chat local de Matix
(`app/lib/features/matix/data/matix_chat_local.dart`, de la sesión TAREAS):
coordinar para añadir el bloque de nutrición sin pisar lo suyo.

### Recordatorios
- Opcionales: hora de cada comida y agua cada N horas en horario de vigilia;
  peso semanal (lunes). Primero notificaciones locales; luego por el motor de
  recordatorios de Supabase (sesión BASE) si las locales fallan en el Honor.

## Navegación: barra a elección (RETIRADA en el rediseño, 7f9fca5)

(La barra configurable se retiró en el rediseño, 7f9fca5: la barra es fija, Hoy · Agenda · Matix · Vida · Más, y Nutrición se abre desde su tarjeta en Vida.) Lo de abajo queda como historia.


- La barra sigue siendo 2 + Matix al centro + 2. En **Ajustes → Barra** eliges
  qué 4 pestañas van (Tareas, Calendario, Proyectos, Nutrición, Finanzas,
  Universidad). Por defecto queda como hoy; Gian pone Nutrición donde quiera.
- Las secciones que no estén en la barra siguen abriéndose desde su tarjeta en
  Inicio y desde Matix.
- Toca `app/lib/screens/home_shell.dart` (compartido): se hace en un paso
  propio, mínimo, avisando a APP y a las demás sesiones.
- Hecho en N4, con el visto bueno de APP: Ajustes → "Barra inferior", 4
  casillas (izquierda 1-2, derecha 1-2) con Inicio, Tareas, Proyectos,
  Universidad, Calendario, Finanzas y Nutrición; elegir una que ya está las
  intercambia. Se guarda en el teléfono (SharedPreferences, como la
  apariencia). Por defecto queda la de antes: Inicio · Tareas · Matix ·
  Calendario · Proyectos. Apuntes no se ofrece. Cuando Matix "lleva" a una
  sección, cambia de pestaña si está en la barra y si no la abre encima.

## Datos (migración nueva, todas con RLS + política `app_anon_todo`)

| Tabla | Para qué |
|---|---|
| `nutri_alimentos` | catálogo: nombre, sinónimos, kcal/proteína/carbos/grasa/fibra por 100 g, etiquetas, fuente (`INS` / `estimado` / `propio`), favorito |
| `nutri_porciones` | porciones con nombre por alimento y sus gramos |
| `nutri_registros` | lo que comiste: fecha y hora, comida, alimento, porción, cantidad, gramos y **copia** de kcal y macros, plan_item opcional |
| `nutri_guardadas` + `nutri_guardada_items` | comidas guardadas (plantillas) |
| `nutri_agua` | ml por registro |
| `nutri_peso` | peso por día |
| `nutri_perfil` | una fila: datos para la meta, objetivo, ritmo, metas a mano, tamaño de vaso, recordatorios |
| `nutri_plan` | plan semanal: fecha, comida, alimento o plantilla, porción, hecho |
| ~~`nutri_tips`~~ | al construir N3 los tips quedaron en el código (`domain/consejos.dart`, 60 tips con la falla que los dispara): no hay pantalla para editarlos y así sirven sin señal |

RPC (`security invoker`, `grant execute to anon, authenticated`):
`nutri_resumen_dia(fecha)`, `nutri_copiar_comida(desde, comida, hasta)`,
`nutri_registrar_guardada(id, fecha, comida)` y `nutri_generar_plan(lunes)`.
La búsqueda NO va en la base: el catálogo es chico y se filtra en el teléfono
(`domain/busqueda.dart`: sin tildes, sinónimos y un error de tipeo por
palabra), lo que además sirve sin señal. Fechas en UTC en la
base; el día se corta en America/Lima.

## Fases de construcción (un commit por paso)

| Fase | Qué | Hecho cuando |
|---|---|---|
| N1 | Tablas + semilla del catálogo; perfil y metas; pantalla Hoy; Registrar (recientes, favoritos, buscar, porciones, deshacer, Quick Add); agua; peso; tarjeta en Inicio | registras lo que comes en segundos y ves el resumen del día |
| N2 | "Lo mismo que ayer", comidas guardadas, ruta rápida por voz y texto en el chat de Matix | registras hablándole a Matix |
| N3 | Guía del plato, nota del día, tips, plan de comidas semanal | Matix te enseña a comer mejor con reglas claras |
| N4 | Barra a elección, recordatorios, tendencia de peso y ajuste semanal de la meta | la meta se ajusta sola a cómo subes |

Fuera por ahora: escáner de código de barras (necesita una base externa),
micronutrientes, ayuno y foto del plato (sería IA).
